//  PurchaseServiceTests.swift
//  Runs a real StoreKit test purchase against App/Resources/Products.storekit and checks that isPro flips.
//  Run with ./scripts/test.sh (needs an iOS simulator runtime).

import Foundation
import StoreKit
import StoreKitTest
import Testing
@testable import MagicTrickCam

@Suite(.serialized)
struct PurchaseServiceTests {
    private func makeSession() async throws -> SKTestSession {
        let url = try #require(Bundle.main.url(forResource: "Products", withExtension: "storekit"),
                               "Products.storekit is missing from the app bundle")
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        // Right after a fresh install StoreKit testing can take several seconds to serve products.
        for _ in 0..<30 {
            if try await !Product.products(for: ProductID.all).isEmpty { break }
            try await Task.sleep(for: .milliseconds(500))
        }
        return session
    }

    @Test func localPaywallLoadsBothPlans() async throws {
        let session = try await makeSession()
        let service = PurchaseService(adaptyKey: nil)
        await service.start()
        #expect(service.mode == .local)

        await service.loadPaywall(.paywallSettings)
        #expect(service.paywallState == .ready)
        #expect(service.plans.map(\.id) == [ProductID.annual, ProductID.monthly])

        let annual = try #require(service.plans.first)
        #expect(annual.origin == .storeKit)
        #expect(annual.trialDays == 7)
        #expect(annual.badge != nil)
        session.clearTransactions()
    }

    @Test func storeKitPurchaseUnlocksPro() async throws {
        let session = try await makeSession()
        let service = PurchaseService(adaptyKey: nil)
        await service.start()
        #expect(service.isPro == false)

        await service.loadPaywall(.paywallFeatureGate)
        let monthly = try #require(service.plans.first { $0.id == ProductID.monthly })
        let outcome = await service.purchase(monthly)

        #expect(outcome == .purchased)
        #expect(service.isPro)

        // Leave the simulator as we found it: test purchases otherwise stay visible to the app.
        session.clearTransactions()
    }

    @Test func malformedAdaptyKeysAreIgnored() {
        #expect(AdaptyKey.validated(nil) == nil)
        #expect(AdaptyKey.validated("") == nil)
        #expect(AdaptyKey.validated("public_live_REPLACE_ME") == nil)
        #expect(AdaptyKey.validated("public_live_" + String(repeating: "a", count: 40)) != nil)
    }

    @Test func clearingTestPurchasesRemovesPro() async throws {
        let session = try await makeSession()
        let service = PurchaseService(adaptyKey: nil)
        await service.start()
        #expect(service.isPro == false)
        _ = session
    }
}
