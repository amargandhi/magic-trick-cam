//  SuccessMoment.swift
//  A small celebration: a check that stamps in, one quiet burst of paper confetti,
//  a success haptic. Under Reduce Motion the confetti is skipped and the check fades in.

import SwiftUI

/// One-shot confetti. Bump `trigger` to fire. Decorative: hidden from VoiceOver.
public struct ConfettiBurst: View {
    private let trigger: Int
    private let origin: UnitPoint
    private let count: Int
    @Environment(\.kitAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?

    private static let duration: Double = 1.4

    public init(trigger: Int, origin: UnitPoint = UnitPoint(x: 0.5, y: 0.35), count: Int = 28) {
        self.trigger = trigger
        self.origin = origin
        self.count = count
    }

    public var body: some View {
        let start = start
        let pieces = Piece.make(count: count, seed: UInt64(truncatingIfNeeded: trigger))
        // Accent and ink only: the burst stays inside the palette.
        let colors = [accent.fill, Tokens.Palette.ink, Tokens.Palette.ink3, accent.fill.opacity(0.6)]
        let origin = origin
        let duration = Self.duration
        TimelineView(.animation(paused: start == nil)) { timeline in
            let now = timeline.date
            // @Sendable, like Color(light:dark:) in Tokens.swift: SwiftUI can draw a Canvas from its render
            // loop, and a MainActor-inferred renderer would trap there under MainActor default isolation.
            // It captures only Sendable values (no `self`, no `timeline`).
            Canvas { @Sendable context, size in
                guard let start else { return }
                let t = now.timeIntervalSince(start)
                guard t >= 0, t < duration else { return }
                let progress = t / duration
                // Same curve family as the rest of the kit: fast out, long settle.
                let eased = 1 - pow(1 - progress, 3)
                let fade = progress < 0.6 ? 1 : max(0, 1 - (progress - 0.6) / 0.4)
                let reach = min(size.width, size.height) * 0.45
                for piece in pieces {
                    let x = size.width * origin.x + cos(piece.angle) * piece.speed * reach * eased
                    let y = size.height * origin.y + sin(piece.angle) * piece.speed * reach * eased
                        + 120 * progress * progress // gravity
                    var layer = context
                    layer.opacity = fade
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(piece.spin * eased * 4))
                    let rect = CGRect(x: -piece.size.width / 2, y: -piece.size.height / 2,
                                      width: piece.size.width, height: piece.size.height)
                    let path = piece.isDot ? Path(ellipseIn: rect) : Path(rect)
                    layer.fill(path, with: .color(colors[piece.color % colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) {
            guard !reduceMotion else { return }
            let fired = Date.now
            self.start = fired
            Task {
                try? await Task.sleep(for: .seconds(Self.duration))
                if self.start == fired { self.start = nil }
            }
        }
    }

    private nonisolated struct Piece: Sendable {
        var angle: Double
        var speed: Double
        var spin: Double
        var size: CGSize
        var isDot: Bool
        var color: Int

        static func make(count: Int, seed: UInt64) -> [Piece] {
            var rng = SplitMix(state: seed &+ 0x9E3779B97F4A7C15)
            return (0..<count).map { i in
                let isDot = i % 3 == 0
                let side = Double.random(in: 3...5, using: &rng)
                return Piece(
                    // Mostly upward, like a toss.
                    angle: Double.random(in: (-.pi * 0.95)...(-.pi * 0.05), using: &rng),
                    speed: Double.random(in: 0.45...1, using: &rng),
                    spin: Double.random(in: -1...1, using: &rng),
                    size: isDot ? CGSize(width: side, height: side) : CGSize(width: side * 2.4, height: 1.5),
                    isDot: isDot,
                    color: i
                )
            }
        }
    }

    private nonisolated struct SplitMix: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }
}

public extension View {
    /// Overlays a one-shot confetti burst that fires whenever `trigger` changes.
    func confetti(trigger: Int, origin: UnitPoint = UnitPoint(x: 0.5, y: 0.35)) -> some View {
        overlay { ConfettiBurst(trigger: trigger, origin: origin) }
    }
}

/// The full success moment: stamped check, title, message, confetti, haptic.
/// Plays once when it appears.
public struct SuccessMoment: View {
    private let title: String
    private let message: String
    @Environment(\.kitAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stamped = false
    @State private var burst = 0

    public init(title: String, message: String) {
        self.title = title
        self.message = message
    }

    public var body: some View {
        VStack(spacing: Tokens.Space.md) {
            ZStack {
                Circle()
                    .trim(from: 0, to: stamped ? 1 : 0)
                    .stroke(accent.fill, style: StrokeStyle(lineWidth: Tokens.Stroke.selected, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "checkmark")
                    .font(.system(.title, weight: .semibold))
                    .foregroundStyle(accent.fill)
                    .scaleEffect(stamped || reduceMotion ? 1 : 0.6)
                    .opacity(stamped ? 1 : 0)
            }
            .frame(width: Tokens.Space.xxl + Tokens.Space.lg, height: Tokens.Space.xxl + Tokens.Space.lg)
            .accessibilityHidden(true)

            VStack(spacing: Tokens.Space.xs) {
                Text(title)
                    .font(Tokens.Typo.display)
                    .foregroundStyle(Tokens.Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(Tokens.Typo.prose)
                    .foregroundStyle(Tokens.Palette.ink2)
            }
            .multilineTextAlignment(.center)
            .opacity(stamped ? 1 : 0)
        }
        .padding(Tokens.Space.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confetti(trigger: burst)
        .sensoryFeedback(Tokens.Haptic.success, trigger: burst)
        .accessibilityElement(children: .combine)
        .onAppear {
            withAnimation(Tokens.Motion.resolved(Tokens.Motion.slow, reduceMotion: reduceMotion)) {
                stamped = true
            }
            burst += 1
        }
    }
}

#Preview("SuccessMoment") {
    @Previewable @State var replay = 0
    SuccessMoment(title: "You are in", message: "Your trial has started. Cancel any time in Settings.")
        .id(replay)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton("Replay", kind: .secondary) { replay += 1 }.padding(Tokens.Space.md)
        }
        .kitRoot()
}
