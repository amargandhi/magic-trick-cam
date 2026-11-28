//  EmptyState.swift
//  Says plainly what is missing and offers the one next step.

import SwiftUI

public struct EmptyState: View {
    private let systemImage: String
    private let title: String
    private let message: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    public init(systemImage: String,
                title: String,
                message: String,
                actionTitle: String? = nil,
                action: (() -> Void)? = nil) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: Tokens.Space.md) {
            Image(systemName: systemImage)
                .font(.system(.largeTitle, weight: .light))
                .foregroundStyle(Tokens.Palette.ink3)
                .frame(width: Tokens.Space.xxl + Tokens.Space.lg, height: Tokens.Space.xxl + Tokens.Space.lg)
                .overlay {
                    Circle().strokeBorder(Tokens.Palette.line, style: StrokeStyle(lineWidth: Tokens.Stroke.border, dash: [4, 4]))
                }
                .accessibilityHidden(true)
            VStack(spacing: Tokens.Space.xs) {
                Text(title)
                    .font(Tokens.Typo.titleSerif)
                    .foregroundStyle(Tokens.Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(Tokens.Typo.prose)
                    .foregroundStyle(Tokens.Palette.ink2)
            }
            .multilineTextAlignment(.center)
            if let actionTitle, let action {
                // Hugs its title when it fits; at the largest text sizes it takes the column and wraps,
                // instead of forcing the whole screen wider than the window.
                ViewThatFits(in: .horizontal) {
                    PrimaryButton(actionTitle, kind: .secondary, action: action)
                        .fixedSize(horizontal: true, vertical: false)
                    PrimaryButton(actionTitle, kind: .secondary, action: action)
                }
                .padding(.top, Tokens.Space.xs)
            }
        }
        .padding(Tokens.Space.lg)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }
}

#Preview("EmptyState") {
    EmptyState(systemImage: "tray",
               title: "Nothing here yet",
               message: "Your sessions appear here once you finish the first one.",
               actionTitle: "Start a session") {}
        .frame(maxHeight: .infinity)
        .kitRoot()
}
