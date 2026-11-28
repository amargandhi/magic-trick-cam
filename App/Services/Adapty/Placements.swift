//  Placements.swift
//  Every Adapty id the app uses, in one file. Create the same ids in the Adapty dashboard.

import Foundation

/// Adapty placement ids, one per moment in the app.
nonisolated enum Placement: String, CaseIterable, Identifiable, Sendable {
    case onboardingFirstLaunch = "onboarding.first_launch"
    case paywallOnboardingEnd = "paywall.onboarding_end"
    case paywallFeatureGate = "paywall.feature_gate"
    case paywallSettings = "paywall.settings"

    var id: String { rawValue }
}

/// The Adapty access level that unlocks Pro. "premium" is the level every new Adapty app starts with.
nonisolated enum AccessLevel {
    static let pro = "premium"
}

/// Product ids. They match `App/Resources/Products.storekit`; use the same ids in App Store Connect and Adapty.
nonisolated enum ProductID {
    static let annual = "magictrickcam.pro.annual"
    static let monthly = "magictrickcam.pro.monthly"
    static let all = [annual, monthly]
}

/// The Adapty public SDK key, read from Info.plist (set it in `Config/Secrets.xcconfig`).
nonisolated enum AdaptyKey {
    /// The key in this build, or nil when it is missing or still the placeholder.
    static var fromBundle: String? {
        validated(Bundle.main.object(forInfoDictionaryKey: "AdaptyPublicKey") as? String)
    }

    /// Adapty asserts on a malformed key in debug builds, so only well-formed keys get through.
    static func validated(_ raw: String?) -> String? {
        guard let key = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              key.hasPrefix("public_live"),
              key.count >= 41,
              !key.contains("REPLACE")
        else { return nil }
        return key
    }
}
