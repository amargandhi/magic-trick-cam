//  OnboardingPager.swift
//  Quiz-style personalisation: one question per step, progress on top, answers
//  kept in an observable model you can read afterwards (and send to your
//  paywall / analytics as user attributes).

import SwiftUI
import Observation

public struct OnboardingStep: Identifiable, Hashable, Sendable {
    public struct Option: Identifiable, Hashable, Sendable {
        public let id: String
        public var title: String
        public var detail: String?
        public var systemImage: String?

        public init(id: String, title: String, detail: String? = nil, systemImage: String? = nil) {
            self.id = id
            self.title = title
            self.detail = detail
            self.systemImage = systemImage
        }
    }

    public let id: String
    public var eyebrow: String?
    public var title: String
    /// Why you are asking. People answer honestly when they know.
    public var subtitle: String?
    public var options: [Option]
    public var allowsMultiple: Bool

    public init(id: String, eyebrow: String? = nil, title: String, subtitle: String? = nil,
                options: [Option], allowsMultiple: Bool = false) {
        self.id = id
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.options = options
        self.allowsMultiple = allowsMultiple
    }

    /// Placeholder steps for previews and the gallery.
    public static let samples: [OnboardingStep] = [
        OnboardingStep(id: "goal", eyebrow: "About you", title: "What brings you here?",
                       subtitle: "We use this to choose what you see first.",
                       options: [
                        Option(id: "focus", title: "Focus better", detail: "Fewer distractions, longer sessions", systemImage: "scope"),
                        Option(id: "habit", title: "Build a habit", detail: "A little, every day", systemImage: "repeat"),
                        Option(id: "calm", title: "Feel calmer", detail: "Wind down on purpose", systemImage: "leaf"),
                       ]),
        OnboardingStep(id: "time", eyebrow: "Your day", title: "When do you have ten minutes?",
                       subtitle: "Pick all that apply. Reminders follow your answer.",
                       options: [
                        Option(id: "morning", title: "Morning", systemImage: "sunrise"),
                        Option(id: "midday", title: "Midday", systemImage: "sun.max"),
                        Option(id: "evening", title: "Evening", systemImage: "moon"),
                       ], allowsMultiple: true),
        OnboardingStep(id: "level", eyebrow: "Experience", title: "How new is this to you?",
                       options: [
                        Option(id: "new", title: "Brand new"),
                        Option(id: "some", title: "I have tried before"),
                        Option(id: "regular", title: "I do this regularly"),
                       ]),
    ]
}

@MainActor
@Observable
public final class OnboardingModel {
    public let steps: [OnboardingStep]
    public private(set) var index = 0
    /// Step id → selected option ids.
    public private(set) var answers: [String: Set<String>] = [:]
    /// Which way the last move went, for the transition.
    public private(set) var movedForward = true

    public init(steps: [OnboardingStep]) {
        precondition(!steps.isEmpty, "OnboardingModel needs at least one step")
        self.steps = steps
    }

    public var current: OnboardingStep { steps[index] }
    public var isFirst: Bool { index == 0 }
    public var isLast: Bool { index == steps.count - 1 }
    public var canContinue: Bool { !(answers[current.id] ?? []).isEmpty }

    public func isSelected(_ option: OnboardingStep.Option) -> Bool {
        answers[current.id]?.contains(option.id) ?? false
    }

    public func toggle(_ option: OnboardingStep.Option) {
        var chosen = answers[current.id] ?? []
        if current.allowsMultiple {
            if chosen.contains(option.id) { chosen.remove(option.id) } else { chosen.insert(option.id) }
        } else {
            chosen = [option.id]
        }
        answers[current.id] = chosen
    }

    /// Moves on. Returns `true` when the last step was just completed.
    @discardableResult
    public func next() -> Bool {
        guard canContinue else { return false }
        if isLast { return true }
        movedForward = true
        index += 1
        return false
    }

    public func back() {
        guard !isFirst else { return }
        movedForward = false
        index -= 1
    }

    /// The titles chosen for a step, in option order. Handy for a summary screen.
    public func answerTitles(for stepID: String) -> [String] {
        guard let step = steps.first(where: { $0.id == stepID }), let chosen = answers[stepID] else { return [] }
        return step.options.filter { chosen.contains($0.id) }.map(\.title)
    }
}

/// One question per step with a progress bar, a sticky primary button and an optional accessory under
/// the options (a live preview of the answer, such as a ring showing the chosen goal).
public struct OnboardingPager<Accessory: View>: View {
    @Bindable private var model: OnboardingModel
    private let layout: PostureLayout?
    private let continueTitle: String
    private let finishTitle: String
    private let onFinish: ([String: Set<String>]) -> Void
    private let accessory: (OnboardingStep) -> Accessory
    @Environment(\.kitAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var titleFocused: Bool

    /// - Parameters:
    ///   - continueTitle: the button on every step but the last. A verb, never "Continue".
    ///   - finishTitle: the button on the last step. Say where it goes: "See my plan" before a paywall.
    ///   - accessory: drawn under the options of each step, in the same column. Use it to preview the
    ///     answer live (read `model.answers`), so the screen shows what the choice means. Keep it quiet:
    ///     no second primary action.
    public init(model: OnboardingModel,
                layout: PostureLayout? = nil,
                continueTitle: String = "Next",
                finishTitle: String = "See my plan",
                onFinish: @escaping ([String: Set<String>]) -> Void,
                @ViewBuilder accessory: @escaping (OnboardingStep) -> Accessory) {
        self.model = model
        self.layout = layout
        self.continueTitle = continueTitle
        self.finishTitle = finishTitle
        self.onFinish = onFinish
        self.accessory = accessory
    }

    public var body: some View {
        let step = model.current
        PostureAdaptiveContainer(layout: layout) {
            question(step)
                .id(step.id)
                .transition(stepTransition)
        } secondary: {
            VStack(alignment: .leading, spacing: Tokens.Space.lg) {
                options(step)
                accessory(step)
                    .frame(maxWidth: .infinity)
            }
            .id(step.id)
            .transition(stepTransition)
        } footer: {
            PrimaryButton(model.isLast ? finishTitle : continueTitle) {
                let finished = withAnimation(animation) { model.next() }
                if finished { onFinish(model.answers) } else { titleFocused = true }
            }
            .disabled(!model.canContinue)
        }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .sensoryFeedback(Tokens.Haptic.select, trigger: model.answers)
    }

    private var animation: Animation { Tokens.Motion.resolved(Tokens.Motion.slow, reduceMotion: reduceMotion) }

    private var stepTransition: AnyTransition {
        if reduceMotion { return .opacity }
        let edge: Edge = model.movedForward ? .trailing : .leading
        return .asymmetric(insertion: .move(edge: edge).combined(with: .opacity), removal: .opacity)
    }

    // MARK: Header (back + progress)

    private var header: some View {
        HStack(spacing: Tokens.Space.sm) {
            // Out of the layout on the first step (not just transparent), so the progress bar starts at
            // the column edge there instead of floating 44 pt in.
            if !model.isFirst {
                Button {
                    withAnimation(animation) { model.back() }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(Tokens.Typo.headline)
                        .frame(width: Tokens.Space.touch, height: Tokens.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Tokens.Palette.ink)
                .accessibilityLabel("Back")
                .transition(.opacity)
            }

            HStack(spacing: Tokens.Space.xxs) {
                ForEach(model.steps.indices, id: \.self) { i in
                    Capsule()
                        .fill(i <= model.index ? accent.fill : Tokens.Palette.line)
                        .frame(height: Tokens.Space.xxs)
                }
            }
            .animation(animation, value: model.index)

            Text("\(model.index + 1)/\(model.steps.count)")
                .font(Tokens.Typo.dataSmall)
                .foregroundStyle(Tokens.Palette.ink3)
                .frame(minWidth: Tokens.Space.touch, minHeight: Tokens.Space.touch, alignment: .trailing)
        }
        .padding(.trailing, Tokens.Space.md)
        // The column edge on the first step; later the back button's hit area starts near the edge.
        .padding(.leading, model.isFirst ? Tokens.Space.md : Tokens.Space.xxs)
        .animation(animation, value: model.isFirst)
        .background(Tokens.Palette.paper)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Progress")
        .accessibilityValue("Step \(model.index + 1) of \(model.steps.count)")
    }

    // MARK: Question

    private func question(_ step: OnboardingStep) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            if let eyebrow = step.eyebrow {
                Text(eyebrow).kitEyebrow()
            }
            Text(step.title)
                .font(Tokens.Typo.display)
                .foregroundStyle(Tokens.Palette.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            if let subtitle = step.subtitle {
                Text(subtitle)
                    .font(Tokens.Typo.prose)
                    .foregroundStyle(Tokens.Palette.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Options

    private func options(_ step: OnboardingStep) -> some View {
        // When any option has a detail line, every row keeps room for one, so the rows share one height.
        let reservesDetail = step.options.contains { $0.detail != nil }
        return VStack(spacing: Tokens.Space.sm) {
            ForEach(Array(step.options.enumerated()), id: \.element.id) { index, option in
                let isSelected = model.isSelected(option)
                let shape = RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous)
                Button {
                    model.toggle(option)
                } label: {
                    HStack(spacing: Tokens.Space.sm) {
                        if let symbol = option.systemImage {
                            Image(systemName: symbol)
                                .font(Tokens.Typo.headline)
                                .foregroundStyle(isSelected ? accent.fill : Tokens.Palette.ink2)
                                .frame(width: Tokens.Space.lg)
                                .accessibilityHidden(true)
                        }
                        ZStack(alignment: .leading) {
                            if reservesDetail && option.detail == nil {
                                // An invisible title and detail: the row is as tall as its neighbours and
                                // its title is centred in that height.
                                VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                                    Text(verbatim: " ").font(Tokens.Typo.headline)
                                    Text(verbatim: " ").font(Tokens.Typo.caption)
                                }
                                .hidden()
                                .accessibilityHidden(true)
                            }
                            VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                                Text(option.title).font(Tokens.Typo.headline).foregroundStyle(Tokens.Palette.ink)
                                if let detail = option.detail {
                                    Text(detail).font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink2)
                                }
                            }
                        }
                        Spacer(minLength: Tokens.Space.xs)
                        Bead(isSelected ? .check : .ring)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(Tokens.Space.md)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch + Tokens.Space.sm, alignment: .leading)
                    .background(isSelected ? accent.soft : Tokens.Palette.sheet, in: shape)
                    .overlay {
                        shape.strokeBorder(isSelected ? accent.fill : Tokens.Palette.line,
                                           lineWidth: isSelected ? Tokens.Stroke.selected : Tokens.Stroke.border)
                    }
                    .contentShape(shape)
                }
                .buttonStyle(KitPressStyle())
                .animation(Tokens.Motion.resolved(Tokens.Motion.quick, reduceMotion: reduceMotion), value: isSelected)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .kitStagger(index: index)
            }
            if step.allowsMultiple {
                Text("Choose one or more")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

public extension OnboardingPager where Accessory == EmptyView {
    /// A pager with nothing under the options.
    init(model: OnboardingModel,
         layout: PostureLayout? = nil,
         continueTitle: String = "Next",
         finishTitle: String = "See my plan",
         onFinish: @escaping ([String: Set<String>]) -> Void) {
        self.init(model: model, layout: layout, continueTitle: continueTitle, finishTitle: finishTitle,
                  onFinish: onFinish) { _ in EmptyView() }
    }
}

#Preview("OnboardingPager") {
    @Previewable @State var model = OnboardingModel(steps: OnboardingStep.samples)
    OnboardingPager(model: model) { answers in
        print(answers)
    }
    .kitRoot()
}
