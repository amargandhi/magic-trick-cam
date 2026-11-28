//  StageModels.swift
//  The contract between the three parts of the app:
//    - the AR stage (draws items in the room)        implements `StageRendering`
//    - the setup and perform screens (edit the cues)  read and write `StageStore`
//    - the Watch link (wrist gestures)                calls `StageStore.handle(_:)`
//  Change this file only by agreement: every part compiles against it.

import Foundation
import Observation

// MARK: What can be placed

/// Everything in the tray. Objects sit on a surface; backgrounds fill the whole frame behind the performer,
/// like the virtual background in a video call (the cases keep the name "backdrop" in code).
nonisolated enum ItemKind: String, Codable, Sendable, CaseIterable, Identifiable {
    // Objects, in tray order. Six are 3D models bundled as USDZ (see `modelFile`); the rest are built in code.
    case rocket, topHat, rabbit, starWand, playingCard, crystalBall, giftBox, balloon, tadaSign
    // Accessories are worn by the performer: nothing to place, they find the person and stay on them.
    case hatOnHead
    case curtain, starfield, spotlight, studio

    var id: String { rawValue }

    var isBackdrop: Bool {
        switch self {
        case .curtain, .starfield, .spotlight, .studio: true
        default: false
        }
    }

    var title: String {
        switch self {
        case .rocket: "Retro rocket"
        case .topHat: "Top hat"
        case .hatOnHead: "Hat on my head"
        case .rabbit: "Rabbit"
        case .starWand: "Star wand"
        case .crystalBall: "Fortune crystal"
        case .playingCard: "Ace fan"
        case .giftBox: "Gift box"
        case .balloon: "Balloon"
        case .tadaSign: "Ta-da sign"
        case .curtain: "Stage curtain"
        case .starfield: "Night sky"
        case .spotlight: "Spotlight"
        case .studio: "Studio wall"
        }
    }

    /// SF Symbol for the tray and lists.
    var symbol: String {
        switch self {
        case .rocket: "paperplane"
        case .topHat: "hat.widebrim"
        case .hatOnHead: "hat.widebrim.fill"
        case .rabbit: "hare"
        case .starWand: "wand.and.stars"
        case .crystalBall: "diamond"
        case .playingCard: "suit.spade"
        case .giftBox: "gift"
        case .balloon: "balloon"
        case .tadaSign: "textformat"
        case .curtain: "theatermasks"
        case .starfield: "sparkles"
        case .spotlight: "light.cylindrical.ceiling"
        case .studio: "rectangle.portrait"
        }
    }

    /// The bundled USDZ model for this object (file name without the extension), or nil when it is built in code.
    var modelFile: String? {
        switch self {
        case .rocket: "RetroRocket"
        case .topHat: "MagiciansHat"
        case .hatOnHead: "MagiciansHat"
        case .rabbit: "MagicRabbit"
        case .starWand: "StarWand"
        case .playingCard: "AceFan"
        case .crystalBall: "FortuneCrystal"
        default: nil
        }
    }

    /// The effect a new item of this kind starts with.
    var defaultEffect: Effect {
        switch self {
        case .rocket: .flyIn
        case .balloon: .float
        case .hatOnHead: .followMe
        default: .appear
        }
    }

    /// Worn by the performer. Needs no surface and no placing: it is added like a background, and when
    /// switched on it finds the performer and stays on them.
    var isAccessory: Bool { self == .hatOnHead }

    /// True for the kinds that are aimed at a surface and placed there.
    var needsPlacing: Bool { !isBackdrop && !isAccessory }

    static var objects: [ItemKind] { allCases.filter { !$0.isBackdrop && !$0.isAccessory } }
    static var accessories: [ItemKind] { allCases.filter(\.isAccessory) }
    static var backdrops: [ItemKind] { allCases.filter(\.isBackdrop) }
}

/// How an object arrives and leaves. A trigger still just switches the item on and off: the effect decides
/// what "on" and "off" look like. Backgrounds always fade, whatever their effect.
nonisolated enum Effect: String, Codable, Sendable, CaseIterable, Identifiable {
    case appear, flyIn, float, followMe

    var id: String { rawValue }
    var isAvailable: Bool { true }

    var title: String {
        switch self {
        case .appear: "Appear"
        case .flyIn: "Fly in"
        case .float: "Float"
        case .followMe: "Follow me"
        }
    }

    /// One line for the editor: what switching on and off looks like.
    var detail: String {
        switch self {
        case .appear: "Pops in on its spot, and pops out."
        case .flyIn: "Swoops in from out of frame and lands on its spot. Takes off when switched off."
        case .float: "Pops in, rises and hovers above its spot."
        case .followMe: "Pops in, rises and hangs above your head as you move. Returns to its spot when you leave the frame."
        }
    }
}

/// What turns an item on and off.
nonisolated enum Start: Codable, Sendable, Hashable {
    /// A wrist gesture from the Watch. Each time it happens the item switches: hidden to shown, shown to hidden.
    case gesture(WristGesture)
    /// Linked to another item: it does whatever that item does, `delay` seconds later.
    case follows(UUID, delay: Double)
}

nonisolated struct StageItem: Identifiable, Codable, Sendable, Equatable {
    let id: UUID
    var kind: ItemKind
    var name: String
    var start: Start
    var effect: Effect = .appear
    /// Shown from the first frame of a performance (so the first gesture makes it vanish).
    var startsVisible = false
}

// MARK: Cue engine

nonisolated struct CueChange: Equatable, Sendable {
    var itemID: UUID
    var visible: Bool
    /// Seconds after the gesture.
    var delay: Double
}

/// Pure rules, no state: given a gesture, which items change, to what, and when.
nonisolated enum CueEngine {
    /// Every item started by `gesture` switches state, and each linked item copies its leader after its delay.
    /// Links may chain (A leads B leads C); a loop is followed once and then stops.
    static func changes(for gesture: WristGesture, items: [StageItem], visible: Set<UUID>) -> [CueChange] {
        var out: [CueChange] = []
        var seen: Set<UUID> = []
        for leader in items where leader.start == .gesture(gesture) {
            collect(leader.id, !visible.contains(leader.id), 0, items, &seen, &out)
        }
        return out
    }

    /// Switching one item directly (the editor's "Try it"): the item and everything linked to it.
    static func changes(toggling id: UUID, items: [StageItem], visible: Set<UUID>) -> [CueChange] {
        var out: [CueChange] = []
        var seen: Set<UUID> = []
        collect(id, !visible.contains(id), 0, items, &seen, &out)
        return out
    }

    /// True when `id` follows `leader`, directly or through a chain of links.
    static func follows(_ id: UUID, _ leader: UUID, in items: [StageItem]) -> Bool {
        var current = id
        var steps = 0
        while steps <= items.count {
            guard let item = items.first(where: { $0.id == current }),
                  case let .follows(next, _) = item.start else { return false }
            if next == leader { return true }
            current = next
            steps += 1
        }
        return false
    }

    private static func collect(
        _ id: UUID, _ target: Bool, _ delay: Double,
        _ items: [StageItem], _ seen: inout Set<UUID>, _ out: inout [CueChange]
    ) {
        guard seen.insert(id).inserted else { return }
        out.append(CueChange(itemID: id, visible: target, delay: delay))
        for follower in items {
            if case let .follows(leaderID, extra) = follower.start, leaderID == id {
                collect(follower.id, target, delay + max(0, extra), items, &seen, &out)
            }
        }
    }
}

// MARK: Store

nonisolated enum StageCamera: String, Sendable, Codable {
    case back, front
}

nonisolated enum CameraSwitchError: Error, Equatable {
    case unsupported, notTracking, timedOut, stageLost

    var message: String {
        switch self {
        case .unsupported: "This iPhone cannot track the room with the front camera."
        case .notTracking: "The camera is still finding its place. Keep the phone still and try again."
        case .timedOut: "The camera could not find its place. Keep the phone still and try again."
        case .stageLost: "The room was lost while switching cameras. Place your items again."
        }
    }
}

/// How well the phone knows the room, for the "make your scene" step before anything is placed.
nonisolated enum StageScan: Sendable, Equatable {
    /// The camera has only just started, or tracking is not steady yet.
    case starting
    /// Tracking works, but the phone has seen too little of the room: keep moving it around.
    case moreNeeded
    /// The area in view is mapped well enough to place things.
    case ready
}

nonisolated enum StageMode: Sendable, Equatable {
    /// Placing and editing: hidden items show as ghosts so you can see where they are.
    case setup
    /// Recording: only shown items are drawn, and nothing else is on screen.
    case perform
}

/// The AR stage. One instance lives for the whole app run, under both the setup and the perform screens,
/// because closing the AR session loses every placed item.
protocol StageRendering: AnyObject {
    var supportsFrontCamera: Bool { get }
    var backgroundsWorkOnFrontCamera: Bool { get }
    func switchCamera(to camera: StageCamera) async throws

    /// Put an object where the reticle is (false when the reticle is not on a surface). A background needs
    /// no surface and always succeeds.
    func place(_ item: StageItem) -> Bool
    func remove(_ id: UUID)
    /// Show or hide with the item's effect. `animated: false` is used when a performance resets.
    func setVisible(_ visible: Bool, for item: StageItem, animated: Bool)
    func setMode(_ mode: StageMode)
    /// Highlight the selected item (nil clears it).
    func setSelection(_ id: UUID?)
}

nonisolated struct GestureStamp: Equatable, Sendable {
    var gesture: WristGesture
    var date: Date
}

@Observable
final class StageStore {
    private(set) var camera: StageCamera = .back
    private(set) var isSwitchingCamera = false
    var supportsFrontCamera: Bool { renderer?.supportsFrontCamera ?? false }
    var backgroundsWorkOnFrontCamera: Bool { renderer?.backgroundsWorkOnFrontCamera ?? false }

    private(set) var items: [StageItem] = []
    private(set) var visible: Set<UUID> = []
    private(set) var mode: StageMode = .setup
    /// Keeps gestures from revealing the trick before the countdown ends.
    private(set) var cuesArmed = true
    /// The last gesture handled, for the "it worked" readout in setup.
    private(set) var lastGesture: GestureStamp?
    /// The renderer sets this: true while the reticle rests on a surface.
    var canPlace = false
    /// The renderer sets this about twice a second on the back camera.
    var scan: StageScan = .starting
    /// The screens set this to true while the person is making their scene and false once they finish.
    var showsRoomMesh = true
    /// The renderer sets this about twice a second on the back camera: true when the placed objects are on
    /// the screen side of the phone, which is where the front camera will see them. A person who switches to
    /// the front camera while still pointing the back camera at their objects sees none of them, so the
    /// front-camera step waits for this (turn the phone round first, then switch). True with no objects.
    var itemsOnScreenSide = true
    /// The item being edited. The renderer sets it when the person taps an item in the room.
    var selection: UUID? {
        didSet { if selection != oldValue { renderer?.setSelection(selection) } }
    }

    // Held strongly on purpose: the stage must outlive every screen change, or the placed items are lost.
    @ObservationIgnored private var renderer: (any StageRendering)?
    @ObservationIgnored private var generation = 0
    /// The triggers to offer a new item first, best first. The app sets this from which remotes are connected,
    /// so with AirPods in and no Watch a new item starts on Nod head, not on a wrist gesture that cannot arrive.
    @ObservationIgnored var triggerPreference: (() -> [WristGesture])?

    func attach(_ renderer: any StageRendering) {
        self.renderer = renderer
        renderer.setMode(mode)
    }

    /// Switches the performing camera and returns a reason the person can act on if it fails.
    @discardableResult
    func switchCamera(to newCamera: StageCamera) async -> CameraSwitchError? {
        guard newCamera != camera else { return nil }
        guard !isSwitchingCamera else { return .notTracking }
        guard let renderer else { return .unsupported }

        isSwitchingCamera = true
        defer { isSwitchingCamera = false }
        do {
            try await renderer.switchCamera(to: newCamera)
            camera = newCamera
            if newCamera == .front { canPlace = false }
            return nil
        } catch let error as CameraSwitchError {
            return error
        } catch {
            return .stageLost
        }
    }

    func item(_ id: UUID?) -> StageItem? {
        guard let id else { return nil }
        return items.first { $0.id == id }
    }

    func isVisible(_ id: UUID) -> Bool { visible.contains(id) }

    // MARK: Editing

    /// Places a new item at the reticle. Returns nil when there is no surface under it.
    @discardableResult
    func add(_ kind: ItemKind) -> StageItem? {
        let count = items.filter { $0.kind == kind }.count
        let item = StageItem(
            id: UUID(),
            kind: kind,
            name: count == 0 ? kind.title : "\(kind.title) \(count + 1)",
            start: .gesture(nextFreeGesture()),
            effect: kind.defaultEffect
        )
        guard let renderer, renderer.place(item) else { return nil }
        items.append(item)
        renderer.setVisible(false, for: item, animated: false)
        // A background has no ghost, so show it straight away: otherwise adding one would change nothing on screen.
        if kind.isBackdrop { run([CueChange(itemID: item.id, visible: true, delay: 0)]) }
        selection = item.id
        return item
    }

    func update(_ item: StageItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var item = item
        // An item cannot follow itself, or anything that already follows it (that loop would have no trigger).
        if case let .follows(leader, _) = item.start,
           leader == item.id || CueEngine.follows(leader, item.id, in: items) {
            item.start = items[index].start
        }
        if item.start != items[index].start { generation += 1 }   // drop delayed changes from the old rule
        let effectChanged = item.effect != items[index].effect
        items[index] = item
        // The renderer keeps its own copy of the effect: hand it the edited item, without animating.
        if effectChanged { renderer?.setVisible(visible.contains(item.id), for: item, animated: false) }
        if item.kind.isBackdrop, item.startsVisible {
            for other in items.indices where other != index && items[other].kind.isBackdrop {
                items[other].startsVisible = false
            }
        }
    }

    func remove(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        generation += 1
        items.remove(at: index)
        visible.remove(id)
        // Anything that followed it goes back to its own trigger.
        for i in items.indices {
            if case let .follows(leader, _) = items[i].start, leader == id { items[i].start = .gesture(.tap) }
        }
        if selection == id { selection = nil }
        renderer?.remove(id)
    }

    /// Items that `id` could follow: everything except itself and anything that follows it, directly or in a chain.
    func possibleLeaders(for id: UUID) -> [StageItem] {
        items.filter { $0.id != id && !CueEngine.follows($0.id, id, in: items) }
    }

    private func nextFreeGesture() -> WristGesture {
        let used = Set(items.compactMap { item -> WristGesture? in
            if case let .gesture(gesture) = item.start { gesture } else { nil }
        })
        let order = triggerPreference?() ?? [.raise, .turn, .tap]
        return order.first { !used.contains($0) } ?? order.first ?? .raise
    }

    // MARK: Running

    /// Record gestures during the countdown too, so the readout still shows they arrived.
    func handle(_ gesture: WristGesture) {
        lastGesture = GestureStamp(gesture: gesture, date: .now)
        guard cuesArmed else { return }
        run(CueEngine.changes(for: gesture, items: items, visible: visible))
    }

    /// Switch one item directly (the editor's "Try it"). Linked items follow, exactly as in a performance.
    func toggle(_ id: UUID) {
        run(CueEngine.changes(toggling: id, items: items, visible: visible))
    }

    private func run(_ changes: [CueChange]) {
        let run = generation
        for change in changes {
            if change.delay <= 0 {
                apply(change)
            } else {
                Task { [weak self] in
                    guard (try? await Task.sleep(for: .seconds(change.delay))) != nil,
                          let self, self.generation == run else { return }
                    self.apply(change)
                }
            }
        }
    }

    func setMode(_ newMode: StageMode) {
        mode = newMode
        cuesArmed = newMode == .setup
        generation += 1
        if newMode == .perform { selection = nil }
        renderer?.setMode(newMode)
        resetVisibility()
    }

    /// Restore the opening state before accepting gestures for the take.
    func beginPerformance() {
        resetVisibility()
        cuesArmed = true
    }

    /// Back to the opening state: only the items marked "starts visible" are shown.
    func resetVisibility() {
        generation += 1
        let openingItems = items.filter(\.startsVisible)
        let firstBackdrop = openingItems.first { $0.kind.isBackdrop }?.id
        visible = Set(openingItems.filter { !$0.kind.isBackdrop || $0.id == firstBackdrop }.map(\.id))
        for item in items {
            renderer?.setVisible(visible.contains(item.id), for: item, animated: false)
        }
    }

    private func apply(_ change: CueChange) {
        guard let item = item(change.itemID) else { return }
        if change.visible { visible.insert(item.id) } else { visible.remove(item.id) }
        renderer?.setVisible(change.visible, for: item, animated: true)
        // Only one virtual background at a time: showing one hides whichever was showing.
        if change.visible, item.kind.isBackdrop {
            for other in items where other.kind.isBackdrop && other.id != item.id && visible.contains(other.id) {
                visible.remove(other.id)
                renderer?.setVisible(false, for: other, animated: true)
            }
        }
    }
}
