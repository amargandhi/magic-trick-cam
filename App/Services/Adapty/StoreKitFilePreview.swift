//  StoreKitFilePreview.swift
//  Debug only. Reads the plans in the bundled Products.storekit so the paywall can be designed and
//  screenshotted when the app is launched without StoreKit testing (for example by scripts/run.sh).
//  These plans are labelled as a preview and cannot be bought.

#if DEBUG
import Foundation

nonisolated enum StoreKitFilePreview {
    static func plans(bundle: Bundle = .main) -> [StorePlan] {
        guard let url = bundle.url(forResource: "Products", withExtension: "storekit"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data)
        else { return [] }

        let locale = Locale(identifier: file.settings?.locale ?? "en_GB")
        let currency = Decimal.FormatStyle.Currency(code: locale.currency?.identifier ?? "GBP", locale: locale)

        return file.subscriptionGroups.flatMap(\.subscriptions).compactMap { item -> StorePlan? in
            guard let amount = Decimal(string: item.displayPrice, locale: Locale(identifier: "en_US_POSIX")),
                  let period = Period(iso: item.recurringSubscriptionPeriod)
            else { return nil }
            let trial = item.introductoryOffer.flatMap { offer in
                offer.paymentMode == "free" ? Period(iso: offer.subscriptionPeriod)?.days : nil
            }
            return StorePlan(
                id: item.productID,
                name: period.planName ?? item.referenceName,
                price: amount.formatted(currency),
                period: period.noun,
                equivalent: period.months >= 2 ? "\((amount / Decimal(period.months)).formatted(currency)) per month" : nil,
                badge: nil,
                trialDays: trial,
                origin: .preview,
                amount: amount,
                months: period.months
            )
        }
    }

    private struct File: Decodable {
        struct Settings: Decodable {
            let locale: String?
            enum CodingKeys: String, CodingKey { case locale = "_locale" }
        }
        struct Group: Decodable { let subscriptions: [Subscription] }
        struct Subscription: Decodable {
            let productID: String
            let referenceName: String
            let displayPrice: String
            let recurringSubscriptionPeriod: String
            let introductoryOffer: Offer?
        }
        struct Offer: Decodable {
            let paymentMode: String
            let subscriptionPeriod: String
        }
        let settings: Settings?
        let subscriptionGroups: [Group]
    }

    /// An ISO 8601 period such as P1W, P1M, P1Y.
    private struct Period {
        let value: Int
        let unit: Character

        init?(iso: String) {
            guard iso.hasPrefix("P"), let unit = iso.last, let value = Int(iso.dropFirst().dropLast()) else { return nil }
            self.value = value
            self.unit = unit
        }

        var days: Int {
            switch unit {
            case "W": value * 7
            case "M": value * 30
            case "Y": value * 365
            default: value
            }
        }

        var months: Int {
            switch unit {
            case "Y": value * 12
            case "M": value
            default: 0
            }
        }

        var noun: String {
            let single = switch unit {
            case "D": "day"
            case "W": "week"
            case "M": "month"
            default: "year"
            }
            return value == 1 ? single : "\(value) \(single)s"
        }

        var planName: String? {
            switch (unit, value) {
            case ("Y", 1): "Annual"
            case ("M", 1): "Monthly"
            case ("M", 3): "Quarterly"
            case ("W", 1): "Weekly"
            default: nil
            }
        }
    }
}
#endif
