//  PerformOverlay.swift
//  Perform over the live stage: one step (prop the phone up), a 3-second countdown, a screen recording with
//  nothing of ours on screen (the take is a screen recording, so anything drawn would be in the video), then
//  share or save the video and go back to setup.

import ReplayKit
import SwiftUI

struct PerformOverlay: View {
    let backToSetup: () -> Void

    @Environment(StageStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.kitAccent) private var accent
    @AppStorage(Layout.performCameraKey) private var performCamera: StageCamera = .back
    @State private var phase: Phase
    @State private var run: Task<Void, Never>?
    /// Why the last camera switch failed, in words the person can act on.
    @State private var cameraError: String?

    init(initialPhase: Phase = .ready, backToSetup: @escaping () -> Void) {
        self.backToSetup = backToSetup
        _phase = State(initialValue: initialPhase)
    }

    enum Phase: Equatable {
        case ready
        /// The camera is switching (to the front before a take, or back afterwards); the words say which.
        case switching(String)
        /// Switching back to the back camera after a front-camera take failed; the reason in plain words.
        case switchBackFailed(String)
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
                progressBar("Starting the recording")
            case .switching(let words):
                progressBar(words)
            case .switchBackFailed(let reason):
                switchBackFailed(reason)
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
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: cameraError)
        .onDisappear { run?.cancel() }
        .cameraChrome()
    }

    /// The camera that will perform: the chosen one, or the back camera when the front cannot track the room.
    private var chosenCamera: StageCamera {
        store.supportsFrontCamera ? performCamera : .back
    }

    /// A one-line busy state where the Start button was, so the middle of the stage stays clear.
    private func progressBar(_ words: String) -> some View {
        VStack {
            Spacer()
            HStack(spacing: Tokens.Space.sm) {
                ProgressView()
                Text(words)
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(Tokens.Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
            .padding(Tokens.Space.sm)
            .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: Layout.trayMaxWidth)
        .padding(.horizontal, Tokens.Space.md)
        .padding(.vertical, Tokens.Space.xs)
    }

    // MARK: Phases

    private var ready: some View {
        Group {
            if verticalSizeClass == .compact {
                HStack(alignment: .top, spacing: Tokens.Space.md) {
                    readyTopBar.fixedSize()
                    Spacer(minLength: 0)
                    ScrollView(.vertical) { readyPanel }
                        .scrollIndicators(.hidden)
                        .defaultScrollAnchor(.bottom)
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(width: Layout.sidePanelWidth)
                }
            } else {
                VStack(spacing: Tokens.Space.sm) {
                    readyTopBar
                    Spacer()
                    readyPanel
                }
                .frame(maxWidth: Layout.trayMaxWidth)
            }
        }
        .padding(.horizontal, Tokens.Space.md)
        .padding(.vertical, Tokens.Space.xs)
    }

    private var readyTopBar: some View {
        // Same places as setup: remotes top-leading, and the way out top-trailing, like a camera's close.
        HStack(spacing: Tokens.Space.sm) {
            HStack(spacing: Tokens.Space.md) {
                WatchIndicator()
                AirPodsIndicator()
            }
            .padding(.horizontal, Tokens.Space.md)
            .glassEffect(in: Capsule())
            Spacer(minLength: 0)
            CameraIconButton(symbol: "xmark", label: "Back to the scene") { leave() }
        }
    }

    private var readyPanel: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            HStack(spacing: Tokens.Space.xs) {
                cameraChoice(.back)
                cameraChoice(.front)
            }

            Label(chosenCamera == .front
                  ? "Turn the phone round and prop it with the screen facing you. Keep it still, then press Start."
                  : "Prop the phone up with the back camera facing your stage.",
                  systemImage: chosenCamera.symbol)
                .font(Tokens.Typo.headline)
                .foregroundStyle(Tokens.Palette.ink)
                .fixedSize(horizontal: false, vertical: true)

            if !store.supportsFrontCamera {
                note(CameraSwitchError.unsupported.message, symbol: "info.circle")
            } else if chosenCamera == .front, !store.backgroundsWorkOnFrontCamera {
                note("Backgrounds are off on the front camera on this phone.", symbol: "info.circle")
            }
            if let cameraError {
                note(cameraError, symbol: "exclamationmark.triangle")
                    .accessibilityAddTraits(.updatesFrequently)
            }

            Text("A \(Layout.countdownSeconds)-second countdown, then perform. Tap the screen to stop.")
                .font(Tokens.Typo.body)
                .foregroundStyle(Tokens.Palette.ink)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: Tokens.Space.xxs) {
                RecordButton(label: "Start recording",
                             hint: "Recording starts, then a \(Layout.countdownSeconds)-second countdown") { start() }
                Text("Start recording")
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(Tokens.Palette.ink)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(Tokens.Space.md)
        .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))
    }

    private func note(_ words: String, symbol: String) -> some View {
        Label(words, systemImage: symbol)
            .font(Tokens.Typo.caption)
            .foregroundStyle(Tokens.Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Back camera or Front camera. Selected: accent label on the soft accent wash, with a ring.
    private func cameraChoice(_ camera: StageCamera) -> some View {
        let isOn = chosenCamera == camera
        let isEnabled = camera == .back || store.supportsFrontCamera
        return Button {
            performCamera = camera
            cameraError = nil
        } label: {
            Label("\(camera.title) camera", systemImage: camera.symbol)
                .font(Tokens.Typo.subhead)
                .fontWeight(isOn ? .semibold : .regular)
                .foregroundStyle(isOn ? AnyShapeStyle(accent.on)
                                 : AnyShapeStyle(isEnabled ? Tokens.Palette.ink : Tokens.Palette.ink3))
                .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
                .background(isOn ? accent.fill : Color.clear, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(isOn ? accent.fill : Tokens.Palette.line, lineWidth: Tokens.Stroke.selected)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .sensoryFeedback(Tokens.Haptic.select, trigger: performCamera)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(isEnabled ? "" : CameraSwitchError.unsupported.message)
    }

    private func switchBackFailed(_ reason: String) -> some View {
        doneCard(title: "Couldn't switch back to the back camera.", message: reason, showsBack: false) {
            Button("Try again", systemImage: "arrow.clockwise") { leave() }
                .primaryAction()
            Button {
                store.setMode(.setup)
                backToSetup()
            } label: {
                Label("Back to the scene anyway", systemImage: "slider.horizontal.3")
                    .font(Tokens.Typo.headline)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
            }
            .buttonStyle(.glass)
            .tint(.primary)
        }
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
                Button("Redo", systemImage: "arrow.counterclockwise") { start() }
                    .primaryAction()
            }
        }
    }

    private var retakeButton: some View {
        Button { start() } label: {
            Label("Redo", systemImage: "arrow.counterclockwise")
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

    private func doneCard(title: String, message: String, showsBack: Bool = true,
                          @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: Tokens.Space.sm) {
            Spacer()
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                Text(title).font(Tokens.Typo.headline).foregroundStyle(Tokens.Palette.ink)
                Text(message).font(Tokens.Typo.prose).foregroundStyle(Tokens.Palette.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Tokens.Space.md)
            .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))
            action()
            if showsBack {
                Button { leave() } label: {
                    Label("Back to the scene", systemImage: "slider.horizontal.3")
                        .font(Tokens.Typo.headline)
                        .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
                }
                .buttonStyle(.glass)
                .tint(.primary)
            }
        }
        .frame(maxWidth: Layout.trayMaxWidth)
        .padding(.horizontal, Tokens.Space.md)
        .padding(.vertical, Tokens.Space.xs)
    }

    // MARK: Actions

    /// Recording starts first (ReplayKit may ask for consent), then a 3-second countdown, then cues begin
    /// from the opening state.
    private func start(recording wantsRecording: Bool = true) {
        switch phase {
        case .ready, .finished, .notRecorded: break
        default: return  // already switching, starting, counting down, recording or saving
        }
        // From Ready, first move to the chosen camera if the stage is on the other one.
        if phase == .ready, store.camera != chosenCamera {
            let target = chosenCamera
            cameraError = nil
            // Set before any await, so a second tap on Start is ignored.
            phase = .switching(target == .front
                               ? "Switching to the front camera. Keep the phone still."
                               : "Switching to the back camera. Keep the phone still.")
            run?.cancel()
            run = Task {
                if let error = await store.switchCamera(to: target) {
                    cameraError = error.message
                    phase = .ready
                    return
                }
                if Task.isCancelled { return }
                begin(recording: wantsRecording)
            }
            return
        }
        begin(recording: wantsRecording)
    }

    /// Back to setup. After a front-camera take the stage switches back first, behind a busy state.
    private func leave() {
        run?.cancel()
        guard store.camera == .front else {
            if store.mode != .setup { store.setMode(.setup) }
            backToSetup()
            return
        }
        phase = .switching("Switching back. Keep the phone still.")
        run = Task {
            if store.mode != .setup { store.setMode(.setup) }
            if let error = await store.switchCamera(to: .back) {
                phase = .switchBackFailed(error.message)
                return
            }
            backToSetup()
        }
    }

    private func begin(recording wantsRecording: Bool) {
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
