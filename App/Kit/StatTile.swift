//  StatTile.swift
//  One number with its label. Mono for the fact, eyebrow for the name,
//  and a trend that is a glyph plus a word, never colour alone.

import SwiftUI

public struct StatTile: View {
    public enum Trend: Sendable {
        case up(String), down(String), flat(String)

        var symbol: String {
            switch self {
            case .up: "arrow.up.right"
            case .down: "arrow.down.right"
            case .flat: "arrow.right"
            }
        }
        var text: String {
            switch self { case .up(let t), .down(let t), .flat(let t): t }
        }
        var spoken: String {
            switch self {
            case .up(let t): "up \(t)"
            case .down(let t): "down \(t)"
            case .flat(let t): "no change, \(t)"
            }
        }
        var color: Color {
            switch self {
            case .up: Tokens.Palette.positive
            case .down: Tokens.Palette.negative
            case .flat: Tokens.Palette.ink3
            }
        }
    }

    private let label: String
    private let value: String
    private let unit: String?
    private let trend: Trend?
    private let note: String?

    /// - Parameter note: an honest qualifier such as "Sample data" or "No outcome yet".
    public init(label: String, value: String, unit: String? = nil, trend: Trend? = nil, note: String? = nil) {
        self.label = label
        self.value = value
        self.unit = unit
        self.trend = trend
        self.note = note
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Text(label).kitEyebrow()
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xxs) {
                Text(value)
                    .font(Tokens.Typo.dataLarge)
                    .monospacedDigit()
                    .foregroundStyle(Tokens.Palette.ink)
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                if let unit {
                    Text(unit).font(Tokens.Typo.dataSmall).foregroundStyle(Tokens.Palette.ink3)
                }
            }
            if let trend {
                Label(trend.text, systemImage: trend.symbol)
                    .font(Tokens.Typo.dataSmall)
                    .foregroundStyle(trend.color)
            }
            if let note {
                Text(note).font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink3)
            }
        }
        .padding(Tokens.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitPanel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue([value + (unit.map { " \($0)" } ?? ""), trend?.spoken, note].compactMap { $0 }.joined(separator: ", "))
    }
}

#Preview("StatTile") {
    VStack(spacing: Tokens.Space.sm) {
        HStack(spacing: Tokens.Space.sm) {
            StatTile(label: "Streak", value: "12", unit: "days", trend: .up("3 this week"))
            StatTile(label: "Focus", value: "4.5", unit: "h", trend: .down("12%"))
        }
        StatTile(label: "Revenue", value: "—", note: "No outcome yet")
    }
    .padding(Tokens.Space.md)
    .frame(maxHeight: .infinity)
    .kitRoot()
}
