//  PerformOverlay.swift
//  Perform over the live stage. Ready: choose the live camera (front needs the phone turned round first, which
//  CameraSwitchPanel coaches), then Start on screen or from the Watch. A 3-second countdown, then a screen
//  recording with nothing of ours on screen (anything drawn would be in the video). Tap, or Stop on the Watch,
//  to finish; then share or save, redo (switching camera between takes if wanted), or go back to the scene.

import ReplayKit
import SwiftUI

struct PerformOverlay: View {
    let backToSetup: () -> Void

    @Environment(StageStore.self) private var store
    @Environment(WatchLink.self) private var watch
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// The system's scheme, read outside the dark camera chrome, so primary buttons match the sheets.
    @Environment(\.colorScheme) private var systemScheme
    @State private var phase: Phase
    @State private var run: Task<Void, Never>?
    /// The camera being switched to, while the switch panel is up (ready and between takes only).
    @State private var cameraTarget: StageCamera?
    /// Why the last camera switch failed, in words the person can act on.
    @State private var cameraError: String?
    /// The take was armed for the Watch, so the video starts with the wait before the countdown.
    @State private var armedTake = false

    /// True when the Watch's Start opened this screen: begin the take as soon as it appears.
    private let startOnAppear: Bool

    init(initialPhase: Phase = .ready, startOnAppear: Bool = false, backToSetup: @escaping () -> Void) {
        self.startOnAppear = startOnAppear
        self.backToSetup = backToSetup
        _phase = State(initialValue: initialPhase)
    }

    enum Phase: Equatable {
        case ready
        /// A busy state in words (used by the debug route for a camera switch).
        case switching(String)
        /// Start or Arm was pressed; ReplayKit may be asking for consent. Further presses are ignored.
        case starting
        /// Recording, waiting for Start on the Watch. `capturing` is false in the Simulator.
        case armed(capturing: Bool)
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
                frame { readyPanel }
            case .starting:
                frame { busy("Starting the recording") }
            case .switching(let words):
                frame { busy(words) }
            case .armed:
                frame { armedPanel }
            case .countdown(let n):
                Text("\(n)")
                    .font(Tokens.Typo.dataLarge)
                    .fontWeight(.semibold)
                    // Big and confident at every text size: the count is the one thing on screen.
                    .dynamicTypeSize(.accessibility5)
                    .foregroundStyle(Tokens.Palette.ink)
                    .frame(width: Layout.countdownDisc * 1.4, height: Layout.countdownDisc * 1.4)
                    .cameraPanel(Circle())
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityLabel("Recording in \(n)")
            case .recording(let since, let capturing):
                recording(since: since, capturing: capturing)
            case .stopping:
                frame { busy("Saving the video") }
            case .finished(let url):
                frame { finished(url: url) }
            case .notRecorded(let reason):
                frame { notRecorded(reason) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: phase)
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: cameraTarget)
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: cameraError)
        .onDisappear { run?.cancel() }
        .task {
            // The Watch's Start was pressed while the scene was showing: start as if Start were pressed here.
            if startOnAppear, phase == .ready { start() }
        }
        .onChange(of: watch.performStartRequests) { _, _ in watchStart() }
        .onChange(of: watch.performStopRequests) { _, _ in
            if case .recording = phase { stop() }
        }
        .cameraChrome()
    }

    // MARK: Layout

    /// The top bar and the controls at the bottom edge, or in a trailing column in landscape.
    private func frame(@ViewBuilder _ controls: () -> some View) -> some View {
        Group {
            if verticalSizeClass == .compact {
                HStack(alignment: .top, spacing: Tokens.Space.md) {
                    if showsTopBar { topBar.fixedSize() }
                    Spacer(minLength: 0)
                    ScrollView(.vertical) { controls() }
                        .scrollIndicators(.hidden)
                        .defaultScrollAnchor(.bottom)
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(width: Layout.sidePanelWidth)
                }
            } else {
                VStack(spacing: Tokens.Space.md) {
                    if showsTopBar { topBar }
                    Spacer(minLength: 0)
                    controls()
                }
                .frame(maxWidth: Layout.trayMaxWidth)
            }
        }
        .padding(.horizontal, Tokens.Space.md)
        .padding(.vertical, Tokens.Space.xs)
        .transition(.opacity)
    }

    /// Remotes top-leading, the way out top-trailing (hidden once recording has begun).
    private var topBar: some View {
        HStack(spacing: Tokens.Space.sm) {
            HStack(spacing: Tokens.Space.md) {
                WatchIndicator()
                AirPodsIndicator()
            }
            .padding(.horizontal, Tokens.Space.md)
            .frame(minHeight: Tokens.Space.touch)
            .cameraPanel(Capsule())
            Spacer(minLength: 0)
            if phase == .ready, cameraTarget == nil {
                LiveCameraButton {
                    cameraError = nil
                    cameraTarget = store.camera == .back ? .front : .back
                }
                CameraIconButton(symbol: "xmark", label: "Close Perform") { leave() }
            }
        }
    }

    /// The top bar belongs to Ready; after a take the card's own buttons are the way on.
    private var showsTopBar: Bool {
        switch phase {
        case .ready, .starting, .armed: true
        default: false
        }
    }

    private func busy(_ words: String) -> some View {
        HStack(spacing: Tokens.Space.md) {
            ProgressView()
            Text(words)
                .font(Tokens.Typo.headline)
                .foregroundStyle(Tokens.Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(Tokens.Space.lg)
        .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))
        .accessibilityElement(children: .combine)
    }

    // MARK: Ready

    @ViewBuilder
    private var readyPanel: some View {
        if let cameraTarget {
            switchPanel(cameraTarget)
        } else {
            VStack(spacing: Tokens.Space.lg) {
                VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                    Text(store.camera == .front ? "Prop the phone up, screen facing your stage."
                         : "Prop the phone up, lenses facing your stage.")
                        .font(Tokens.Typo.headline)
                        .foregroundStyle(Tokens.Palette.ink)
                    Text("\(Layout.countdownSeconds)-second countdown. Tap the screen to stop.")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink2)
                    if store.supportsFrontCamera {
                        // Said once, here, where the camera is chosen.
                        Text("Back camera: place objects. Front camera: see yourself while you perform.")
                            .font(Tokens.Typo.caption)
                            .foregroundStyle(Tokens.Palette.ink2)
                    }
                    notes
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Tokens.Space.md)
                .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))

                shutterRow(leading: {
                    // Only when the Watch can send Start; otherwise the on-screen shutter is the one way in.
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        if [.live, .demo].contains(watch.status(at: context.date)) {
                            SecondaryCapsule(title: "Arm Watch", symbol: "applewatch") { arm() }
                                .accessibilityHint("Starts recording now, then waits for Start on your Watch")
                        }
                    }
                }, label: "Start", action: { start() })
            }
        }
    }

    @ViewBuilder
    private var notes: some View {
        if !store.supportsFrontCamera {
            note(CameraSwitchError.unsupported.message, symbol: "info.circle")
        } else if store.camera == .front, !store.backgroundsWorkOnFrontCamera {
            note("Backgrounds are off on the front camera on this phone.", symbol: "info.circle")
        }
        if let cameraError {
            note(cameraError, symbol: "exclamationmark.triangle")
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private func note(_ words: String, symbol: String) -> some View {
        Label(words, systemImage: symbol)
            .font(Tokens.Typo.subhead)
            .foregroundStyle(Tokens.Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func switchPanel(_ target: StageCamera) -> some View {
        CameraSwitchPanel(target: target, finished: { error in
            cameraError = error?.message
            cameraTarget = nil
        }, cancel: { cameraTarget = nil })
    }

    /// The red control centred where Perform was on the scene, with a quieter action on the leading side.
    private func shutterRow(@ViewBuilder leading: () -> some View, label: String, action: @escaping () -> Void) -> some View {
        // The shutter is centred on its own; the quieter action sits on the leading edge beside it.
        ZStack {
            HStack(spacing: 0) {
                leading()
                Spacer(minLength: 0)
            }
            VStack(spacing: Tokens.Space.xs) {
                RecordButton(label: label == "Start" ? "Start recording" : label,
                             hint: "Recording starts, then a \(Layout.countdownSeconds)-second countdown",
                             action: action)
                Text(label == "Start" ? "Start recording" : label)
                    .font(Tokens.Typo.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(Tokens.Palette.ink)
                    // A soft dark halo, for legibility over a bright room (not decoration).
                    .shadow(color: Tokens.Palette.paper, radius: Tokens.Space.xxs)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: Armed

    private var armedPanel: some View {
        VStack(spacing: Tokens.Space.lg) {
            HStack(spacing: Tokens.Space.md) {
                Image(systemName: "applewatch.radiowaves.left.and.right")
                    .font(Tokens.Typo.title)
                    .symbolEffect(.pulse, isActive: !reduceMotion)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                    Text("Armed. Press Start on your Watch.")
                        .font(Tokens.Typo.headline)
                    Text("Recording has begun. The countdown starts when you press Start.")
                        .font(Tokens.Typo.subhead)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Tokens.Palette.ink)
            .padding(Tokens.Space.lg)
            .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))
            .accessibilityElement(children: .combine)

            shutterRow(leading: {
                SecondaryCapsule(title: "Cancel", symbol: "xmark") { disarm() }
            }, label: "Start now", action: { watchStart(fromScreen: true) })
        }
    }

    // MARK: Recording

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
                        .foregroundStyle(Tokens.Palette.ink)
                        .padding(.horizontal, Tokens.Space.sm)
                        .padding(.vertical, Tokens.Space.xxs)
                        .cameraPanel(Capsule())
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

    // MARK: Finished

    @ViewBuilder
    private func finished(url: URL?) -> some View {
        if let cameraTarget {
            switchPanel(cameraTarget)
        } else if let url {
            doneCard(title: "Your trick is recorded", message: finishedMessage) {
                ShareLink(item: url, preview: SharePreview("Magic trick", image: Image(systemName: "video"))) {
                    Label("Save or share", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .primaryAction()
                betweenTakes
            }
            .sensoryFeedback(Tokens.Haptic.success, trigger: url)
        } else {
            doneCard(title: "Performance finished", message: Self.noVideoReason) {
                betweenTakes
            }
        }
    }

    private var finishedMessage: String {
        let trim = armedTake
            ? "The video includes the wait before the countdown; trim it in Photos."
            : "The first \(Layout.countdownSeconds) seconds are the countdown; trim them in Photos."
        return "Choose Save or share to keep it in Photos. \(trim)"
    }

    /// Redo, and the camera for the next take.
    private var betweenTakes: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            notes
            HStack(spacing: Tokens.Space.sm) {
                SecondaryCapsule(title: "Redo", symbol: "arrow.counterclockwise", fills: true) { start() }
                // The camera for the next take, beside Redo.
                LiveCameraButton(compact: true) {
                    cameraError = nil
                    cameraTarget = store.camera == .back ? .front : .back
                }
                SecondaryCapsule(title: "Done", symbol: "checkmark", fills: true) { leave() }
                    .accessibilityHint("Returns to the scene")
            }
        }
    }

    private static var noVideoReason: String {
        #if targetEnvironment(simulator)
        "Recording needs a real iPhone. In the Simulator the flow runs, but no video is made."
        #else
        "This take was not recorded."
        #endif
    }

    private func notRecorded(_ reason: String) -> some View {
        doneCard(title: "Can't record", message: reason) {
            Button("Try again", systemImage: "arrow.clockwise") { start() }
                .primaryAction()
            HStack(spacing: Tokens.Space.sm) {
                SecondaryCapsule(title: "Without recording", symbol: "play", fills: true) { start(recording: false) }
                SecondaryCapsule(title: "Done", symbol: "checkmark", fills: true) { leave() }
                    .accessibilityHint("Returns to the scene")
            }
        }
    }

    private func doneCard(title: String, message: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.lg) {
            VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                Text(title).font(Tokens.Typo.title).foregroundStyle(Tokens.Palette.ink)
                Text(message).font(Tokens.Typo.subhead).foregroundStyle(Tokens.Palette.ink2)
            }
            .fixedSize(horizontal: false, vertical: true)
            action()
        }
        .padding(Tokens.Space.lg)
        .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))
    }

    // MARK: Actions

    /// Recording starts first (ReplayKit may ask for consent), then a 3-second countdown, then cues begin
    /// from the opening state.
    private func start(recording wantsRecording: Bool = true) {
        switch phase {
        case .ready, .finished, .notRecorded: break
        default: return  // already starting, armed, counting down, recording or saving
        }
        guard cameraTarget == nil else { return }
        armedTake = false
        // Set before any await, so a second press is ignored.
        phase = wantsRecording ? .starting : .countdown(Layout.countdownSeconds)
        run?.cancel()
        store.setMode(.perform)
        run = Task {
            guard let capturing = await beginCapture(wantsRecording) else { return }
            await countdown(capturing: capturing)
        }
    }

    /// Start recording now (so the permission alert is answered with the phone in hand), then wait for the
    /// Watch's Start.
    private func arm() {
        guard phase == .ready, cameraTarget == nil else { return }
        armedTake = true
        phase = .starting
        run?.cancel()
        store.setMode(.perform)
        run = Task {
            guard let capturing = await beginCapture(true) else { return }
            phase = .armed(capturing: capturing)
        }
    }

    /// Start on the Watch: from Ready it starts like the on-screen Start; when armed it runs the countdown.
    /// Any other state ignores it.
    private func watchStart(fromScreen: Bool = false) {
        switch phase {
        case .ready where !fromScreen && cameraTarget == nil:
            start()
        case .armed(let capturing):
            run?.cancel()
            run = Task { await countdown(capturing: capturing) }
        default:
            break
        }
    }

    /// Leave the armed state without a take: the recording so far is discarded.
    private func disarm() {
        guard case let .armed(capturing) = phase else { return }
        run?.cancel()
        if capturing { Task { _ = try? await ScreenRecording.stop() } }
        store.setMode(.setup)
        phase = .ready
    }

    /// Returns whether a recording is capturing, or nil after showing why it could not start.
    private func beginCapture(_ wantsRecording: Bool) async -> Bool? {
        guard wantsRecording else { return false }
        do {
            try await ScreenRecording.start()
            return true
        } catch ScreenRecording.Failure.simulator {
            // Same flow as on a phone, so it can be rehearsed; nothing is captured.
            return false
        } catch {
            phase = .notRecorded(ScreenRecording.words(for: error))
            return nil
        }
    }

    private func countdown(capturing: Bool) async {
        for n in stride(from: Layout.countdownSeconds, through: 1, by: -1) {
            phase = .countdown(n)
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
        }
        store.beginPerformance()
        phase = .recording(since: .now, capturing: capturing)
    }

    /// Back to the scene, on whichever camera is live.
    private func leave() {
        run?.cancel()
        if store.mode != .setup { store.setMode(.setup) }
        backToSetup()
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

/// A quiet capsule action beside the red control, or in a row of choices.
struct SecondaryCapsule: View {
    let title: String
    let symbol: String
    /// Inside a card: fills its share of the row and draws no chrome of its own (no glass on glass).
    var fills = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(Tokens.Typo.subhead)
                .fontWeight(.semibold)
                .foregroundStyle(Tokens.Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: !fills, vertical: true)
                .padding(.horizontal, fills ? Tokens.Space.xs : Tokens.Space.sm)
                .frame(maxWidth: fills ? .infinity : nil, minHeight: Tokens.Space.touch)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(CapsuleChrome(isOn: !fills))
    }
}

private struct CapsuleChrome: ViewModifier {
    let isOn: Bool
    func body(content: Content) -> some View {
        if isOn { content.cameraPanel(Capsule()) } else { content }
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
