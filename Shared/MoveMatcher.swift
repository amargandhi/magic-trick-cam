import Foundation

nonisolated struct MoveMatcher: Sendable {
    /// Samples in timestamp order, each with x, y and z rotation rates in rad/s.
    typealias Take = [[Double]]

    enum Tuning {
        /// Samples per second for stored takes and approximately for live motion.
        static let sampleRate = 25.0
        /// Duration of a recording in seconds.
        static let takeDuration = 2.0
        static let sampleCount = Int(sampleRate * takeDuration)
        /// Maximum number of saved examples for a move.
        static let maxTakes = 3
        /// Rates below this magnitude in rad/s count as still.
        static let stillRate = 0.6
        /// A move still needs at least 0.2 seconds of motion within the recording.
        static let minMovingSamples = Int(0.2 * sampleRate)
        /// Maximum DTW offset as a fraction of the longer sequence, extended for unequal lengths.
        static let band = 0.3
        /// Fractions of the active motion length to compare within the live window.
        static let windowScales = [0.8, 1.0, 1.25]
        /// Compare mean magnitudes over active motion so idle time doesn't dilute the gate.
        static let energyRatio = 0.5
        /// Multiplier for the largest DTW distance between saved takes.
        static let spreadScale = 1.6
        /// Single-take limit as a fraction of active mean magnitude. DTW is averaged per step.
        static let singleTakeFraction = 0.3
        /// Bounds on the multi-take distance limit as fractions of the mean take magnitude.
        static let minThresholdFraction = 0.15
        static let maxThresholdFraction = 0.5
        /// Seconds after firing during which samples are ignored.
        static let quiet = 1.0
        /// Minimum live sample interval as a fraction of the target interval.
        static let liveIntervalFraction = 0.75
    }

    private(set) var takes: [Take]
    var hasMove: Bool { !takes.isEmpty }
    let threshold: Double
    /// Best distance on the latest comparison, as a fraction of the firing threshold.
    private(set) var lastDistance: Double?

    private let activeTakes: [Take]
    private let takeEnergies: [Double]
    private var buffer: Take = []
    private var lastAccepted: Double?
    private var quietUntil = -Double.infinity

    init(takes: [Take] = []) {
        let recordings = takes.map { take in
            let samples = Array(take.prefix(Tuning.sampleCount))
            // Older saves contain only the trimmed motion. Pad them without stretching the gesture.
            return samples + Array(repeating: [0.0, 0.0, 0.0], count: Tuning.sampleCount - samples.count)
        }
        self.takes = Array(recordings.filter { !Self.isTooStill($0) }.suffix(Tuning.maxTakes))
        let trimmed = self.takes.map(Self.trim)
        activeTakes = trimmed
        let energies = trimmed.map(Self.meanMagnitude)
        takeEnergies = energies

        if trimmed.count >= 2 {
            var spread = 0.0
            for i in trimmed.indices {
                for j in 0..<i {
                    spread = max(spread, Self.dtw(trimmed[i], trimmed[j]))
                }
            }
            let meanEnergy = energies.reduce(0, +) / Double(energies.count)
            threshold = min(max(spread * Tuning.spreadScale, meanEnergy * Tuning.minThresholdFraction),
                            meanEnergy * Tuning.maxThresholdFraction)
        } else {
            threshold = (energies.first ?? 0) * Tuning.singleTakeFraction
        }
    }

    /// Interpolates at 25 Hz starting at the first timestamp. Holds the last rate if the stream ends early.
    static func resample(_ samples: [(time: Double, rate: [Double])], duration: Double = Tuning.takeDuration) -> Take {
        guard let count = Int(exactly: (duration * Tuning.sampleRate).rounded()), count > 0 else { return [] }
        let samples = samples.filter { $0.time.isFinite && Self.isValidRate($0.rate) }
        guard let first = samples.first else { return [] }
        var index = 0
        return (0..<count).map { i in
            let time = first.time + Double(i) / Tuning.sampleRate
            while index + 1 < samples.count, samples[index + 1].time <= time { index += 1 }
            let left = samples[index]
            guard index + 1 < samples.count else { return left.rate }
            let right = samples[index + 1]
            let fraction = (time - left.time) / (right.time - left.time)
            return zip(left.rate, right.rate).map { a, b in a + (b - a) * fraction }
        }
    }

    static func trim(_ take: Take) -> Take {
        guard take.allSatisfy(Self.isValidRate),
              let first = take.firstIndex(where: Self.isMoving),
              let last = take.lastIndex(where: Self.isMoving) else { return [] }
        return Array(take[first...last])
    }

    static func isTooStill(_ take: Take) -> Bool {
        guard take.allSatisfy(Self.isValidRate) else { return true }
        // Trimming removes only still samples, so it cannot change this count.
        return take.filter(Self.isMoving).count < Tuning.minMovingSamples
    }

    static func dtw(_ a: Take, _ b: Take) -> Double {
        guard !a.isEmpty, !b.isEmpty, a.allSatisfy(Self.isValidRate), b.allSatisfy(Self.isValidRate) else {
            return .infinity
        }
        let width = max(Int(Double(max(a.count, b.count)) * Tuning.band), abs(a.count - b.count))
        let unreachable = (cost: Double.infinity, steps: 0)
        var previous = Array(repeating: unreachable, count: b.count + 1)
        previous[0] = (0, 0)
        for i in 1...a.count {
            var current = Array(repeating: unreachable, count: b.count + 1)
            for j in max(1, i - width)...min(b.count, i + width) {
                var best = previous[j - 1]
                if previous[j].cost < best.cost { best = previous[j] }
                if current[j - 1].cost < best.cost { best = current[j - 1] }
                let x = a[i - 1][0] - b[j - 1][0]
                let y = a[i - 1][1] - b[j - 1][1]
                let z = a[i - 1][2] - b[j - 1][2]
                current[j] = (best.cost + Self.magnitude(x, y, z), best.steps + 1)
            }
            previous = current
        }
        let end = previous[b.count]
        return end.cost / Double(end.steps)
    }

    mutating func process(x: Double, y: Double, z: Double, time: Double) -> Bool {
        guard hasMove, time.isFinite, time >= quietUntil, x.isFinite, y.isFinite, z.isFinite else { return false }
        if let lastAccepted, time - lastAccepted < Tuning.liveIntervalFraction / Tuning.sampleRate { return false }
        lastAccepted = time
        buffer.append([x, y, z])
        if buffer.count > Tuning.sampleCount { buffer.removeFirst() }

        var best = Double.infinity
        for (take, energy) in zip(activeTakes, takeEnergies) {
            for scale in Tuning.windowScales {
                let count = min(Tuning.sampleCount, Self.windowLength(take.count, scale: scale))
                guard buffer.count >= count else { continue }
                let window = Array(buffer.suffix(count))
                guard Self.meanMagnitude(window) >= energy * Tuning.energyRatio else { continue }
                best = min(best, Self.dtw(take, window))
            }
        }
        if best.isFinite { lastDistance = best / threshold }
        guard best < threshold else { return false }
        buffer.removeAll(keepingCapacity: true)
        quietUntil = time + Tuning.quiet
        return true
    }

    mutating func reset() {
        buffer.removeAll(keepingCapacity: true)
        lastAccepted = nil
        quietUntil = -.infinity
        lastDistance = nil
    }

    private static func isValidRate(_ rate: [Double]) -> Bool {
        rate.count == 3 && rate.allSatisfy(\.isFinite)
    }

    private static func isMoving(_ rate: [Double]) -> Bool {
        magnitude(rate[0], rate[1], rate[2]) >= Tuning.stillRate
    }

    private static func magnitude(_ x: Double, _ y: Double, _ z: Double) -> Double {
        hypot(hypot(x, y), z)
    }

    private static func meanMagnitude(_ take: Take) -> Double {
        take.reduce(0) { $0 + magnitude($1[0], $1[1], $1[2]) } / Double(take.count)
    }

    private static func windowLength(_ count: Int, scale: Double) -> Int {
        Int((Double(count) * scale).rounded())
    }
}
