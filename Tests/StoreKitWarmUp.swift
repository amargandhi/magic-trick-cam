//  StoreKitWarmUp.swift
//  Not a check. On the simulator, the first test process after the app is installed gets no products from
//  StoreKit testing; later processes do. scripts/test.sh runs this on its own first, then the real tests.

import Foundation
import StoreKit
import StoreKitTest
import Testing
@testable import MagicTrickCam

struct StoreKitWarmUp {
    @Test func primeStoreKitTesting() async throws {
        let url = try #require(Bundle.main.url(forResource: "Products", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true
        _ = try await Product.products(for: ProductID.all)
    }
}
