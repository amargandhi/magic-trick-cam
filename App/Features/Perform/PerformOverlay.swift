//  PerformOverlay.swift
//  Perform over the live stage: one step (prop the phone up), a 5-second countdown, a screen recording with
//  nothing of ours on screen (the take is a screen recording, so anything drawn would be in the video), then
//  share or save the video and go back to setup.

import ReplayKit
import SwiftUI

struct PerformOverlay: View {
    let backToSetup: () -> Void

    @Environment(StageStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: Phase
    @State private var run: Task<Void, Never>?

    init(initialPhase: Phase = .ready, backToSetup: @escaping () -> Void) {
        self.backToSetup = backToSetup
        _phase = State(initialValue: initialPhase)
    }

    enum Phase: Equatable {
        case ready
        /// Start was pressed; ReplayKit may be asking for consent. Further taps on Start are ignored.
        case starting
        case countdown(Int)
        /// `capturing` is false when performing without recording (refused, or the Simulator).
        case recording(since: Date, capturing: Bool)
        case stopping
        /// The video, or nil after a performance without recording.
        case finished(URL?)
        /// Recording could not start or failed; the reason in plain words.
        case notRecorded(String)
    }

    var body: some View {
        ZStack {
            switch phase {
            case .ready:
                ready
            case .starting:
                // Where the Start button was, so the middle of the stage stays clear.
                VStack {
                    Spacer()
                    HStack(spacing: Tokens.Space.sm) {
                        ProgressView()
                        Text("Starting the recording").font(Tokens.Typo.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
                    .padding(Tokens.Space.sm)
                    .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))
                    .accessibilityElement(children: .combine)
                }
                .frame(maxWidth: Layout.trayMaxWidth)
                .padding(.horizontal, Tokens.Space.md)
                .padding(.vertical, Tokens.Space.xs)
            case .countdown(let n):
                Text("\(n)")
                    .font(Tokens.Typo.dataLarge)
                    .frame(width: Layout.countdownDisc, height: Layout.countdownDisc)
                    .glassEffect(in: Circle())
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityLabel("Recording in \(n)")
            case .recording(let since, let capturing):
                recording(since: since, capturing: capturing)
            case .stopping:
                ProgressView("Saving the video")
                    .padding(Tokens.Space.md)
                    .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))
            case .finished(let url):
                finished(url: url)
            case .notRecorded(let reason):
                notRecorded(reason)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: phase)
        .onDisappear { run?.cancel() }
    }

    // MARK: Phases

    private var ready: some View {
        VStack(spacing: Tokens.Space.sm) {
            HStack {
                Button {
                    backToSetup()
                } label: {
                    Label("Back to setup", systemImage: "chevron.backward")
                        .font(Tokens.Typo.headline)
                        .frame(minHeight: Tokens.Space.touch)
                }
                .buttonStyle(.glass)
                .tint(.primary)
                Spacer()
                WatchStatusChip()
            }
            Spacer()
            VStack(alignment: .leading, spacing: Tokens.Space.md) {
                Label("Prop the phone up with the back camera facing your stage.", systemImage: "iphone.rear.camera")
                    .font(Tokens.Typo.headline)
                Text("Recording starts first, then a 5-second countdown gives you time to step into frame. Tap the screen to stop.")
                    .font(Tokens.Typo.prose)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Tokens.Space.md)
            .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))

            Button("Start recording", systemImage: "record.circle") { start() }
                .primaryAction()
        }
        .frame(maxWidth: Layout.trayMaxWidth)
        .padding(.horizontal, Tokens.Space.md)
        .padding(.vertical, Tokens.Space.xs)
    }

    /// While a recording is being captured nothing is drawn: only an invisible full-screen tap target that
    /// stops it. Without recording, nothing is captured, so a small indicator shows.
    private func recording(since: Date, capturing: Bool) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .ignoresSafeArea()
            .onTapGesture { stop() }
            .overlay(alignment: .top) {
                if !capturing {
                    TimelineView(.periodic(from: since, by: 1)) { context in
                        HStack(spacing: Tokens.Space.xs) {
                            Circle()
                                .fill(Tokens.Palette.ink3)
                                .frame(width: Layout.recordDot, height: Layout.recordDot)
                            Text("Not recording").font(Tokens.Typo.caption)
                            Text(Duration.seconds(context.date.timeIntervalSince(since).rounded(.down))
                                .formatted(.time(pattern: .minuteSecond)))
                                .font(Tokens.Typo.dataSmall)
                        }
                        .padding(.horizontal, Tokens.Space.sm)
                        .padding(.vertical, Tokens.Space.xxs)
                        .glassEffect()
                    }
                    .padding(.top, Tokens.Space.xs)
                    .allowsHitTesting(false)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(capturing ? "Stop recording" : "Stop performing, not recording")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { stop() }
    }

    @ViewBuilder
    private func finished(url: URL?) -> some View {
        if let url {
            doneCard(title: "Your trick is recorded.", message: "Share it, or choose Save Video to keep it in Photos. The first \(Layout.countdownSeconds) seconds are the countdown, which you can trim in Photos.") {
                ShareLink(item: url, preview: SharePreview("Magic trick", image: Image(systemName: "video"))) {
                    Label("Share or save", systemImage: "square.and.arrow.up")
                }
                .primaryAction()
                retakeButton
            }
            .sensoryFeedback(Tokens.Haptic.success, trigger: url)
        } else {
            doneCard(title: "Performance finished.", message: Self.noVideoReason) {
                Button("Retake", systemImage: "arrow.counterclockwise") { start() }
                    .primaryAction()
            }
        }
    }

    private var retakeButton: some View {
        Button { start() } label: {
            Label("Retake", systemImage: "arrow.counterclockwise")
                .font(Tokens.Typo.headline)
                .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
        }
        .buttonStyle(.glass)
                .tint(.primary)
    }

    private static var noVideoReason: String {
        #if targetEnvironment(simulator)
        "Recording needs a real iPhone. In the Simulator the flow runs, but no video is made."
        #else
        "This take was not recorded."
        #endif
    }

    private func notRecorded(_ reason: String) -> some View {
        doneCard(title: "Can't record.", message: reason) {
            Button("Try again", systemImage: "arrow.clockwise") { start() }
                .primaryAction()
            Button { start(recording: false) } label: {
                Label("Perform without recording", systemImage: "play")
                    .font(Tokens.Typo.headline)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
            }
            .buttonStyle(.glass)
                .tint(.primary)
        }
    }

    private func doneCard(title: String, message: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: Tokens.Space.sm) {
            Spacer()
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                Text(title).font(Tokens.Typo.headline)
                Text(message).font(Tokens.Typo.prose).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Tokens.Space.md)
            .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))
            action()
            Button {
                store.setMode(.setup)
                backToSetup()
            } label: {
                Label("Back to setup", systemImage: "slider.horizontal.3")
                    .font(Tokens.Typo.headline)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
            }
            .buttonStyle(.glass)
                .tint(.primary)
        }
        .frame(maxWidth: Layout.trayMaxWidth)
        .padding(.horizontal, Tokens.Space.md)
        .padding(.vertical, Tokens.Space.xs)
    }

    // MARK: Actions

    /// Recording starts first (ReplayKit may ask for consent), then a 5-second countdown, then cues begin
    /// from the opening state.
    private func start(recording wantsRecording: Bool = true) {
        switch phase {
        case .ready, .finished, .notRecorded: break
        default: return  // already starting, counting down, recording or saving
        }
        // Set before any await, so a second tap on Start is ignored.
        phase = wantsRecording ? .starting : .countdown(Layout.countdownSeconds)
        run?.cancel()
        store.setMode(.perform)
        run = Task {
            var capturing = false
            if wantsRecording {
                do {
                    try await ScreenRecording.start()
                    capturing = true
                } catch ScreenRecording.Failure.simulator {
                    // Same flow as on a phone, so it can be rehearsed; nothing is captured.
                } catch {
                    phase = .notRecorded(ScreenRecording.words(for: error))
                    return
                }
            }
            for n in stride(from: Layout.countdownSeconds, through: 1, by: -1) {
                phase = .countdown(n)
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            store.beginPerformance()
            phase = .recording(since: .now, capturing: capturing)
        }
    }

    private func stop() {
        guard case let .recording(_, capturing) = phase else { return }
        guard capturing else {
            phase = .finished(nil)
            store.resetVisibility()
            return
        }
        phase = .stopping
        run = Task {
            do {
                phase = .finished(try await ScreenRecording.stop())
            } catch {
                phase = .notRecorded(ScreenRecording.words(for: error))
            }
            store.resetVisibility()
        }
    }
}

/// ReplayKit, wrapped so its callbacks (which arrive on any queue) never touch main-actor state directly.
nonisolated enum ScreenRecording {
    enum Failure: Error {
        case simulator
        case unavailable
    }

    static func start() async throws {
        #if targetEnvironment(simulator)
        throw Failure.simulator
        #else
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            let recorder = RPScreenRecorder.shared()
            guard recorder.isAvailable else { return done.resume(throwing: Failure.unavailable) }
            recorder.isMicrophoneEnabled = true
            recorder.startRecording { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
        #endif
    }

    static func stop() async throws -> URL {
        #if targetEnvironment(simulator)
        throw Failure.simulator
        #else
        let url = URL.temporaryDirectory.appending(path: "Magic trick \(Int(Date.now.timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: url)
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            RPScreenRecorder.shared().stopRecording(withOutput: url) { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
        return url
        #endif
    }

    static func words(for error: any Error) -> String {
        if let failure = error as? Failure {
            switch failure {
            case .simulator: return "Recording needs a real iPhone."
            case .unavailable: return "Screen recording isn't available right now. Check Screen Time restrictions, then try again."
            }
        }
        if (error as NSError).domain == RPRecordingErrorDomain,
           (error as NSError).code == RPRecordingErrorCode.userDeclined.rawValue {
            return "Recording was not allowed. Press Try again and choose Record Screen."
        }
        return "The recording stopped unexpectedly. Try again."
    }
}
