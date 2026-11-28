//  OnboardingView.swift
//  Local first-launch onboarding. Works offline. Replace the pages with the real story
//  (or fetch them from the Adapty placement `onboarding.first_launch`).

import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    private let pages = OnboardingPage.all

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabView(selection: $index) {
                    ForEach(pages.indices, id: \.self) { i in
                        page(pages[i]).tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                VStack(spacing: Tokens.Space.md) {
                    progress
                    Button {
                        if isLast {
                            onFinish()
                        } else {
                            withAnimation(Tokens.Motion.resolved(reduceMotion: reduceMotion)) { index += 1 }
                        }
                    } label: {
                        Text(isLast ? "Get started" : "Next")
                    }
                    .primaryAction()
                }
                .frame(maxWidth: Layout.paywallColumn)
                .padding(.horizontal, Tokens.Space.md)
                .padding(.bottom, Tokens.Space.md)
            }
            .background(Tokens.Palette.paper.ignoresSafeArea())
            .toolbar {
                if !isLast {
                    ToolbarItem(placement: .topBarTrailing) {
                        // A Label keeps the title when the closed iPhone Duo moves bars to a side rail;
                        // titleOnly stops the toolbar collapsing it to a bare glyph.
                        Button(action: onFinish) {
                            Label("Skip", systemImage: "forward.end")
                                .labelStyle(.titleOnly)
                        }
                        .tint(Tokens.Palette.ink)
                        .accessibilityHint("Closes the introduction")
                    }
                }
            }
        }
        .sensoryFeedback(Tokens.Haptic.select, trigger: index)
        .task {
            // Debug smoke test (-onboardingStep n): animate forward, which animates token colours.
            if let step = LaunchOptions.onboardingStep {
                try? await Task.sleep(for: .seconds(Tokens.Motion.slow))
                withAnimation(Tokens.Motion.resolved(reduceMotion: reduceMotion)) {
                    index = min(step, pages.count - 1)
                }
                try? await Task.sleep(for: .seconds(Tokens.Motion.slow * 2))
            }
            RenderSignal.mark(.onboarding)
        }
    }

    private var isLast: Bool { index == pages.count - 1 }

    private func page(_ page: OnboardingPage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.md) {
                Image(systemName: page.symbol)
                    .font(Tokens.Typo.dataLarge)
                    .foregroundStyle(Tokens.Palette.ink2)
                    .accessibilityHidden(true)
                Text(page.title)
                    .font(Tokens.Typo.display)
                    .foregroundStyle(Tokens.Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(page.body)
                    .font(Tokens.Typo.prose)
                    .foregroundStyle(Tokens.Palette.ink2)
            }
            .frame(maxWidth: Layout.paywallColumn, alignment: .leading)
            .padding(.horizontal, Tokens.Space.md)
            .padding(.top, Tokens.Space.xxl)
            .frame(maxWidth: .infinity)
        }
    }

    /// Step beads: filled for done and current, ring for still to come. Shape, not colour alone.
    private var progress: some View {
        HStack(spacing: Tokens.Space.xs) {
            ForEach(pages.indices, id: \.self) { i in
                Capsule()
                    .fill(i <= index ? Tokens.Palette.ink : Tokens.Palette.line)
                    .frame(width: i == index ? Tokens.Space.lg : Tokens.Space.xs, height: Tokens.Space.xxs)
            }
        }
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: index)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(index + 1) of \(pages.count)")
    }
}

nonisolated struct OnboardingPage: Hashable, Sendable {
    let symbol: String
    let title: String
    let body: String

    static let all: [OnboardingPage] = [
        OnboardingPage(
            symbol: "sparkle",
            title: "Something useful in seconds",
            body: "Open the app and you are one tap from a result. No account needed."
        ),
        OnboardingPage(
            symbol: "rectangle.split.2x1",
            title: "Open it up for more room",
            body: "On iPhone Duo the outer screen keeps it simple. Open the phone and you get two panes."
        ),
        OnboardingPage(
            symbol: "checkmark.seal",
            title: "Pro when you want it",
            body: "Try Pro free first. You can cancel any time in Settings."
        ),
    ]
}

#Preview {
    OnboardingView {}
        .appRoot()
}
