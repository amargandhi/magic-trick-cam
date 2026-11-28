//  CuesSheet.swift
//  Rules in plain words, for the scene's item list.

import SwiftUI

/// Rules in plain words: "On Raise wrist", "0.5 s after Top hat".
enum CueWords {
    static func rule(for item: StageItem, in store: StageStore) -> String {
        let trigger: String
        switch item.start {
        case .gesture(let gesture):
            trigger = "On \(gesture.title)"
        case .follows(let leader, let delay):
            let name = store.item(leader)?.name ?? "another item"
            trigger = delay > 0 ? "\(seconds(delay)) after \(name)" : "With \(name)"
        }
        // Backgrounds always fade, so their effect is never named.
        guard !item.kind.isBackdrop, item.effect != .appear else { return trigger }
        return "\(trigger) · \(item.effect.title)"
    }

    static func seconds(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1))) + " s"
    }
}
