//  SampleItem.swift
//  Placeholder content so the layout has something to show. Replace with the app's real model.

import Foundation

nonisolated struct SampleItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let summary: String
    let body: String
    let minutes: Int
    /// Locked behind Pro.
    let isPro: Bool

    static let all: [SampleItem] = [
        SampleItem(
            id: "layout",
            title: "Two panes when there’s room",
            summary: "Open an iPhone Duo and the list and the detail sit side by side.",
            body: "This screen is a split view. On a narrow screen it shows one column and slides the detail in. On a wide screen it shows both at once. The selection lives in RootView, so folding or unfolding the phone keeps your place.",
            minutes: 1,
            isPro: false
        ),
        SampleItem(
            id: "paywall",
            title: "A paywall that always opens",
            summary: "Adapty when a key is set, StoreKit when it isn’t.",
            body: "PurchaseService asks Adapty for the paywall placement first. With no key, no network or no products, it asks StoreKit directly, using Products.storekit when you run from Xcode. The app reads one switch, isPro.",
            minutes: 1,
            isPro: false
        ),
        SampleItem(
            id: "tokens",
            title: "Paper, ink and one accent",
            summary: "Colour, type and spacing come from Tokens.swift.",
            body: "Every colour has a light and a dark value. Sans is for the interface, serif for explanation and mono for numbers. Change the accent in one line and the whole app follows.",
            minutes: 1,
            isPro: false
        ),
        SampleItem(
            id: "pro",
            title: "A Pro item",
            summary: "Locked until you subscribe. Try the test purchase.",
            body: "You can read this because Pro is active. In the simulator the purchase came from the StoreKit test file, so no money moved. Put the thing your app unlocks here.",
            minutes: 1,
            isPro: true
        ),
    ]
}
