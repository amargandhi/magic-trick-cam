//  KitGallery.swift
//  Every component on one screen. Use it as the demo "design system" page and as
//  the place to copy call sites from.

import SwiftUI

public struct KitGallery: View {
    @State private var accent: KitAccent = Tokens.accent
    @State private var planID = Plan.samples[0].id
    @State private var isLoading = true
    @State private var confetti = 0
    @State private var goalSeconds = 45.0 * 60
    @State private var glasses = 8.0
    @State private var proposalAccepted = false
    @State private var committed = false
    @State private var unfoldWide = true
    @State private var unfoldSelection = UnfoldSample.all[0]
    @State private var rollingSessions = 0.0

    private let accents: [KitAccent] = [.proof, .raspberry, .teal]

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.xl) {
                    intro
                    section("Full screens") { screens }
                    section("DetentRuler") { rulers }
                    section("ProposalCard") { proposals }
                    section("HoldToCommitButton") { holds }
                    section("UnfoldReveal") { unfold }
                    section("ScrubChart") { scrubCharts }
                    section("RollingValue") { rollingValues }
                    section("PrimaryButton") { buttons }
                    section("GlassCard") { cards }
                    section("StatTile") { stats }
                    section("Charts") { charts }
                    section("PlanPicker") {
                        VStack(spacing: Tokens.Space.md) {
                            PlanPicker(plans: Plan.samples, selection: $planID, axis: .horizontal)
                            PlanPicker(plans: Plan.samples, selection: $planID)
                        }
                    }
                    section("TrialTimeline") {
                        TrialTimeline(trialDays: Plan.samples[0].trialDays ?? 7,
                                      price: Plan.samples[0].price, period: Plan.samples[0].period)
                            .padding(Tokens.Space.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .kitPanel()
                    }
                    section("SkeletonShimmer") { skeletons }
                    section("EmptyState") {
                        EmptyState(systemImage: "tray", title: "Nothing here yet",
                                   message: "Your sessions appear here once you finish the first one.",
                                   actionTitle: "Start a session") {}
                            .kitPanel()
                    }
                    section("Confetti") {
                        PrimaryButton("Celebrate", systemImage: "sparkles", kind: .secondary) { confetti += 1 }
                    }
                    section("Tokens") { tokens }
                }
                .padding(Tokens.Space.md)
                .frame(maxWidth: Tokens.Space.readingWidth)
                .frame(maxWidth: .infinity)
            }
            .confetti(trigger: confetti, origin: UnitPoint(x: 0.5, y: 0.6))
            .sensoryFeedback(Tokens.Haptic.success, trigger: confetti)
            .background(Tokens.Palette.paper.ignoresSafeArea())
            .navigationTitle("Kit")
            .navigationBarTitleDisplayMode(.inline)
        }
        .kitRoot(accent: accent)
    }

    // MARK: Sections

    private var intro: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            Text("Component kit").kitEyebrow()
            Text("Paper, ink and one accent").font(Tokens.Typo.display)
            Text("Sans operates, serif explains, tabular figures state facts. Change the accent and everything follows.")
                .font(Tokens.Typo.prose)
                .foregroundStyle(Tokens.Palette.ink2)
            Picker("Accent", selection: $accent) {
                ForEach(accents, id: \.name) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.top, Tokens.Space.xs)
        }
    }

    private var screens: some View {
        VStack(spacing: 0) {
            screenLink("PaywallHero", detail: "Benefits, plans, trial timeline, CTA") { PaywallDemo() }
            Hairline()
            screenLink("CompactDuoPaywall", detail: "Plan prices and CTA above the fold on short screens") {
                CompactPaywallDemo()
            }
            Hairline()
            screenLink("ReceiptPaywall", detail: "A result, then one offer") { ReceiptPaywallDemo() }
            Hairline()
            screenLink("UnfoldReveal", detail: "Detail pane beside the list when wide") { UnfoldDemo() }
            Hairline()
            screenLink("OnboardingPager", detail: "Quiz steps with stored answers") { OnboardingDemo() }
            Hairline()
            screenLink("PostureAdaptiveContainer", detail: "Compact, two-pane, tabletop") { PostureDemo() }
            Hairline()
            screenLink("SuccessMoment", detail: "Stamped check and confetti") {
                SuccessMoment(title: "You are in", message: "Your trial has started. Cancel any time in Settings.")
                    .background(Tokens.Palette.paper.ignoresSafeArea())
            }
        }
        .kitPanel()
    }

    private func screenLink(_ title: String, detail: String, @ViewBuilder destination: @escaping () -> some View) -> some View {
        NavigationLink {
            destination().kitAccent(accent)
        } label: {
            HStack(spacing: Tokens.Space.sm) {
                VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                    // Type names are code, so they are the one place the mono face appears.
                    Text(title).font(Tokens.Typo.code).foregroundStyle(Tokens.Palette.ink)
                    Text(detail).font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink2)
                }
                Spacer(minLength: Tokens.Space.xs)
                Image(systemName: "chevron.right")
                    .font(Tokens.Typo.caption.weight(.semibold))
                    .foregroundStyle(Tokens.Palette.ink3)
                    .accessibilityHidden(true)
            }
            .padding(Tokens.Space.md)
            .frame(minHeight: Tokens.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var rulers: some View {
        VStack(spacing: Tokens.Space.lg) {
            DetentRuler("Goal time", value: $goalSeconds, in: (40 * 60)...(70 * 60), step: 15, majorEvery: 4,
                        format: DetentFormat.time, spoken: DetentFormat.spokenTime)
            DetentRuler("Daily goal", value: $glasses, in: 1...12, majorEvery: 4, unit: "glasses")
        }
    }

    private var scrubCharts: some View {
        // Real dates ending today, so the weekday always matches the date.
        let points = SampleData.focusPoints()
        return VStack(alignment: .leading, spacing: Tokens.Space.md) {
            Text("Sample data. Touch and drag to scrub.").font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink3)
            ScrubChart("Focus minutes", points: points, goal: 30, unit: "min")
            Hairline()
            // Held on one point, as it looks mid-scrub.
            ScrubChart("Focus minutes", points: points, style: .area, unit: "min", selectedIndex: 9)
        }
        .padding(Tokens.Space.md)
        .kitPanel()
    }

    private var rollingValues: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.md) {
            Text("Sample data").font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink3)
            RollingValue("Saved this month", value: 128.4 + rollingSessions * 12.5, delta: 12.5,
                         format: RollingFormat.currency(code: "GBP"))
            Hairline()
            RollingValue("Best time", value: 45 * 60 - rollingSessions * 20, delta: -20, lowerIsBetter: true,
                         format: DetentFormat.time, spoken: DetentFormat.spokenTime)
            Hairline()
            RollingValue("Today", value: 12_480 + rollingSessions * 317, unit: "steps")
            HStack(spacing: Tokens.Space.sm) {
                PrimaryButton("Undo", kind: .quiet) { rollingSessions -= 1 }
                PrimaryButton("Log a session", kind: .secondary) { rollingSessions += 1 }
            }
        }
        .padding(Tokens.Space.md)
        .kitPanel()
    }

    private var proposals: some View {
        VStack(spacing: Tokens.Space.sm) {
            ProposalCard(title: "Move the goal to 42:30",
                         before: "45:00", after: "42:30",
                         reason: "Based on your last three sessions, which all finished under 43 minutes. Sample data.",
                         isAccepted: $proposalAccepted, onDecline: {})
            // Already accepted, after the Undo window.
            ProposalCard(source: "Rule: rest after two hard days",
                         title: "Swap Thursday for a rest day",
                         before: "Intervals", after: "Rest",
                         reason: "Tuesday and Wednesday were both hard. Sample data.",
                         isAccepted: .constant(true))
        }
    }

    private var holds: some View {
        VStack(spacing: Tokens.Space.sm) {
            HoldToCommitButton(isCommitted: $committed)
            HoldToCommitButton(isCommitted: .constant(true))
            if committed {
                PrimaryButton("Reset", kind: .quiet) { committed = false }
            }
        }
    }

    private var unfold: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            Toggle("Wide", isOn: $unfoldWide).font(Tokens.Typo.body)
            UnfoldReveal(isWide: unfoldWide, spacing: Tokens.Space.lg) {
                UnfoldSampleList(selection: $unfoldSelection)
            } detail: {
                UnfoldSampleDetail(item: unfoldSelection)
            }
            .padding(Tokens.Space.md)
            .kitPanel()
        }
    }

    private var buttons: some View {
        VStack(spacing: Tokens.Space.sm) {
            PrimaryButton("Start free trial") {}
            PrimaryButton("Processing", isLoading: true) {}
            PrimaryButton("Choose an answer first") {}.disabled(true)
            PrimaryButton("Edit plan", kind: .secondary) {}
            PrimaryButton("Maybe later", kind: .quiet) {}
        }
    }

    private var charts: some View {
        let week = Array(SampleData.dailyFocusMinutes.suffix(7))
        let goal = 30.0
        let daysAtGoal = week.filter { $0 >= goal }.count
        return VStack(alignment: .leading, spacing: Tokens.Space.md) {
            Text("Sample data").font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink3)
            // Defaults: quiet bars, today in the accent, day initials ending in "Today".
            BarTrendView(label: "Focus minutes, last 7 days", values: week, goal: goal)
                .frame(height: Tokens.Space.xxl * 2)
            // Arc, centre and VoiceOver all come from one count and one total, so they cannot disagree.
            HStack(spacing: Tokens.Space.lg) {
                ProgressRingView(label: "Days at goal, last 7 days", value: Double(daysAtGoal),
                                 of: Double(week.count), unit: "days", isHighlighted: true)
                ProgressRingView(label: "Sessions today", value: 3, of: 5, unit: "sessions", isHighlighted: true)
            }
        }
        .padding(Tokens.Space.md)
        .kitPanel()
    }

    private var cards: some View {
        VStack(spacing: Tokens.Space.sm) {
            // Glass floats over content: here a control layer over a plain soft panel. No gradient
            // backdrop and no tint; content itself sits on `.sheet`.
            ZStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                    Text("Content underneath").kitEyebrow()
                    Text("Sessions this week").font(Tokens.Typo.titleSerif)
                    Text("Morning, midday and evening. Sample data.")
                        .font(Tokens.Typo.prose)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
                .padding(Tokens.Space.md)
                .padding(.bottom, Tokens.Space.xxl + Tokens.Space.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Tokens.Palette.soft)

                GlassCard(interactive: true, padding: Tokens.Space.md) {
                    Label("Glass, for the layer that floats", systemImage: "square.3.layers.3d.top.filled")
                        .font(Tokens.Typo.headline)
                }
                .padding(Tokens.Space.sm)
            }
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.panel, style: .continuous))
            GlassCard(.sheet) {
                VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                    Text("Sheet").kitEyebrow()
                    Text("For content in the flow").font(Tokens.Typo.titleSerif)
                }
            }
        }
    }

    private var stats: some View {
        VStack(spacing: Tokens.Space.sm) {
            HStack(spacing: Tokens.Space.sm) {
                StatTile(label: "Streak", value: "12", unit: "days", trend: .up("3 this week"))
                StatTile(label: "Focus", value: "4.5", unit: "h", trend: .down("12%"))
            }
            StatTile(label: "Revenue", value: "—", note: "No outcome yet")
        }
    }

    private var skeletons: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            Toggle("Loading", isOn: $isLoading).font(Tokens.Typo.body)
            if isLoading {
                SkeletonCard()
            }
            StatTile(label: "Sessions", value: "128", trend: .flat("same as last week")).skeleton(isLoading)
        }
    }

    private var tokens: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.md) {
            let swatches: [(String, Color)] = [
                ("paper", Tokens.Palette.paper), ("sheet", Tokens.Palette.sheet), ("soft", Tokens.Palette.soft),
                ("ink", Tokens.Palette.ink), ("ink2", Tokens.Palette.ink2), ("ink3", Tokens.Palette.ink3),
                ("accent", accent.fill), ("positive", Tokens.Palette.positive), ("negative", Tokens.Palette.negative),
            ]
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Tokens.Space.xs)], spacing: Tokens.Space.xs) {
                ForEach(swatches, id: \.0) { name, color in
                    HStack(spacing: Tokens.Space.xs) {
                        Circle().fill(color).frame(width: Tokens.Space.md, height: Tokens.Space.md)
                            .overlay { Circle().strokeBorder(Tokens.Palette.line, lineWidth: Tokens.Stroke.border) }
                        Text(name).font(Tokens.Typo.caption)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Hairline()
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                Text("display — serif").font(Tokens.Typo.display)
                Text("title — sans").font(Tokens.Typo.title)
                Text("headline").font(Tokens.Typo.headline)
                Text("body, for interface text").font(Tokens.Typo.body)
                Text("prose, for explanation").font(Tokens.Typo.prose)
                Text("caption").font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink2)
                Text("eyebrow").kitEyebrow()
                Text("data £1,234.50, tabular").font(Tokens.Typo.data)
                Text("code — PaywallHero").font(Tokens.Typo.code)
            }
            Hairline()
            HStack(spacing: Tokens.Space.md) {
                ForEach([Bead.Kind.filled, .ring, .dashed, .check], id: \.self) { Bead($0) }
                Text("filled · ring · dashed · check").font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink2)
            }
        }
        .padding(Tokens.Space.md)
        .kitPanel()
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            Text(title).kitEyebrow().accessibilityAddTraits(.isHeader)
            content()
        }
    }
}

// MARK: - Full-screen demos

private struct LayoutPicker: View {
    @Binding var layout: PostureLayout?
    var body: some View {
        Picker("Layout", selection: $layout) {
            Text("Auto").tag(PostureLayout?.none)
            Text("Compact").tag(PostureLayout?.some(.compact))
            Text("Two-pane").tag(PostureLayout?.some(.twoPane))
            Text("Tabletop").tag(PostureLayout?.some(.tabletop))
        }
        .pickerStyle(.segmented)
    }
}

private struct PaywallDemo: View {
    @State private var planID = Plan.samples[0].id
    @State private var purchasing = false
    @State private var done = false
    @State private var notice: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PaywallHero(content: .sample, plans: Plan.samples, selection: $planID,
                    isPurchasing: purchasing, notice: notice,
                    onPurchase: { _ in
                        // Stub: no purchase is made in the gallery.
                        purchasing = true
                        notice = nil
                        Task {
                            try? await Task.sleep(for: .seconds(1.2))
                            purchasing = false
                            done = true
                        }
                    },
                    onRestore: { notice = "Nothing to restore on this Apple Account. Sample data." },
                    onClose: { dismiss() })
            .toolbarVisibility(.hidden, for: .navigationBar)
            .fullScreenCover(isPresented: $done) {
                SuccessMoment(title: "You are in", message: "Sample flow. No purchase was made.")
                    .safeAreaInset(edge: .bottom) {
                        PrimaryButton("Done") { done = false }.padding(Tokens.Space.md)
                    }
                    .kitRoot()
            }
    }
}

private struct CompactPaywallDemo: View {
    @State private var planID = Plan.samples[0].id
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Stub: no purchase is made in the gallery.
        CompactDuoPaywall(content: .sample, plans: Plan.samples, selection: $planID,
                          onPurchase: { _ in }, onRestore: {}, onClose: { dismiss() }, onMaybeLater: { dismiss() })
            .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

private struct ReceiptPaywallDemo: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Stub: no purchase is made in the gallery.
        ReceiptPaywall(content: .sample, plan: Plan.samples[0],
                       onPurchase: { _ in }, onRestore: {}, onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                Text("Sample data").kitEyebrow()
                Text("Your morning focus plan").font(Tokens.Typo.titleSerif)
                Text("Focus sessions in the morning and a short review in the evening.")
                    .font(Tokens.Typo.prose)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Tokens.Space.md)
            .kitPanel()
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

// MARK: - UnfoldReveal sample

private struct UnfoldSample: Hashable {
    let name: String
    let time: String
    let detail: String

    static let all = [
        UnfoldSample(name: "Morning", time: "07:30", detail: "A short session before the day starts."),
        UnfoldSample(name: "Midday", time: "12:45", detail: "A reset between two blocks of work."),
        UnfoldSample(name: "Evening", time: "19:00", detail: "A longer session and a two-line review."),
    ]
}

/// The selection is a binding to the caller's state, so it is the same before and after the fold.
private struct UnfoldSampleList: View {
    @Binding var selection: UnfoldSample
    @Environment(\.unfoldShowsDetail) private var showsDetail

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(UnfoldSample.all.enumerated()), id: \.element) { index, item in
                if index > 0 { Hairline() }
                Button {
                    selection = item
                } label: {
                    HStack(spacing: Tokens.Space.sm) {
                        Bead(selection == item ? .filled : .ring)
                        Text(item.name).font(Tokens.Typo.headline).foregroundStyle(Tokens.Palette.ink)
                        Spacer(minLength: Tokens.Space.xs)
                        // The detail pane shows the time when it is open.
                        if !showsDetail {
                            Text(item.time).font(Tokens.Typo.dataSmall).monospacedDigit()
                                .foregroundStyle(Tokens.Palette.ink2)
                        }
                    }
                    .frame(minHeight: Tokens.Space.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == item ? .isSelected : [])
            }
        }
        .sensoryFeedback(Tokens.Haptic.select, trigger: selection)
    }
}

private struct UnfoldSampleDetail: View {
    let item: UnfoldSample

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Text("Sample data").kitEyebrow()
            Text(item.name).font(Tokens.Typo.titleSerif).foregroundStyle(Tokens.Palette.ink)
            Text(item.time).font(Tokens.Typo.data).monospacedDigit().foregroundStyle(Tokens.Palette.ink)
            Text(item.detail).font(Tokens.Typo.prose).foregroundStyle(Tokens.Palette.ink2)
        }
    }
}

private struct UnfoldDemo: View {
    @State private var selection = UnfoldSample.all[0]
    @State private var forced: Bool?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.lg) {
                Picker("Arrangement", selection: $forced) {
                    Text("Auto").tag(Bool?.none)
                    Text("Compact").tag(Bool?.some(false))
                    Text("Wide").tag(Bool?.some(true))
                }
                .pickerStyle(.segmented)
                UnfoldReveal(isWide: forced) {
                    VStack(alignment: .leading, spacing: Tokens.Space.sm) {
                        Text("Sessions").font(Tokens.Typo.display)
                        UnfoldSampleList(selection: $selection)
                    }
                } detail: {
                    UnfoldSampleDetail(item: selection)
                }
            }
            .padding(Tokens.Space.md)
        }
        .background(Tokens.Palette.paper.ignoresSafeArea())
    }
}

private struct OnboardingDemo: View {
    @State private var model = OnboardingModel(steps: OnboardingStep.samples)
    @State private var summary: [String]?

    var body: some View {
        if let summary {
            VStack(alignment: .leading, spacing: Tokens.Space.md) {
                Text("Stored answers").kitEyebrow()
                ForEach(summary, id: \.self) { Text($0).font(Tokens.Typo.code) }
                PrimaryButton("Start again", kind: .secondary) {
                    model = OnboardingModel(steps: OnboardingStep.samples)
                    self.summary = nil
                }
            }
            .padding(Tokens.Space.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Tokens.Palette.paper.ignoresSafeArea())
        } else {
            OnboardingPager(model: model) { answers in
                summary = model.steps.map { step in
                    "\(step.id): \(model.answerTitles(for: step.id).joined(separator: ", "))"
                }
                _ = answers
            }
        }
    }
}

private struct PostureDemo: View {
    @State private var forced: PostureLayout?

    var body: some View {
        PostureAdaptiveContainer(layout: forced) {
            PosturePrimary()
        } secondary: {
            VStack(alignment: .leading, spacing: Tokens.Space.md) {
                Text("Secondary").kitEyebrow()
                LayoutPicker(layout: $forced)
                StatTile(label: "Streak", value: "12", unit: "days", trend: .up("3 this week"))
                StatTile(label: "Focus", value: "4.5", unit: "h")
            }
        } footer: {
            PrimaryButton("Next") {}
        }
        .background(Tokens.Palette.paper.ignoresSafeArea())
    }
}

private struct PosturePrimary: View {
    @Environment(\.postureLayout) private var layout
    @Environment(\.hingePosture) private var hinge

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            Text("Primary").kitEyebrow()
            Text("One layout per posture").font(Tokens.Typo.display)
            Text("Narrow windows read as one column. Wide windows split in two at the fold. Half-open, the content sits on top and the controls below.")
                .font(Tokens.Typo.prose)
                .foregroundStyle(Tokens.Palette.ink2)
            Text("layout: \(layout.rawValue) · hinge: \(hinge.rawValue)")
                .font(Tokens.Typo.code)
                .foregroundStyle(Tokens.Palette.ink3)
        }
    }
}

#Preview("KitGallery") {
    KitGallery()
}

#Preview("KitGallery, dark") {
    KitGallery().preferredColorScheme(.dark)
}
