//  RecordMoveSheet.swift
//  "Record my move": pick the remote, press Record, 3-2-1, one second of moving, then Save or Redo.
//  Everything runs from the iPhone; `MoveRecorder` talks to the Watch or reads the AirPods.

import SwiftUI

struct RecordMoveSheet: View {
    @Environment(MoveRecorder.self) private var recorder
    @Environment(\.dismiss) private var dismiss
    @State private var remote: MoveRemote

    init(remote: MoveRemote = .airPods) {
        _remote = State(initialValue: remote)
    }

    private var isBusy: Bool {
        switch recorder.state {
        case .countdown, .recording: true
        default: false
        }
    }

    private var anyRemote: Bool { MoveRemote.allCases.contains { recorder.isAvailable($0) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.lg) {
                    remotePicker
                    stage
                        .frame(maxWidth: .infinity)
                        .padding(Tokens.Space.lg)
                        .kitPanel()
                }
                .padding(Tokens.Space.md)
            }
            .background(Tokens.Palette.paper)
            .navigationTitle("Record my move")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .disabled(isBusy)
                }
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(isBusy)
        .onAppear {
            // Start on a remote that works, if the suggested one doesn't.
            if !recorder.isAvailable(remote), let ready = MoveRemote.allCases.first(where: { recorder.isAvailable($0) }) {
                remote = ready
            }
        }
        .onDisappear { recorder.cancel() }
    }

    // MARK: Remote

    private var remotePicker: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Text("Remote")
                .font(Tokens.Typo.eyebrow)
                .foregroundStyle(Tokens.Palette.ink2)
                .textCase(.uppercase)
            VStack(spacing: 0) {
                ForEach(MoveRemote.allCases) { option in
                    remoteRow(option)
                    if option != MoveRemote.allCases.last { Hairline() }
                }
            }
            .kitPanel()
        }
    }

    private func remoteRow(_ option: MoveRemote) -> some View {
        let available = recorder.isAvailable(option)
        let selected = option == remote
        let detail = recorder.unavailableReason(option)
            ?? (recorder.hasMove(option) ? "Recorded" : "Not recorded")
        return Button {
            remote = option
        } label: {
            HStack(spacing: Tokens.Space.sm) {
                Image(systemName: option.symbol)
                    .font(Tokens.Typo.headline)
                    .frame(width: Tokens.Space.touch)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                    Text(option.title)
                        .font(Tokens.Typo.body)
                        .foregroundStyle(available ? Tokens.Palette.ink : Tokens.Palette.ink3)
                    Text(detail)
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
                Spacer(minLength: Tokens.Space.xs)
                if selected && available {
                    Image(systemName: "checkmark")
                        .font(Tokens.Typo.headline)
                        .foregroundStyle(Tokens.accent.fill)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: Tokens.Space.touch)
            .padding(.horizontal, Tokens.Space.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!available || isBusy)
        .accessibilityLabel(option.title)
        .accessibilityValue(detail)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Stage

    @ViewBuilder
    private var stage: some View {
        if !anyRemote {
            message(
                symbol: "dot.radiowaves.left.and.right",
                title: "A remote is needed",
                detail: "Open Magic Trick Cam on your Apple Watch, or put in AirPods with head tracking. Then record your move here."
            )
        } else {
            switch recorder.state {
            case .idle:
                VStack(spacing: Tokens.Space.lg) {
                    message(
                        symbol: remote.symbol,
                        title: recorder.hasMove(remote) ? "Record a new move" : "Teach it your move",
                        detail: remote == .watch
                            ? "Press Record. After 3, 2, 1, do your wrist move once. You have one second."
                            : "Press Record. After 3, 2, 1, do your head move once. You have one second."
                    )
                    PrimaryButton("Record", systemImage: "record.circle") { recorder.record(remote) }
                        .disabled(!recorder.isAvailable(remote))
                }

            case .countdown(let n):
                VStack(spacing: Tokens.Space.sm) {
                    Text("Get ready")
                        .font(Tokens.Typo.headline)
                        .foregroundStyle(Tokens.Palette.ink2)
                    Text("\(n)")
                        .font(Tokens.Typo.display)
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.snappy, value: n)
                }
                .frame(minHeight: 160)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Get ready, \(n)")

            case .recording:
                VStack(spacing: Tokens.Space.sm) {
                    Image(systemName: "record.circle.fill")
                        .font(Tokens.Typo.display)
                        .foregroundStyle(Tokens.Palette.negative)
                        .symbolEffect(.pulse)
                        .accessibilityHidden(true)
                    Text("Do your move now")
                        .font(Tokens.Typo.title)
                }
                .frame(minHeight: 160)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Recording. Do your move now.")

            case .captured:
                VStack(spacing: Tokens.Space.lg) {
                    message(symbol: "checkmark.circle", title: "Got it", detail: "Save this move, or redo it if it wasn't quite right.")
                    VStack(spacing: Tokens.Space.sm) {
                        PrimaryButton("Save") { recorder.save() }
                        PrimaryButton("Redo", systemImage: "arrow.counterclockwise", kind: .secondary) { recorder.redo() }
                    }
                }

            case .tooStill:
                VStack(spacing: Tokens.Space.lg) {
                    message(symbol: "tortoise", title: "Move more", detail: "That was too small to recognise. Try a bigger, sharper move.")
                    PrimaryButton("Try again", systemImage: "arrow.counterclockwise") { recorder.redo() }
                }

            case .saved:
                VStack(spacing: Tokens.Space.lg) {
                    message(
                        symbol: "checkmark.seal",
                        title: "Saved as \(remote.gesture.title)",
                        detail: "Pick it as a trigger in the cue editor. \(takesText)"
                    )
                    if recorder.canRecordAgain {
                        PrimaryButton("Record it again to make it more reliable", kind: .quiet) { recorder.record(remote) }
                    }
                }

            case .failed(let reason):
                VStack(spacing: Tokens.Space.lg) {
                    message(symbol: "exclamationmark.triangle", title: "That didn't work", detail: reason)
                    PrimaryButton("Try again", systemImage: "arrow.counterclockwise") { recorder.record(remote) }
                        .disabled(!recorder.isAvailable(remote))
                }
            }
        }
    }

    private var takesText: String {
        let takes = recorder.takes(remote)
        return takes == 1 ? "Recorded once." : "Recorded \(takes) times."
    }

    private func message(symbol: String, title: String, detail: String) -> some View {
        VStack(spacing: Tokens.Space.sm) {
            Image(systemName: symbol)
                .font(Tokens.Typo.title)
                .foregroundStyle(Tokens.accent.fill)
                .accessibilityHidden(true)
            Text(title)
                .font(Tokens.Typo.title)
                .multilineTextAlignment(.center)
            Text(detail)
                .font(Tokens.Typo.body)
                .foregroundStyle(Tokens.Palette.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    RecordMoveSheet()
        .environment(MoveRecorder(watchLink: WatchLink(), headLink: HeadLink()))
}
