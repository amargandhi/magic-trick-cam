//  ProposalCard.swift
//  An agent or a rule proposes one change. Nothing changes until the person accepts, and one tap
//  reverts it: title, before → after, the reason, Accept. After Accept the card shows the new value
//  and an inline "Undo" row for a few seconds.
//
//  The caller owns the change through `isAccepted`: apply the new value while it is true, the old one
//  while it is false. The before and after values share one row; on Accept the old value and the arrow
//  fade and the new value slides into their place on the kit's motion curve (a fade under Reduce Motion).
//  With VoiceOver running, the Undo row stays until it is used: a 5 s window is too short to reach.

import SwiftUI

public struct ProposalCard: View {
    private let source: String
    private let title: String
    private let before: String
    private let after: String
    private let reason: String
    private let beforeLabel: String
    private let afterLabel: String
    private let acceptedLabel: String
    private let acceptTitle: String
    private let declineTitle: String
    private let undoSeconds: Double
    @Binding private var isAccepted: Bool
    private let onDecline: (() -> Void)?

    @State private var showsUndo = false
    @State private var accepts = 0
    @State private var undos = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - source: who proposes, in plain words ("Suggestion", "From your last three runs").
    ///   - before: the current value, already formatted ("45:00").
    ///   - after: the proposed value ("42:30").
    ///   - reason: one or two sentences on why. Say what it is based on; no confidence numbers.
    ///   - isAccepted: `true` once accepted. Undo sets it back to `false`.
    ///   - undoSeconds: how long the inline Undo row stays after Accept.
    ///   - onDecline: pass a handler to show a quiet second button ("Not now").
    public init(source: String = "Suggestion",
                title: String,
                before: String,
                after: String,
                reason: String,
                beforeLabel: String = "Now",
                afterLabel: String = "Proposed",
                acceptedLabel: String = "Accepted",
                acceptTitle: String = "Accept",
                declineTitle: String = "Not now",
                undoSeconds: Double = 5,
                isAccepted: Binding<Bool>,
                onDecline: (() -> Void)? = nil) {
        self.source = source
        self.title = title
        self.before = before
        self.after = after
        self.reason = reason
        self.beforeLabel = beforeLabel
        self.afterLabel = afterLabel
        self.acceptedLabel = acceptedLabel
        self.acceptTitle = acceptTitle
        self.declineTitle = declineTitle
        self.undoSeconds = undoSeconds
        self._isAccepted = isAccepted
        self.onDecline = onDecline
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.md) {
            VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                HStack(spacing: Tokens.Space.xxs) {
                    Image(systemName: "sparkles")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink2) // neutral: the accent is for actions only
                        .accessibilityHidden(true)
                    Text(source).kitEyebrow()
                }
                Text(title)
                    .font(Tokens.Typo.titleSerif)
                    .foregroundStyle(Tokens.Palette.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            change
            Text(reason)
                .font(Tokens.Typo.subhead)
                .foregroundStyle(Tokens.Palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
            if !isAccepted {
                actions.transition(.opacity)
            } else if showsUndo {
                undoRow.transition(.opacity)
            }
        }
        .padding(Tokens.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitPanel()
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: isAccepted)
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: showsUndo)
        .sensoryFeedback(Tokens.Haptic.success, trigger: accepts)
        .sensoryFeedback(Tokens.Haptic.select, trigger: undos)
        .task(id: accepts) {
            // The Undo window. A new Accept restarts it; Undo ends it early.
            guard showsUndo, !voiceOver else { return }
            try? await Task.sleep(for: .seconds(undoSeconds))
            if !Task.isCancelled { showsUndo = false }
        }
        .onChange(of: isAccepted) { _, accepted in
            // Reverted from outside (the caller's own Undo, or a reset).
            if !accepted { showsUndo = false }
        }
    }

    // MARK: Before → after

    /// One row. The proposed value keeps its identity in both states, so on Accept it travels to the
    /// leading edge while the old value and the arrow fade out.
    private var change: some View {
        let stacked = typeSize.isAccessibilitySize
        let row = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.xs))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: Tokens.Space.sm))
        return row {
            if !isAccepted {
                // Same size as the proposed value, so both labels share one baseline; ink2 and the arrow
                // carry the difference.
                figure(beforeLabel, before, font: Tokens.Typo.dataLarge, color: Tokens.Palette.ink2)
                    .transition(.opacity)
                Image(systemName: stacked ? "arrow.down" : "arrow.right")
                    .font(Tokens.Typo.subhead.weight(.semibold))
                    .foregroundStyle(Tokens.Palette.ink3)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
            figure(isAccepted ? acceptedLabel : afterLabel, after, font: Tokens.Typo.dataLarge,
                   color: Tokens.Palette.ink, check: isAccepted)
                .geometryGroup()
            if isAccepted {
                if !stacked { Spacer(minLength: 0) }
                Text("Was \(before)")
                    .font(Tokens.Typo.dataSmall)
                    .monospacedDigit()
                    .strikethrough(true, color: Tokens.Palette.ink2)
                    // ink2: ink3 under a strikethrough was too faint on the dark sheet.
                    .foregroundStyle(Tokens.Palette.ink2)
                    .accessibilityLabel("Was \(before)")
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func figure(_ label: String, _ value: String, font: Font, color: Color, check: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            HStack(spacing: Tokens.Space.xxs) {
                if check {
                    // State is a shape and a word, not colour alone.
                    Bead(.check, size: Tokens.Space.md).transition(.opacity)
                }
                Text(label)
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink2)
            }
            Text(value)
                .font(font)
                .monospacedDigit()
                .foregroundStyle(color)
        }
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: Tokens.Space.xxs) {
            PrimaryButton(acceptTitle) {
                isAccepted = true
                showsUndo = true
                accepts += 1
                AccessibilityNotification.Announcement("Changed to \(after). Undo is available.").post()
            }
            if let onDecline {
                PrimaryButton(declineTitle, kind: .quiet, action: onDecline)
            }
        }
    }

    private var undoRow: some View {
        HStack(spacing: Tokens.Space.xs) {
            Text("Changed to \(Text(after).font(Tokens.Typo.dataSmall).foregroundStyle(Tokens.Palette.ink))")
                .font(Tokens.Typo.caption)
                .monospacedDigit()
                .foregroundStyle(Tokens.Palette.ink2)
            Spacer(minLength: Tokens.Space.xs)
            Button("Undo") {
                isAccepted = false
                showsUndo = false
                undos += 1
            }
            .buttonStyle(KitButtonStyle(kind: .secondary))
            .fixedSize()
        }
        .padding(.leading, Tokens.Space.sm)
        .padding(.trailing, Tokens.Space.xs)
        .padding(.vertical, Tokens.Space.xs)
        .background(Tokens.Palette.soft)
        .overlay(alignment: .bottomLeading) {
            if !voiceOver && !reduceMotion {
                UndoCountdown(seconds: undoSeconds)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous))
    }
}

/// A hairline that drains over the Undo window. Linear on purpose: it is a clock, not a transition.
private struct UndoCountdown: View {
    let seconds: Double
    @State private var remaining = 1.0

    var body: some View {
        Rectangle()
            .fill(Tokens.Palette.ink3)
            .frame(height: Tokens.Stroke.selected)
            .scaleEffect(x: remaining, anchor: .leading)
            .onAppear {
                withAnimation(.linear(duration: seconds)) { remaining = 0 }
            }
            .accessibilityHidden(true)
    }
}

#Preview("ProposalCard") {
    @Previewable @State var accepted = false

    ScrollView {
        VStack(spacing: Tokens.Space.md) {
            ProposalCard(title: "Move the goal to 42:30",
                         before: "45:00", after: "42:30",
                         reason: "Based on your last three sessions, which all finished under 43 minutes. Sample data.",
                         isAccepted: $accepted, onDecline: {})
            ProposalCard(source: "Rule: rest day after two hard days",
                         title: "Swap Thursday for a rest day",
                         before: "Intervals", after: "Rest",
                         reason: "Tuesday and Wednesday were both hard. Sample data.",
                         isAccepted: .constant(true))
        }
        .padding(Tokens.Space.md)
    }
    .kitRoot()
}
