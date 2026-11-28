import Foundation
import Observation
import UIKit

nonisolated enum MoveRemote: String, CaseIterable, Identifiable, Sendable {
    case watch, airPods

    var id: String { rawValue }

    var title: String {
        switch self {
        case .watch: "Apple Watch"
        case .airPods: "AirPods"
        }
    }

    var symbol: String {
        switch self {
        case .watch: "applewatch"
        case .airPods: "airpods"
        }
    }

    var gesture: WristGesture {
        switch self {
        case .watch: .wristMove
        case .airPods: .headMove
        }
    }
}

@Observable
final class MoveRecorder {
    enum State: Equatable {
        case idle, countdown(Int), recording, captured(takes: Int), tooStill, saved, failed(String)
    }

    private(set) var state: State = .idle
    private(set) var remote: MoveRemote?

    private let watchLink: WatchLink
    private let headLink: HeadLink
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var pendingTake: MoveMatcher.Take?
    @ObservationIgnored private var hasPendingWatchTake = false
    private var isExtra = false
    private var isSavingWatchMove = false

    init(watchLink: WatchLink, headLink: HeadLink) {
        self.watchLink = watchLink
        self.headLink = headLink
        watchLink.onMoveStatus = { [weak self] status in self?.receive(status) }
    }

    func isAvailable(_ remote: MoveRemote) -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        switch remote {
        case .watch: return watchLink.isReachable
        case .airPods: return headLink.status() == .live
        }
        #endif
    }

    func unavailableReason(_ remote: MoveRemote) -> String? {
        guard !isAvailable(remote) else { return nil }
        switch remote {
        case .watch:
            switch watchLink.status() {
            case .notPaired: return "Pair an Apple Watch to use it."
            case .appNotInstalled: return "Install the Watch app first."
            default: return "Open Magic Trick Cam on your Apple Watch."
            }
        case .airPods:
            switch headLink.status() {
            case .notAuthorised: return "Allow Motion & Fitness in Settings."
            case .unsupported: return "This iPhone can't read AirPods motion."
            default: return "Put in AirPods to use head moves."
            }
        }
    }

    func takes(_ remote: MoveRemote) -> Int {
        switch remote {
        case .watch: watchLink.wristMoveTakes
        case .airPods: headLink.headMoveTakes
        }
    }

    func hasMove(_ remote: MoveRemote) -> Bool { takes(remote) > 0 }

    var canRecordAgain: Bool {
        guard state == .saved, let remote else { return false }
        return takes(remote) < MoveMatcher.Tuning.maxTakes
    }

    func record(_ remote: MoveRemote) {
        let extra = self.remote == remote && canRecordAgain
        cancel()
        beginRecording(remote, isExtra: extra)
    }

    func save() {
        guard case .captured = state, let remote, !isSavingWatchMove else { return }
        switch remote {
        case .airPods:
            guard let pendingTake else { return }
            let previous = isExtra ? headLink.storedHeadTakes : []
            headLink.setHeadMove(takes: previous + [pendingTake])
            self.pendingTake = nil
            state = .saved
        case .watch:
            guard watchLink.send(.save) else {
                state = .failed("Open Magic Trick Cam on your Apple Watch.")
                return
            }
            isSavingWatchMove = true
            task = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled, self.isSavingWatchMove else { return }
                self.finishWatchSave()
            }
        }
    }

    func redo() {
        guard let remote, !isSavingWatchMove else { return }
        let extra = isExtra
        switch state {
        case .captured, .tooStill, .failed:
            // A new Watch capture discards the pending take before its countdown.
            beginRecording(remote, isExtra: extra)
        default: break
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        if remote == .airPods { headLink.cancelMoveCapture() }
        if remote == .watch, !isSavingWatchMove, isCapturing || hasPendingWatchTake {
            watchLink.send(.redo)
        }
        pendingTake = nil
        hasPendingWatchTake = false
        isSavingWatchMove = false
        isExtra = false
        remote = nil
        state = .idle
    }

    func clear(_ remote: MoveRemote) {
        if self.remote == remote { cancel() }
        switch remote {
        case .airPods:
            headLink.setHeadMove(takes: [])
        case .watch:
            if !watchLink.send(.clear), state == .idle {
                self.remote = remote
                state = .failed(unavailableReason(remote) ?? "Open Magic Trick Cam on your Apple Watch.")
            }
        }
    }

    private var isCapturing: Bool {
        switch state {
        case .countdown, .recording: true
        default: false
        }
    }

    private func beginRecording(_ remote: MoveRemote, isExtra: Bool) {
        task?.cancel()
        task = nil
        pendingTake = nil
        self.remote = remote
        self.isExtra = isExtra
        if let reason = unavailableReason(remote) {
            state = .failed(reason)
            return
        }

        let watchDeadline = ContinuousClock().now + .seconds(7)
        if remote == .watch, !watchLink.send(isExtra ? .recordAnother : .record) {
            state = .failed("Open Magic Trick Cam on your Apple Watch.")
            return
        }
        hasPendingWatchTake = false

        state = .countdown(3)
        task = Task { [weak self] in
            for count in (1...3).reversed() {
                guard let self, !Task.isCancelled else { return }
                guard case .countdown = self.state else { break }
                self.state = .countdown(count)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled, self?.isCapturing == true else { return }
            self?.startRecordingFeedback()
            if remote == .airPods {
                self?.headLink.captureMove { [weak self] take in self?.receiveHeadTake(take) }
                return
            }
            try? await ContinuousClock().sleep(until: watchDeadline)
            guard let self, !Task.isCancelled, self.isCapturing else { return }
            self.state = .failed("The Watch didn't answer. Open the Watch app and try again.")
            self.watchLink.send(.redo)
        }
    }

    private func startRecordingFeedback() {
        guard case .countdown = state else { return }
        state = .recording
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    private func receiveHeadTake(_ take: MoveMatcher.Take?) {
        guard remote == .airPods, state == .recording else { return }
        guard let take else {
            state = .failed("No motion from the AirPods. Check they're in.")
            return
        }
        if MoveMatcher.isTooStill(take) {
            finishCapture(as: .tooStill)
        } else {
            pendingTake = take
            finishCapture(as: .captured(takes: (isExtra ? takes(.airPods) : 0) + 1))
        }
    }

    private func receive(_ status: MoveStatus) {
        guard remote == .watch else { return }
        switch status {
        case .countdown:
            break   // The phone uses its own countdown and taps.
        case .recording:
            startRecordingFeedback()
        case .captured where isCapturing:
            hasPendingWatchTake = true
            finishCapture(as: .captured(takes: (isExtra ? takes(.watch) : 0) + 1))
        case .tooStill where isCapturing:
            finishCapture(as: .tooStill)
        case .saved(let takes) where takes > 0 && isSavingWatchMove:
            finishWatchSave()
        case .failed(let message) where isCapturing || isSavingWatchMove:
            task?.cancel()
            task = nil
            isSavingWatchMove = false
            state = .failed(message)
        default:
            break
        }
    }

    private func finishCapture(as result: State) {
        task?.cancel()
        task = nil
        state = result
        UINotificationFeedbackGenerator().notificationOccurred(result == .tooStill ? .warning : .success)
    }

    private func finishWatchSave() {
        task?.cancel()
        task = nil
        isSavingWatchMove = false
        hasPendingWatchTake = false
        state = .saved
    }
}
