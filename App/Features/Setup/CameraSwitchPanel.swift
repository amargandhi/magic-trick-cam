//  CameraSwitchPanel.swift
//  Switching the live camera, used by the scene and by Perform. To the front camera the phone must be turned
//  round first, under the back camera, so the placed objects end up on the screen side where the front camera
//  will see them: the panel coaches the turn, waits until the objects have been on the screen side for a
//  moment while the phone is held still, and only then switches. To the back camera it switches at once.

import SwiftUI

struct CameraSwitchPanel: View {
    let target: StageCamera
    /// Called once the switch has finished: nil on success, or the reason it failed.
    let finished: (CameraSwitchError?) -> Void
    let cancel: () -> Void

    @Environment(StageStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSwitching = false

    private var isTurned: Bool { target == .back || store.itemsOnScreenSide }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.md) {
            HStack(alignment: .center, spacing: Tokens.Space.md) {
                Group {
                    if isSwitching {
                        ProgressView()
                    } else {
                        Image(systemName: isTurned ? "hand.raised" : "arrow.trianglehead.2.clockwise.rotate.90")
                            .font(Tokens.Typo.title)
                            .symbolEffect(.rotate, options: .repeating, isActive: !isTurned && !reduceMotion)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .frame(width: Tokens.Space.xxl, height: Tokens.Space.xxl)
                .foregroundStyle(Tokens.Palette.ink)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                    Text(title)
                        .font(Tokens.Typo.headline)
                        .foregroundStyle(Tokens.Palette.ink)
                    Text(detail)
                        .font(Tokens.Typo.subhead)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
            }

            if !isSwitching {
                Button("Cancel", action: cancel)
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(Tokens.Palette.ink)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
                    .accessibilityHint("Stays on the \(target == .front ? "back" : "front") camera")
            }
        }
        .padding(Tokens.Space.lg)
        .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: isTurned)
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: isSwitching)
        .sensoryFeedback(Tokens.Haptic.success, trigger: isTurned) { _, turned in turned }
        // Restarts whenever the phone turns: switch once it has stayed turned for a moment.
        .task(id: isTurned) {
            guard isTurned, !isSwitching else { return }
            if target == .front {
                guard (try? await Task.sleep(for: .seconds(Layout.holdStill))) != nil else { return }
            }
            guard !isSwitching else { return }
            isSwitching = true
            // Not tied to this view's task, so a change of `isTurned` mid-switch cannot cancel the hand-over.
            Task {
                let error = await store.switchCamera(to: target)
                isSwitching = false
                finished(error)
            }
        }
    }

    private var title: String {
        if target == .back { return "Switching to the back camera. Hold the phone still." }
        if isSwitching { return "Switching to the front camera" }
        return isTurned ? "Hold the phone still" : "Turn the phone round so the screen faces your stage"
    }

    private var detail: String {
        if target == .back { return "The back camera comes on in a moment." }
        if isSwitching { return "Keep the phone still." }
        if isTurned { return "The front camera comes on in a moment." }
        return "The front camera sees what is on the screen side."
    }
}

/// The live camera as a compact control. It always names the camera that is on ("Camera: Back"), never
/// the one a tap would switch to, and never "Back" on its own, which reads as "go back".
struct LiveCameraButton: View {
    /// Icon only, like the Camera app's flip control, where the top bar is crowded.
    var compact = false
    let action: () -> Void
    @Environment(StageStore.self) private var store

    var body: some View {
        Button(action: action) {
            HStack(spacing: compact ? Tokens.Space.xs : Tokens.Space.xxs) {
                Image(systemName: "arrow.triangle.2.circlepath.camera")
                    .font(compact ? Tokens.Typo.headline : Tokens.Typo.subhead)
                if !compact {
                    Text("Camera: \(store.camera.title)")
                        .font(Tokens.Typo.subhead)
                        .fontWeight(.semibold)
                        // Never clipped: beside the remotes the words tighten, then shrink a little.
                        .lineLimit(1)
                        .minimumScaleFactor(Layout.cameraNameMinScale)
                }
            }
            .foregroundStyle(Tokens.Palette.ink)
            .padding(.horizontal, compact ? 0 : Tokens.Space.sm)
            .frame(minWidth: Tokens.Space.touch, minHeight: Tokens.Space.touch)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .cameraPanel(Capsule())
        .disabled(store.isSwitchingCamera || (!store.supportsFrontCamera && store.camera == .back))
        .accessibilityLabel("Camera: \(store.camera.title)")
        .accessibilityHint(store.supportsFrontCamera || store.camera == .front
                           ? "Switches to the \(store.camera == .back ? "front" : "back") camera"
                           : CameraSwitchError.unsupported.message)
    }
}
