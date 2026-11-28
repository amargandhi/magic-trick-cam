//  Haptics.swift
//  Named feedback for changes to an Equatable SwiftUI trigger.

import SwiftUI

public enum Haptics {
    public static let select = Tokens.Haptic.select
    public static let confirm = Tokens.Haptic.press
    public static let success = Tokens.Haptic.success
    public static let warning = Tokens.Haptic.warning
    /// A ruler crossed a major mark: firmer than `select`.
    public static let majorTick: SensoryFeedback = .impact(weight: .medium)

    /// One tap of a rising series while something is held: `step` of `steps`, from soft to full.
    public nonisolated static func ramp(_ step: Int, of steps: Int) -> SensoryFeedback {
        let fraction = Double(min(max(step, 0), max(steps, 1))) / Double(max(steps, 1))
        return .impact(weight: .light, intensity: 0.4 + 0.6 * fraction)
    }
}

#Preview("Haptics") {
    @Previewable @State var confirmations = 0

    Button("Confirm") { confirmations += 1 }
        .buttonStyle(KitButtonStyle())
        .sensoryFeedback(Haptics.confirm, trigger: confirmations)
        .padding(Tokens.Space.md)
        .kitRoot()
}
