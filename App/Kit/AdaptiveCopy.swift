//  AdaptiveCopy.swift
//  Personalised headline, subheadline and benefit order from one short goal, written on the
//  device by Apple's Foundation Models framework. It always returns within a hard deadline:
//  if the model is unavailable, slow, throws, or writes something that fails validation, the
//  caller's template is used instead, and the result says which path ran.
//
//  The model chooses words and order. It never writes a number: benefit text stays human-written
//  (the model only picks benefit ids), and any digit, currency sign or number word is rejected.
//
//      let service = AdaptiveCopyService()             // keep one, e.g. in @State
//      service.prewarm()                               // a second or more before you need it
//      let result = await service.copy(for: request)   // returns by the deadline (default 2.5 s)
//      AdaptiveCopyChip(source: result.source) { showStandard.toggle() }
//
//  Every Foundation Models symbol here was checked against FoundationModels.swiftinterface in the
//  iOS 27.2 simulator SDK. No streaming: one `respond` call, so there are no snapshots to merge.

import SwiftUI
import FoundationModels

// MARK: - What the model writes

/// Guided-generation output. Properties are generated in declaration order, headline first.
@Generable(description: "Copy for a subscription screen, personalised to one goal")
nonisolated public struct AdaptiveCopy: Sendable, Hashable {
    @Guide(description: "Headline about the goal. Sentence case, at most eight words, no digits.")
    public var headline: String

    @Guide(description: "One plain sentence on how the app helps with this goal. No digits, prices or promises.")
    public var subheadline: String

    /// `.count(3)` fixes the length only; duplicates and unknown ids are rejected in validation.
    @Guide(description: "Ids of the three most relevant benefits, most relevant first, copied exactly from the list", .count(3))
    public var benefitIDs: [String]

    public init(headline: String, subheadline: String, benefitIDs: [String]) {
        self.headline = headline
        self.subheadline = subheadline
        self.benefitIDs = benefitIDs
    }
}

/// One benefit from the app's own catalogue. The title is human-written and may contain numbers;
/// the model only sees it to choose the order.
nonisolated public struct AdaptiveBenefit: Identifiable, Hashable, Sendable {
    /// Short, stable and lowercase, such as "reminders".
    public let id: String
    public let title: String
    public let systemImage: String?

    public init(id: String, title: String, systemImage: String? = nil) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
    }
}

/// Everything one call needs, including the deterministic template used on any failure.
nonisolated public struct AdaptiveCopyRequest: Sendable, Hashable {
    /// The person's goal in their own words, such as "Sleep better".
    public var goal: String
    /// The catalogue to order. Give at least three.
    public var benefits: [AdaptiveBenefit]
    /// Human-written copy for this goal. Shown as is when the model path fails.
    public var template: AdaptiveCopy
    /// Optional plain facts for the model, such as "Prefers mornings". Keep numbers out.
    public var notes: [String]

    public init(goal: String, benefits: [AdaptiveBenefit], template: AdaptiveCopy, notes: [String] = []) {
        self.goal = goal
        self.benefits = benefits
        self.template = template
        self.notes = notes
    }
}

// MARK: - Which path ran

/// Why the on-device model cannot run, from `SystemLanguageModel.Availability`.
nonisolated public enum AdaptiveCopyUnavailability: Sendable, Hashable {
    case deviceNotEligible, appleIntelligenceOff, modelNotReady, other
}

nonisolated public enum AdaptiveCopyFallbackReason: Sendable, Hashable {
    case unavailable(AdaptiveCopyUnavailability)
    case unsupportedLocale
    /// The deadline passed. The model task may still be running; its result is discarded.
    case timedOut
    case modelError(String)
    /// The model wrote something that broke a rule in `AdaptiveCopyRules`.
    case rejected(String)
    /// The person tapped "Use standard".
    case standardChosen

    /// Short technical description for logs and debug screens.
    public var summary: String {
        switch self {
        case .unavailable(let why):
            switch why {
            case .deviceNotEligible: "unavailable: device not eligible"
            case .appleIntelligenceOff: "unavailable: Apple Intelligence is off"
            case .modelNotReady: "unavailable: model not ready"
            case .other: "unavailable"
            }
        case .unsupportedLocale: "unsupported language"
        case .timedOut: "deadline passed"
        case .modelError(let what): "model error: \(what)"
        case .rejected(let rule): "rejected: \(rule)"
        case .standardChosen: "standard chosen"
        }
    }

    /// Words the person may see. Nil for failures that stay silent (timeout, errors, rejection).
    public var userFacing: String? {
        switch self {
        case .unavailable(.appleIntelligenceOff): "Apple Intelligence is off"
        case .unavailable(.modelNotReady): "On-device model still downloading"
        case .unavailable: "Not available on this device"
        case .unsupportedLocale: "Not available in your language"
        case .timedOut, .modelError, .rejected, .standardChosen: nil
        }
    }
}

nonisolated public enum AdaptiveCopySource: Sendable, Hashable {
    /// Written on this device by the system model, and it passed validation.
    case model
    /// The request's template.
    case fallback(AdaptiveCopyFallbackReason)

    public var isModel: Bool { self == .model }
}

nonisolated public struct AdaptiveCopyResult: Sendable, Hashable {
    /// What to show.
    public let copy: AdaptiveCopy
    /// The whole catalogue in display order: the chosen benefits first, then the rest.
    public let benefits: [AdaptiveBenefit]
    public let source: AdaptiveCopySource
    /// From the call to the result, including any wait for the deadline.
    public let latency: Duration
    /// What the model wrote when validation rejected it. For debug screens only.
    public let draft: AdaptiveCopy?
    /// Output tokens reported by the model (iOS 27 and later).
    public let outputTokens: Int?
    let template: AdaptiveCopy
    let catalogue: [AdaptiveBenefit]

    public var milliseconds: Int {
        let parts = latency.components
        return Int(parts.seconds) * 1000 + Int(parts.attoseconds / 1_000_000_000_000_000)
    }

    /// The request's template in place of this result: the "Use standard" revert. Instant, no model.
    public func standard() -> AdaptiveCopyResult {
        AdaptiveCopyResult(copy: template,
                           benefits: AdaptiveCopyRules.ordered(catalogue, by: template.benefitIDs),
                           source: .fallback(.standardChosen),
                           latency: .zero, draft: nil, outputTokens: nil,
                           template: template, catalogue: catalogue)
    }
}

// MARK: - Validation

/// What model copy must satisfy before it is shown. Anything else falls back to the template.
nonisolated public struct AdaptiveCopyRules: Sendable, Hashable {
    public var headlineLength: ClosedRange<Int>
    public var subheadlineLength: ClosedRange<Int>
    public var bannedWords: Set<String>

    public init(headlineLength: ClosedRange<Int> = 8...60,
                subheadlineLength: ClosedRange<Int> = 20...120,
                bannedWords: Set<String> = AdaptiveCopyRules.claimWords.union(AdaptiveCopyRules.numberWords)) {
        self.headlineLength = headlineLength
        self.subheadlineLength = subheadlineLength
        self.bannedWords = bannedWords
    }

    public static let standard = AdaptiveCopyRules()

    /// Promises and pricing words that belong to a human, not the model.
    public static let claimWords: Set<String> = [
        "free", "guarantee", "guaranteed", "guarantees", "cure", "cures", "best", "price", "prices",
        "discount", "offer", "deal", "sale", "trial", "cheap", "cheapest", "percent", "miracle",
        "instantly", "proven",
    ]

    /// Spelled-out numbers. Digits are caught separately.
    public static let numberWords: Set<String> = [
        "zero", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven",
        "twelve", "fifteen", "twenty", "thirty", "forty", "fifty", "hundred", "thousand", "million",
        "billion", "half", "double", "triple", "twice", "dozen",
    ]

    /// The first rule the copy breaks, or nil when it may be shown.
    public func violation(in copy: AdaptiveCopy, benefits: [AdaptiveBenefit]) -> String? {
        let fields = [("headline", copy.headline, headlineLength), ("subheadline", copy.subheadline, subheadlineLength)]
        for (name, text, limit) in fields {
            if !limit.contains(text.count) { return "\(name) length \(text.count)" }
            if let found = text.first(where: \.isNumber) { return "\(name) has a number (\(found))" }
            if let found = text.first(where: { $0.isCurrencySymbol || "%‰#".contains($0) }) {
                return "\(name) has \(found)"
            }
            if text.unicodeScalars.contains(where: \.properties.isEmojiPresentation) { return "\(name) has an emoji" }
            let words = text.lowercased().split { !$0.isLetter }.map(String.init)
            if let word = words.first(where: bannedWords.contains) { return "\(name) says \"\(word)\"" }
        }
        let known = Set(benefits.map(\.id))
        if copy.benefitIDs.isEmpty { return "no benefits" }
        if let unknown = copy.benefitIDs.first(where: { !known.contains($0) }) { return "unknown benefit \"\(unknown)\"" }
        if Set(copy.benefitIDs).count != copy.benefitIDs.count { return "repeated benefit" }
        return nil
    }

    /// The catalogue with `ids` first, in that order, then everything else in catalogue order.
    public static func ordered(_ catalogue: [AdaptiveBenefit], by ids: [String]) -> [AdaptiveBenefit] {
        var seen = Set<String>()
        let picked = ids.compactMap { id in catalogue.first { $0.id == id } }.filter { seen.insert($0.id).inserted }
        return picked + catalogue.filter { !seen.contains($0.id) }
    }
}

nonisolated extension AdaptiveCopy {
    /// Tidies spacing and quotes, turns "!" into ".", and maps ids onto the catalogue ignoring case.
    /// Punctuation only: words are never changed.
    func normalised(for catalogue: [AdaptiveBenefit]) -> AdaptiveCopy {
        let ids = benefitIDs.map { raw in
            let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return catalogue.first { $0.id.lowercased() == key }?.id ?? key
        }
        return AdaptiveCopy(headline: Self.tidy(headline), subheadline: Self.tidy(subheadline), benefitIDs: ids)
    }

    private static func tidy(_ text: String) -> String {
        var result = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let quotes: Set<Character> = ["\"", "'", "“", "”", "‘", "’"]
        while let first = result.first, quotes.contains(first) { result.removeFirst() }
        while let last = result.last, quotes.contains(last) { result.removeLast() }
        return result.replacing("!", with: ".")
    }
}

// MARK: - Service

/// Checks availability, prewarms, generates against a real deadline, validates, and falls back.
/// Each call uses a fresh session so goals never leak into each other; the next one is prewarmed.
@MainActor
public final class AdaptiveCopyService {
    nonisolated public static let defaultInstructions = """
        You write short, plain copy in UK English for an app's subscription screen. \
        You get one person's goal and a list of the app's benefits. \
        Write a headline about their goal and one supporting sentence, \
        then pick the three benefits that help most with that goal, most relevant first. \
        Use sentence case. Never write digits, numbers, prices, percentages, discounts, time limits \
        or promises of results, even when the goal contains numbers: refer to the goal in words. \
        No exclamation marks, emoji or quotation marks. Use only benefit ids from the list.
        """

    /// The fixed start of every prompt, processed early by `prewarm()`.
    nonisolated static let promptPrefix = "Goal:"

    public let deadline: Duration
    public let rules: AdaptiveCopyRules
    private let instructions: String
    private var nextSession: LanguageModelSession?
    typealias Stub = @MainActor @Sendable (AdaptiveCopyRequest) async throws -> AdaptiveCopy
    private let stub: Stub?

    public init(deadline: Duration = .milliseconds(2500),
                rules: AdaptiveCopyRules = .standard,
                instructions: String = AdaptiveCopyService.defaultInstructions) {
        self.deadline = deadline
        self.rules = rules
        self.instructions = instructions
        self.stub = nil
    }

    /// Tests and debug probes only: `stub` replaces the system model and the availability check, so the
    /// deadline, validation and fallback can be exercised where the model cannot run (the simulator).
    /// Never ship it: a stub result is reported as `.model`, and the chip would claim on-device writing.
    init(deadline: Duration = .milliseconds(2500), rules: AdaptiveCopyRules = .standard, stub: @escaping Stub) {
        self.deadline = deadline
        self.rules = rules
        self.instructions = Self.defaultInstructions
        self.stub = stub
    }

    /// Why the model cannot run now, or nil when it can. Cheap. Read it before promising AI copy.
    public var unavailableReason: AdaptiveCopyFallbackReason? {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return model.supportsLocale() ? nil : .unsupportedLocale
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return .unavailable(.deviceNotEligible)
            case .appleIntelligenceNotEnabled: return .unavailable(.appleIntelligenceOff)
            case .modelNotReady: return .unavailable(.modelNotReady)
            @unknown default: return .unavailable(.other)
            }
        }
    }

    /// True when a session is ready and has been asked to load the model.
    public var isPrewarmed: Bool { nextSession != nil }

    /// Creates the next session and asks the system to load the model and the fixed instructions.
    /// Call when there is at least a second before `copy(for:)`, for example when onboarding starts.
    public func prewarm() {
        guard nextSession == nil, unavailableReason == nil else { return }
        let session = LanguageModelSession(instructions: instructions)
        session.prewarm(promptPrefix: Prompt(Self.promptPrefix))
        nextSession = session
    }

    /// Personalised copy, or the template. Never throws and never waits past `deadline`.
    public func copy(for request: AdaptiveCopyRequest) async -> AdaptiveCopyResult {
        let clock = ContinuousClock()
        let start = clock.now
        func result(_ source: AdaptiveCopySource, _ copy: AdaptiveCopy, draft: AdaptiveCopy? = nil, tokens: Int? = nil) -> AdaptiveCopyResult {
            AdaptiveCopyResult(copy: copy,
                               benefits: AdaptiveCopyRules.ordered(request.benefits, by: copy.benefitIDs),
                               source: source, latency: clock.now - start, draft: draft, outputTokens: tokens,
                               template: request.template, catalogue: request.benefits)
        }

        let outcome: Outcome<Generated>
        if let stub {
            outcome = await Self.race(deadline: deadline) { Generated(copy: try await stub(request), outputTokens: nil) }
        } else {
            if let reason = unavailableReason { return result(.fallback(reason), request.template) }
            let session = nextSession ?? LanguageModelSession(instructions: instructions)
            nextSession = nil
            defer { prewarm() }
            let prompt = Self.prompt(for: request)
            outcome = await Self.race(deadline: deadline) {
                let response = try await session.respond(to: Prompt(prompt),
                                                         generating: AdaptiveCopy.self,
                                                         options: GenerationOptions(samplingMode: .greedy))
                var tokens: Int?
                if #available(iOS 27.0, *) { tokens = response.usage.output.totalTokenCount }
                return Generated(copy: response.content, outputTokens: tokens)
            }
        }

        switch outcome {
        case .timedOut:
            return result(.fallback(.timedOut), request.template)
        case .failed(let error):
            return result(.fallback(.modelError(Self.describe(error))), request.template)
        case .finished(let generated):
            let draft = generated.copy.normalised(for: request.benefits)
            if let rule = rules.violation(in: draft, benefits: request.benefits) {
                return result(.fallback(.rejected(rule)), request.template, draft: draft, tokens: generated.outputTokens)
            }
            return result(.model, draft, tokens: generated.outputTokens)
        }
    }

    nonisolated static func prompt(for request: AdaptiveCopyRequest) -> String {
        var lines = ["\(promptPrefix) \(request.goal.prefix(120))"]
        if !request.notes.isEmpty { lines.append("About them: " + request.notes.joined(separator: "; ")) }
        lines.append("Benefits:")
        lines += request.benefits.map { "- \($0.id): \($0.title)" }
        return lines.joined(separator: "\n")
    }

    // MARK: Deadline

    private nonisolated struct Generated: Sendable {
        let copy: AdaptiveCopy
        let outputTokens: Int?
    }

    private nonisolated enum Outcome<Value: Sendable>: Sendable {
        case finished(Value)
        case failed(any Error)
        case timedOut
    }

    /// Resumes with whichever comes first, the work or the deadline, and never awaits the loser.
    /// Cancellation is cooperative, so a late model task may run on; its result is dropped.
    private static func race<Value: Sendable>(deadline: Duration,
                                              _ work: @escaping @MainActor @Sendable () async throws -> Value) async -> Outcome<Value> {
        await withCheckedContinuation { continuation in
            FirstOf(continuation).start(deadline: deadline, work)
        }
    }

    @MainActor
    private final class FirstOf<Value: Sendable> {
        private var continuation: CheckedContinuation<Outcome<Value>, Never>?
        private var worker: Task<Void, Never>?
        private var timer: Task<Void, Never>?

        init(_ continuation: CheckedContinuation<Outcome<Value>, Never>) {
            self.continuation = continuation
        }

        func start(deadline: Duration, _ work: @escaping @MainActor @Sendable () async throws -> Value) {
            worker = Task { [self] in
                do { resolve(.finished(try await work())) } catch { resolve(.failed(error)) }
            }
            timer = Task { [self] in
                guard (try? await Task.sleep(for: deadline, tolerance: .milliseconds(10))) != nil else { return }
                resolve(.timedOut)
            }
        }

        private func resolve(_ outcome: Outcome<Value>) {
            guard let continuation else { return }
            self.continuation = nil
            timer?.cancel()
            if case .timedOut = outcome { worker?.cancel() }
            continuation.resume(returning: outcome)
        }
    }

    // MARK: Errors

    /// iOS 27 throws `LanguageModelError` and friends; iOS 26 throws `LanguageModelSession.GenerationError`.
    nonisolated static func describe(_ error: any Error) -> String {
        if error is CancellationError { return "cancelled" }
        if #available(iOS 27.0, *) {
            if let error = error as? LanguageModelError {
                switch error {
                case .guardrailViolation: return "guardrail violation"
                case .refusal: return "refusal"
                case .rateLimited: return "rate limited"
                case .contextSizeExceeded: return "context size exceeded"
                case .unsupportedLanguageOrLocale: return "unsupported language"
                case .unsupportedGenerationGuide: return "unsupported guide"
                case .timeout: return "system timeout"
                default: return "language model error"
                }
            }
            if error is SystemLanguageModel.Error { return "assets unavailable" }
            if error is LanguageModelSession.Error { return "concurrent requests" }
            if error is GeneratedContent.ParsingError { return "decoding failure" }
        } else if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation: return "guardrail violation"
            case .refusal: return "refusal"
            case .rateLimited: return "rate limited"
            case .exceededContextWindowSize: return "context size exceeded"
            case .unsupportedLanguageOrLocale: return "unsupported language"
            case .unsupportedGuide: return "unsupported guide"
            case .decodingFailure: return "decoding failure"
            case .assetsUnavailable: return "assets unavailable"
            case .concurrentRequests: return "concurrent requests"
            @unknown default: return "generation error"
            }
        }
        // Bridged errors, such as the simulator's "operation not allowed" (FoundationModels.LanguageModelError -1).
        let bridged = error as NSError
        return "\(bridged.domain) \(bridged.code)"
    }
}

// MARK: - Chip

/// The honest caption under a personalised headline: where the words came from, and the way back.
///
///     AdaptiveCopyChip(source: shown.source) { showStandard.toggle() }
///
/// `nil` source means generation is running. Model copy offers "Use standard"; a chosen standard
/// offers "Use personalised". Other fallbacks make no claim of generation and offer no action.
public struct AdaptiveCopyChip: View {
    private let source: AdaptiveCopySource?
    private let fallbackText: String
    private let action: (() -> Void)?

    /// - Parameters:
    ///   - fallbackText: what to say when the template is shown, such as "Chosen for your goal".
    ///   - action: toggles between model copy and the standard copy.
    public init(source: AdaptiveCopySource?, fallbackText: String = "Chosen for your goal", action: (() -> Void)? = nil) {
        self.source = source
        self.fallbackText = fallbackText
        self.action = action
    }

    public var body: some View {
        // One line when it fits; otherwise the caption wraps and the action drops below it.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Tokens.Space.xs) {
                caption.fixedSize()
                if let actionTitle, let action {
                    Text(verbatim: "·").font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink3).accessibilityHidden(true)
                    button(actionTitle, action).fixedSize()
                }
            }
            VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                caption
                if let actionTitle, let action { button(actionTitle, action) }
            }
        }
        .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch, alignment: .leading)
        .sensoryFeedback(Tokens.Haptic.select, trigger: source)
    }

    private var caption: some View {
        HStack(alignment: .center, spacing: Tokens.Space.xs) {
            Bead(bead, color: Tokens.Palette.agent, size: Tokens.Space.sm)
            Text(label)
                .font(Tokens.Typo.caption)
                .foregroundStyle(Tokens.Palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Tokens.Typo.caption.weight(.semibold))
                .underline()
                .foregroundStyle(Tokens.Palette.ink)
                .frame(minHeight: Tokens.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(source == .model ? "Shows the standard wording instead" : "Shows the wording written for your goal")
    }

    private var label: String {
        switch source {
        case nil: "Writing for your goal on this iPhone"
        case .model: "Written on this iPhone for your goal"
        case .fallback(.standardChosen): "Standard wording"
        case .fallback(let reason): [fallbackText, reason.userFacing].compactMap { $0 }.joined(separator: " · ")
        }
    }

    private var actionTitle: String? {
        switch source {
        case .model: "Use standard"
        case .fallback(.standardChosen): "Use personalised"
        default: nil
        }
    }

    private var bead: Bead.Kind {
        switch source {
        case nil: .dashed
        case .model: .filled
        case .fallback: .ring
        }
    }
}

#Preview("AdaptiveCopy") {
    @Previewable @State var showStandard = false
    let catalogue = [
        AdaptiveBenefit(id: "plan", title: "A plan that adapts each week"),
        AdaptiveBenefit(id: "reminders", title: "Reminders at the right moment"),
        AdaptiveBenefit(id: "progress", title: "Progress you can see"),
        AdaptiveBenefit(id: "coaching", title: "Short daily coaching"),
    ]
    let template = AdaptiveCopy(headline: "A plan built around your goal",
                                subheadline: "Small steps each day, chosen for what you want to change.",
                                benefitIDs: ["plan", "reminders", "progress"])
    let written = AdaptiveCopyResult(
        copy: AdaptiveCopy(headline: "Rest that carries you through the day",
                           subheadline: "A calmer evening routine and a steady wake time, one night at a time.",
                           benefitIDs: ["reminders", "plan", "progress"]),
        benefits: AdaptiveCopyRules.ordered(catalogue, by: ["reminders", "plan", "progress"]),
        source: .model, latency: .milliseconds(840), draft: nil, outputTokens: nil,
        template: template, catalogue: catalogue)
    let shown = showStandard ? written.standard() : written

    ScrollView {
        VStack(alignment: .leading, spacing: Tokens.Space.lg) {
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                Text(shown.copy.headline).font(Tokens.Typo.display)
                Text(shown.copy.subheadline).font(Tokens.Typo.prose).foregroundStyle(Tokens.Palette.ink2)
                AdaptiveCopyChip(source: shown.source) { showStandard.toggle() }
            }
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                ForEach(shown.benefits) { Text($0.title).font(Tokens.Typo.body) }
            }
            Hairline()
            Text("Chip states").kitEyebrow()
            AdaptiveCopyChip(source: nil)
            AdaptiveCopyChip(source: .fallback(.timedOut))
            AdaptiveCopyChip(source: .fallback(.unavailable(.appleIntelligenceOff)))
        }
        .padding(Tokens.Space.md)
    }
    .kitRoot()
}
