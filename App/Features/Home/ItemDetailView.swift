//  ItemDetailView.swift
//  The detail pane: empty, locked (feature gate) or the item itself.

import SwiftUI

struct ItemDetailView: View {
    @Environment(PurchaseService.self) private var purchases
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: SampleItem?
    let showPaywall: (Placement) -> Void

    var body: some View {
        Group {
            if let item {
                if item.isPro && !purchases.isPro {
                    locked(item)
                } else {
                    content(item)
                }
            } else {
                ContentUnavailableView(
                    "Choose an item",
                    systemImage: "sidebar.left",
                    description: Text("Pick something from the list to see it here.")
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Tokens.Palette.paper)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: item?.id) {
            guard let item else { return }
            RenderSignal.mark(item.isPro && !purchases.isPro ? .locked : .detail)
        }
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: purchases.isPro)
    }

    private func content(_ item: SampleItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.md) {
                HStack(spacing: Tokens.Space.xs) {
                    Text(item.isPro ? "Pro sample" : "Sample")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink3)
                    Text("\(item.minutes) min read")
                        .font(Tokens.Typo.dataSmall)
                        .foregroundStyle(Tokens.Palette.ink3)
                }
                Text(item.title)
                    .font(Tokens.Typo.display)
                    .foregroundStyle(Tokens.Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Hairline()
                Text(item.body)
                    .font(Tokens.Typo.prose)
                    .foregroundStyle(Tokens.Palette.ink2)
            }
            .frame(maxWidth: Tokens.Space.readingWidth, alignment: .leading)
            .padding(.horizontal, Tokens.Space.md)
            .padding(.vertical, Tokens.Space.lg)
            .frame(maxWidth: .infinity)
        }
    }

    private func locked(_ item: SampleItem) -> some View {
        ContentUnavailableView {
            Label("This item is part of Pro", systemImage: "lock")
        } description: {
            Text("Subscribe to open it, along with every other Pro item.")
        } actions: {
            Button("See Pro plans") { showPaywall(.paywallFeatureGate) }
                .primaryAction()
        }
    }
}

#Preview("Locked") {
    NavigationStack {
        ItemDetailView(item: SampleItem.all.last, showPaywall: { _ in })
    }
    .environment(PurchaseService(adaptyKey: nil))
    .appRoot()
}
