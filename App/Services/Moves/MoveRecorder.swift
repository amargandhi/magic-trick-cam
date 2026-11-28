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
        state == .saved
    }

    func record(_ remote: MoveRemote) {
        cancel()
        beginRecording(remote)
    }

    func save() {
        // An older Watch may still wait for this command after capture.
        guard case .captured = state, remote == .watch else { return }
        if !watchLink.send(.save) {
            finishCapture(as: .failed("Open Magic Trick Cam on your Apple Watch."))
        }
    }

    func redo() {
        guard let remote else { return }
        switch state {
        case .tooStill, .failed, .saved:
            record(remote)
        default: break
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        if remote == .airPods { headLink.cancelMoveCapture() }
        if remote == .watch, isCapturing { watchLink.send(.redo) }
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
        case .countdown, .recording, .captured: true
        default: false
        }
    }

    private func beginRecording(_ remote: MoveRemote) {
        self.remote = remote
        if let reason = unavailableReason(remote) {
            state = .failed(reason)
            return
        }

        state = .countdown(3)
        if remote == .watch {
            guard watchLink.send(.record) else {
                state = .failed("Open Magic Trick Cam on your Apple Watch.")
                return
            }
            task = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3 + MoveMatcher.Tuning.takeDuration + 2))
                guard let self, !Task.isCancelled, self.isCapturing else { return }
                self.finishCapture(as: .failed("The Watch didn't answer. Open the Watch app and try again."))
                self.watchLink.send(.redo)
            }
            return
        }

        task = Task { [weak self] in
            for count in (1...3).reversed() {
                guard let self, !Task.isCancelled else { return }
                self.countdownFeedback(count)
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            self?.startRecordingFeedback()
            self?.headLink.captureMove { [weak self] take in self?.receiveHeadTake(take) }
        }
    }

    private func countdownFeedback(_ count: Int) {
        guard case .countdown = state else { return }
        state = .countdown(count)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func startRecordingFeedback() {
        guard case .countdown = state else { return }
        state = .recording
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    private func receiveHeadTake(_ take: MoveMatcher.Take?) {
        guard remote == .airPods, state == .recording else { return }
        guard let take else {
            finishCapture(as: .failed("No motion from the AirPods. Check they're in."))
            return
        }
        if MoveMatcher.isTooStill(take) {
            finishCapture(as: .tooStill)
        } else {
            headLink.setHeadMove(takes: [take])
            finishCapture(as: .saved)
        }
    }

    private func receive(_ status: MoveStatus) {
        guard remote == .watch else { return }
        switch status {
        case .countdown(let count):
            countdownFeedback(count)
        case .recording:
            startRecordingFeedback()
        case .captured where isCapturing:
            state = .captured(takes: 1)
            save()
        case .tooStill where isCapturing:
            finishCapture(as: .tooStill)
        case .saved(let takes) where takes > 0 && isCapturing:
            finishCapture(as: .saved)
        case .failed(let message) where isCapturing:
            finishCapture(as: .failed(message))
        default:
            break
        }
    }

    private func finishCapture(as result: State) {
        task?.cancel()
        task = nil
        state = result
        let feedback: UINotificationFeedbackGenerator.FeedbackType
        switch result {
        case .saved: feedback = .success
        case .tooStill: feedback = .warning
        default: feedback = .error
        }
        UINotificationFeedbackGenerator().notificationOccurred(feedback)
    }
}
