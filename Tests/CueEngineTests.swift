//  CueEngineTests.swift
//  The cue rules in CueEngine: gestures switch their items, links copy their leader after a delay.

import Foundation
import Testing
@testable import MagicTrickCam

struct CueEngineTests {
    private func item(_ start: Start, kind: ItemKind = .topHat) -> StageItem {
        StageItem(id: UUID(), kind: kind, name: kind.title, start: start)
    }

    @Test func gestureSwitchesItsItems() {
        let hidden = item(.gesture(.raise))
        let shown = item(.gesture(.raise))
        let changes = CueEngine.changes(for: .raise, items: [hidden, shown], visible: [shown.id])
        #expect(changes.contains(CueChange(itemID: hidden.id, visible: true, delay: 0)))
        #expect(changes.contains(CueChange(itemID: shown.id, visible: false, delay: 0)))
        #expect(changes.count == 2)
    }

    @Test func itemsOnOtherGesturesDontChange() {
        let raise = item(.gesture(.raise))
        let turn = item(.gesture(.turn))
        let tap = item(.gesture(.tap))
        let changes = CueEngine.changes(for: .turn, items: [raise, turn, tap], visible: [])
        #expect(changes == [CueChange(itemID: turn.id, visible: true, delay: 0)])
    }

    @Test func linkedItemCopiesLeaderAfterDelay() {
        let leader = item(.gesture(.tap))
        let follower = item(.follows(leader.id, delay: 0.5))
        let changes = CueEngine.changes(for: .tap, items: [leader, follower], visible: [])
        #expect(changes.contains(CueChange(itemID: follower.id, visible: true, delay: 0.5)))
        // It copies the leader's new state, even if it was already shown.
        let again = CueEngine.changes(for: .tap, items: [leader, follower], visible: [leader.id, follower.id])
        #expect(again.contains(CueChange(itemID: follower.id, visible: false, delay: 0.5)))
    }

    @Test func chainsSumTheirDelays() {
        let a = item(.gesture(.raise))
        let b = item(.follows(a.id, delay: 0.5))
        let c = item(.follows(b.id, delay: 1.5))
        let changes = CueEngine.changes(for: .raise, items: [a, b, c], visible: [])
        #expect(changes.count == 3)
        #expect(changes.contains(CueChange(itemID: c.id, visible: true, delay: 2)))
    }

    @Test func loopTerminates() {
        let aID = UUID()
        let bID = UUID()
        let a = StageItem(id: aID, kind: .balloon, name: "A", start: .follows(bID, delay: 1))
        let b = StageItem(id: bID, kind: .giftBox, name: "B", start: .follows(aID, delay: 1))
        let trigger = item(.gesture(.tap))
        let a2 = StageItem(id: aID, kind: .balloon, name: "A", start: .follows(trigger.id, delay: 0))
        // A pure loop has no gesture leader, so nothing fires.
        #expect(CueEngine.changes(for: .tap, items: [a, b], visible: []).isEmpty)
        // A loop hanging off a gesture is followed once and stops.
        let changes = CueEngine.changes(for: .tap, items: [trigger, a2, b], visible: [])
        #expect(changes.count == 3)
        #expect(Set(changes.map(\.itemID)).count == 3)
    }

    @Test func negativeDelayCountsAsZero() {
        let leader = item(.gesture(.raise))
        let follower = item(.follows(leader.id, delay: -2))
        let changes = CueEngine.changes(for: .raise, items: [leader, follower], visible: [])
        #expect(changes.contains(CueChange(itemID: follower.id, visible: true, delay: 0)))
    }
}
