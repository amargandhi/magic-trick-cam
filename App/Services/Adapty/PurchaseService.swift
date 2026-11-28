//  PurchaseService.swift
//  Everything to do with money, in one observable object.
//
//  - With an Adapty key: Adapty and AdaptyUI activate. A placement with a Flow Builder flow is shown by
//    `PaywallPresenter` as that flow; a placement without one feeds its products to our own PaywallView.
//    Purchases go through Adapty and Pro follows the Adapty access level.
//  - Without a key, or when Adapty or the network fails: products come straight from StoreKit
//    (`Products.storekit` in the simulator and on device when run from Xcode).
//  - `isPro` is true when either Adapty or a current StoreKit entitlement says so, so it still works offline.
//
//  Views read `isPro`, `plans` and `paywallState`, and call `loadPaywall`, `purchase` and `restore`.

import Adapty
import AdaptyUI
import Foundation
import Observation
import os
import StoreKit

@Observable
final class PurchaseService {
    enum Mode: String, Equatable, Sendable {
        case starting, adapty, local
    }

    enum PaywallState: Equatable, Sendable {
        case idle, loading, ready
        case failed(String)
    }

    enum PurchaseOutcome: Equatable, Sendable {
        case purchased, pending, cancelled
        case failed(String)
    }

    enum RestoreOutcome: Equatable, Sendable {
        case restored, nothingToRestore
        case failed(String)
    }

    /// True when this person has Pro. The one place the app checks access.
    private(set) var isPro = false
    private(set) var mode: Mode = .starting
    /// Plans for the last paywall loaded, longest period first.
    private(set) var plans: [StorePlan] = []
    private(set) var paywallState: PaywallState = .idle
    private(set) var isPurchasing = false

    @ObservationIgnored private let adaptyKey: String?
    @ObservationIgnored private var startTask: Task<Void, Never>?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var adaptyRelay: AdaptyProfileRelay?
    @ObservationIgnored private var adaptyProducts: [String: AdaptyPaywallProduct] = [:]
    @ObservationIgnored private var storeProducts: [String: Product] = [:]
    @ObservationIgnored private var adaptyHasPro = false
    @ObservationIgnored private var storeKitHasPro = false
    @ObservationIgnored private var flowsReady = false

    /// - Parameter adaptyKey: the Adapty public SDK key, or nil to use StoreKit only.
    init(adaptyKey: String? = AdaptyKey.fromBundle) {
        self.adaptyKey = adaptyKey
    }

    // MARK: Start

    /// Activates Adapty (when there is a key) and starts listening for transactions.
    /// Runs once; later calls wait for the first. Never blocks on the network.
    func start() async {
        if startTask == nil {
            startTask = Task { await activate() }
        }
        await startTask?.value
    }

    private func activate() async {
        listenForTransactions()
        if let adaptyKey {
            do {
                let relay = AdaptyProfileRelay { [weak self] profile in
                    Task { @MainActor in self?.apply(profile) }
                }
                adaptyRelay = relay
                Adapty.delegate = relay
                try await Adapty.activate(with: AdaptyConfiguration.builder(withAPIKey: adaptyKey).build())
                do {
                    try await AdaptyUI.activate()
                    AdaptyUI.setCustomElementsResolver(FlowCustomElements.resolver)
                    flowsReady = true
                } catch {
                    log.error("AdaptyUI did not activate, flows off: \(String(describing: error), privacy: .public)")
                }
                if let fallback = Bundle.main.url(forResource: "adapty_fallback", withExtension: "json") {
                    try? await Adapty.setFallback(fileURL: fallback)
                }
                mode = .adapty
                Task { [weak self] in
                    if let profile = try? await Adapty.getProfile() { self?.apply(profile) }
                }
            } catch {
                log.error("Adapty did not activate, using StoreKit only: \(String(describing: error), privacy: .public)")
                mode = .local
            }
        } else {
            mode = .local
        }
        await refreshEntitlements()
    }

    // MARK: Flow Builder

    /// A fresh Flow Builder configuration for the placement, or nil when the local paywall should show
    /// (no key, AdaptyUI off, no network and no fallback, or a placement without a flow view).
    func flowConfiguration(for placement: Placement) async -> AdaptyUI.FlowConfiguration? {
        await start()
        guard mode == .adapty, flowsReady else { return nil }
        do {
            let flow = try await Adapty.getFlow(placementId: placement.rawValue, loadTimeout: 5)
            guard flow.hasViewConfiguration else { return nil }
            return try await AdaptyUI.getFlowConfiguration(forFlow: flow, preferredLocales: Locale.preferredLanguages)
        } catch {
            log.error("Flow for \(placement.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Called by `PaywallPresenter` when a purchase inside a flow finishes (also on cancel and pending).
    func handleFlowPurchase(_ result: AdaptyPurchaseResult) {
        if let profile = result.profile { apply(profile) }
        Task { await refreshEntitlements() }
    }

    func handleFlowRestore(_ profile: AdaptyProfile) {
        apply(profile)
        Task { await refreshEntitlements() }
    }

    // MARK: Paywall

    /// Loads plans for a placement: Adapty first, then StoreKit, then (debug only) a labelled preview.
    func loadPaywall(_ placement: Placement) async {
        await start()
        paywallState = .loading

        if mode == .adapty, let adaptyPlans = await loadAdaptyPlans(placement), !adaptyPlans.isEmpty {
            show(adaptyPlans)
            return
        }

        do {
            // StoreKit can answer empty for a few seconds after a fresh install or boot, so ask again.
            var products = try await Product.products(for: ProductID.all)
            for delay in [0.5, 1.0, 2.0] where products.isEmpty {
                try await Task.sleep(for: .seconds(delay))
                products = try await Product.products(for: ProductID.all)
            }
            if !products.isEmpty {
                storeProducts = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                show(await makePlans(products, origin: .storeKit))
                return
            }
        } catch {
            log.error("StoreKit products failed: \(String(describing: error), privacy: .public)")
        }

        #if DEBUG
        // No store in this run (for example launched by scripts/run.sh, not Xcode): show the
        // prices from Products.storekit so the screen can be designed. Buying stays off.
        let preview = StoreKitFilePreview.plans()
        if !preview.isEmpty {
            show(preview)
            return
        }
        #endif

        plans = []
        paywallState = .failed("Plans didn’t load. Check your connection and try again.")
    }

    private func loadAdaptyPlans(_ placement: Placement) async -> [StorePlan]? {
        do {
            let flow = try await Adapty.getFlow(placementId: placement.rawValue, loadTimeout: 5)
            let products = try await Adapty.getPaywallProducts(flow: flow)
            adaptyProducts = Dictionary(products.map { ($0.vendorProductId, $0) }, uniquingKeysWith: { first, _ in first })
            return await makePlans(products.map(\.skProduct), origin: .adapty)
        } catch {
            log.error("Adapty placement \(placement.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private func makePlans(_ products: [Product], origin: StorePlan.Origin) async -> [StorePlan] {
        var result: [StorePlan] = []
        for product in products where product.subscription != nil {
            result.append(await StorePlan(product: product, origin: origin))
        }
        return result
    }

    private func show(_ newPlans: [StorePlan]) {
        plans = newPlans.arrangedForPaywall()
        paywallState = .ready
    }

    // MARK: Purchase

    func purchase(_ plan: StorePlan) async -> PurchaseOutcome {
        guard !isPurchasing else { return .cancelled }
        isPurchasing = true
        defer { isPurchasing = false }

        switch plan.origin {
        case .adapty:
            guard let product = adaptyProducts[plan.id] else { return .failed(Self.unavailable) }
            return await purchaseWithAdapty(product)
        case .storeKit:
            guard let product = storeProducts[plan.id] else { return .failed(Self.unavailable) }
            return await purchaseWithStoreKit(product)
        case .preview:
            return .failed("This is a preview. Run the app from Xcode to buy with the StoreKit test file.")
        }
    }

    private func purchaseWithAdapty(_ product: AdaptyPaywallProduct) async -> PurchaseOutcome {
        do {
            switch try await Adapty.makePurchase(product: product) {
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            case let .success(profile, _):
                apply(profile)
                await refreshEntitlements()
                return .purchased
            }
        } catch {
            log.error("Adapty purchase failed: \(String(describing: error), privacy: .public)")
            return .failed(Self.notCharged)
        }
    }

    private func purchaseWithStoreKit(_ product: Product) async -> PurchaseOutcome {
        do {
            switch try await product.purchase() {
            case let .success(.verified(transaction)):
                await transaction.finish()
                await refreshEntitlements()
                return .purchased
            case .success(.unverified):
                return .failed("The App Store couldn’t verify this purchase. You haven’t been charged.")
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed(Self.notCharged)
            }
        } catch {
            log.error("StoreKit purchase failed: \(String(describing: error), privacy: .public)")
            return .failed(Self.notCharged)
        }
    }

    // MARK: Restore

    func restore() async -> RestoreOutcome {
        await start()
        do {
            if mode == .adapty {
                apply(try await Adapty.restorePurchases())
            } else {
                try await AppStore.sync()
            }
        } catch {
            log.error("Restore failed: \(String(describing: error), privacy: .public)")
            return .failed("Restore didn’t finish. Check your connection and try again.")
        }
        await refreshEntitlements()
        return isPro ? .restored : .nothingToRestore
    }

    // MARK: Entitlements

    /// Re-reads current StoreKit entitlements. Call after a purchase or when the app becomes active.
    func refreshEntitlements() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            guard case let .verified(transaction) = result, transaction.revocationDate == nil else { continue }
            if transaction.productType == .autoRenewable || transaction.productType == .nonConsumable {
                active = true
            }
        }
        storeKitHasPro = active
        updatePro()
    }

    private func listenForTransactions() {
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case let .verified(transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
    }

    private func apply(_ profile: AdaptyProfile) {
        adaptyHasPro = profile.accessLevels[AccessLevel.pro]?.isActive ?? false
        updatePro()
    }

    private func updatePro() {
        let newValue = adaptyHasPro || storeKitHasPro
        if isPro != newValue { isPro = newValue }
    }

    private static let unavailable = "This plan isn’t available right now. Try again in a moment."
    private static let notCharged = "The purchase didn’t go through. You haven’t been charged."
}

/// Passes Adapty profile updates to the service. Adapty calls it on the main queue.
private nonisolated final class AdaptyProfileRelay: AdaptyDelegate {
    private let onProfile: @Sendable (AdaptyProfile) -> Void

    init(onProfile: @escaping @Sendable (AdaptyProfile) -> Void) {
        self.onProfile = onProfile
    }

    func didLoadLatestProfile(_ profile: AdaptyProfile) {
        onProfile(profile)
    }
}

private nonisolated let log = Logger(subsystem: "dev.magictrickcam.app", category: "purchases")
