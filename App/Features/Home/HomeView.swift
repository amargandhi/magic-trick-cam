//  HomeView.swift
//  The list column. On a narrow screen it is the whole screen; on a wide one it is the left pane.

import SwiftUI

struct HomeView: View {
    @Environment(PurchaseService.self) private var purchases
    @Binding var selection: SampleItem.ID?
    let showPaywall: (Placement) -> Void
    @State private var showsWrist = false

    var body: some View {
        List(selection: $selection) {
            #if DEBUG
            if LaunchOptions.isDemo && purchases.isPro {
                Section {
                    Label("Pro is still active from an earlier test purchase. In Xcode, open Debug > StoreKit > Manage Transactions, delete the transactions, then run again.", systemImage: "exclamationmark.triangle")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink)
                } header: {
                    Text("Debug · demo not clean")
                }
            }
            #endif
            Section {
                Button { showsWrist = true } label: {
                    Label("Live from Apple Watch", systemImage: "applewatch.radiowaves.left.and.right")
                        .font(Tokens.Typo.body)
                        .foregroundStyle(Tokens.Palette.ink)
                }
                .listRowBackground(Tokens.Palette.paper)
                .listRowSeparatorTint(Tokens.Palette.line)
                .accessibilityHint("Shows heart rate and wrist motion from your Watch")
            }
            Section {
                ForEach(SampleItem.all) { item in
                    NavigationLink(value: item.id) {
                        ItemRow(item: item, isLocked: item.isPro && !purchases.isPro)
                    }
                    .listRowBackground(Tokens.Palette.paper)
                    .listRowSeparatorTint(Tokens.Palette.line)
                }
            } header: {
                // A plain list draws footers as rows, so the sample label lives in the header.
                Text("Sample items, for layout only")
            }
        }
        // Plain rows on paper with hairline separators, like the kit, rather than rounded inset groups.
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Tokens.Palette.paper)
        .navigationTitle("Magic Trick Cam")
        .renderSignal(.home)
        .sheet(isPresented: $showsWrist) { WristLiveView() }
        .task { if LaunchScreen.requested == .wrist { showsWrist = true } }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if purchases.isPro {
                    Label("Pro active", systemImage: "checkmark.seal")
                        .labelStyle(.titleAndIcon)
                        .font(Tokens.Typo.subhead)
                        .foregroundStyle(Tokens.Palette.ink2)
                } else {
                    Button { showPaywall(.paywallSettings) } label: {
                        Label("Get Pro", systemImage: "seal")
                            .labelStyle(.titleOnly)
                    }
                    // Ink, not the accent: the accent is for the one primary action and selection.
                    .tint(Tokens.Palette.ink)
                    .accessibilityHint("Shows the Pro plans")
                }
            }
        }
    }
}

private struct ItemRow: View {
    let item: SampleItem
    let isLocked: Bool

    @Environment(\.kitAccent) private var accent
    /// `.increased` while the row is selected on the accent highlight (sidebar on a wide screen).
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        let onAccent = prominence == .increased
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
                Text(item.title)
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(onAccent ? accent.on : Tokens.Palette.ink)
                if isLocked {
                    Image(systemName: "lock")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(onAccent ? accent.on : Tokens.Palette.ink3)
                }
            }
            Text(item.summary)
                .font(Tokens.Typo.subhead)
                .foregroundStyle(onAccent ? accent.on : Tokens.Palette.ink2)
        }
        .padding(.vertical, Tokens.Space.xxs)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isLocked ? "Needs Pro" : "")
    }
}

#Preview {
    NavigationStack {
        HomeView(selection: .constant(nil), showPaywall: { _ in })
    }
    .environment(PurchaseService(adaptyKey: nil))
    .appRoot()
}
