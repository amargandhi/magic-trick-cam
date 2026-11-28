//  StorePlan.swift
//  One plan on the paywall, ready to show. Built from an Adapty or StoreKit product, never typed in.
//  Field names match the kit's `Plan`, so mapping to it is one line.

import Foundation
import StoreKit

nonisolated struct StorePlan: Identifiable, Hashable, Sendable {
    /// Where the plan came from. Shown in debug builds so nobody mistakes a preview for the real store.
    enum Origin: String, Hashable, Sendable {
        case adapty = "Adapty"
        case storeKit = "StoreKit"
        case preview = "Preview from Products.storekit"
    }

    /// Product id.
    let id: String
    /// "Annual", "Monthly".
    let name: String
    /// The amount billed each period, localised by the store: "£29.99".
    let price: String
    /// The billing period as a noun: "year", "month", "3 months".
    let period: String
    /// Smaller per-month breakdown for plans longer than a month: "£2.50 per month".
    let equivalent: String?
    /// Savings against the monthly plan, set by `PurchaseService`: "Save 49%".
    var badge: String?
    /// Free trial length in days, only when this person is eligible.
    let trialDays: Int?
    let origin: Origin
    /// Raw price and period, for working out savings.
    let amount: Decimal
    let months: Int

    /// "a month", "every 3 months".
    var perPeriod: String {
        period.first?.isNumber == true ? "every \(period)" : "a \(period)"
    }

    /// "£4.99 a month", "£12.99 every 3 months".
    var billedAmount: String {
        "\(price) \(perPeriod)"
    }

    /// "Start 7-day free trial" or "Subscribe for £4.99 a month".
    var callToAction: String {
        if let trialDays { return "Start \(trialDays)-day free trial" }
        return "Subscribe for \(billedAmount)"
    }

    /// The renewal terms in one plain sentence, for the text above the purchase button.
    var terms: String {
        let renewal = "Renews automatically until you cancel. Cancel any time in Settings at least 24 hours before renewal."
        if let trialDays {
            return "Free for \(trialDays) days, then \(billedAmount). \(renewal)"
        }
        return "\(billedAmount). \(renewal)"
    }
}

// MARK: - From StoreKit

extension StorePlan {
    init(product: Product, origin: Origin) async {
        let period = product.subscription?.subscriptionPeriod
        var trialDays: Int?
        if let offer = product.subscription?.introductoryOffer,
           offer.paymentMode == .freeTrial,
           await product.subscription?.isEligibleForIntroOffer == true {
            trialDays = offer.period.days * offer.periodCount
        }
        let months = period?.months ?? 0
        self.init(
            id: product.id,
            name: period?.planName ?? product.displayName,
            price: product.displayPrice,
            period: period?.noun ?? product.displayName,
            equivalent: months >= 2 ? "\((product.price / Decimal(months)).formatted(product.priceFormatStyle)) per month" : nil,
            badge: nil,
            trialDays: trialDays,
            origin: origin,
            amount: product.price,
            months: months
        )
    }
}

extension [StorePlan] {
    /// Longest period first, with an honest savings badge on plans that beat the monthly price.
    nonisolated func arrangedForPaywall() -> [StorePlan] {
        let monthly = first { $0.months == 1 }
        return sorted { $0.months > $1.months }.map { plan in
            var plan = plan
            if let monthly, plan.months > 1, monthly.amount > 0 {
                let fullPrice = NSDecimalNumber(decimal: monthly.amount * Decimal(plan.months)).doubleValue
                let saving = 1 - NSDecimalNumber(decimal: plan.amount).doubleValue / fullPrice
                let percent = Int((saving * 100).rounded(.down))
                if percent >= 5 { plan.badge = "Save \(percent)%" }
            }
            return plan
        }
    }
}

nonisolated extension Product.SubscriptionPeriod {
    var days: Int {
        switch unit {
        case .day: value
        case .week: value * 7
        case .month: value * 30
        case .year: value * 365
        @unknown default: value
        }
    }

    var months: Int {
        switch unit {
        case .year: value * 12
        case .month: value
        default: 0
        }
    }

    var noun: String {
        let single: String
        switch unit {
        case .day: single = "day"
        case .week: single = "week"
        case .month: single = "month"
        case .year: single = "year"
        @unknown default: single = "period"
        }
        return value == 1 ? single : "\(value) \(single)s"
    }

    var planName: String? {
        switch (unit, value) {
        case (.year, 1): "Annual"
        case (.month, 1): "Monthly"
        case (.month, 3): "Quarterly"
        case (.week, 1): "Weekly"
        default: nil
        }
    }
}
