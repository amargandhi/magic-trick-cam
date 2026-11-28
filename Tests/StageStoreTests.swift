//  StageStoreTests.swift
//  Cues wait for the take, and only one virtual background can show.

import Foundation
import Testing
@testable import MagicTrickCam

@MainActor
struct StageStoreTests {
    @Test func gesturesWaitForThePerformance() throws {
        let store = StageStore()
        let renderer = Renderer()
        store.attach(renderer)
        let item = try #require(store.add(.topHat))

        #expect(store.cuesArmed)
        store.setMode(.perform)
        #expect(!store.cuesArmed)
        let callCount = renderer.calls.count

        store.handle(.raise)
        #expect(store.lastGesture?.gesture == .raise)
        #expect(!store.isVisible(item.id))
        #expect(renderer.calls.count == callCount)

        store.toggle(item.id)
        #expect(store.isVisible(item.id))
        store.beginPerformance()
        #expect(store.cuesArmed)
        #expect(!store.isVisible(item.id))
        store.handle(.raise)
        #expect(store.isVisible(item.id))
        #expect(renderer.calls.last == .visibility(item.id, true, animated: true))

        store.setMode(.perform)
        #expect(!store.cuesArmed)
        store.setMode(.setup)
        #expect(store.cuesArmed)
    }

    @Test func showingTheSecondBackdropHidesTheFirst() throws {
        let store = StageStore()
        let renderer = Renderer()
        store.attach(renderer)
        let first = try #require(store.add(.curtain))
        #expect(store.visible == [first.id])

        let second = try #require(store.add(.starfield))
        #expect(store.visible == [second.id])
        #expect(renderer.calls.contains(.visibility(first.id, false, animated: true)))
    }

    @Test func onlyTheChosenBackdropStartsVisible() throws {
        let store = StageStore()
        let renderer = Renderer()
        store.attach(renderer)
        var first = try #require(store.add(.curtain))
        var second = try #require(store.add(.starfield))

        first.startsVisible = true
        store.update(first)
        store.resetVisibility()
        #expect(store.visible == [first.id])

        second.startsVisible = true
        store.update(second)
        #expect(store.item(first.id)?.startsVisible == false)
        #expect(store.item(second.id)?.startsVisible == true)
        store.resetVisibility()
        #expect(store.visible == [second.id])
        #expect(Array(renderer.calls.suffix(2)) == [
            .visibility(first.id, false, animated: false),
            .visibility(second.id, true, animated: false)
        ])
    }

    @Test func switchingToTheFrontCameraDisablesPlacement() async {
        let store = StageStore()
        store.attach(Renderer())
        store.canPlace = true

        let error = await store.switchCamera(to: .front)

        #expect(error == nil)
        #expect(store.camera == .front)
        #expect(!store.canPlace)
        #expect(!store.isSwitchingCamera)
    }

    @Test func aFailedCameraSwitchKeepsTheBackCamera() async {
        let store = StageStore()
        let renderer = Renderer()
        renderer.cameraSwitchError = .timedOut
        store.attach(renderer)

        let error = await store.switchCamera(to: .front)

        #expect(error == .timedOut)
        #expect(store.camera == .back)
        #expect(!store.isSwitchingCamera)
    }

    private final class Renderer: StageRendering {
        enum Call: Equatable {
            case place(UUID)
            case remove(UUID)
            case visibility(UUID, Bool, animated: Bool)
            case mode(StageMode)
            case selection(UUID?)
        }

        private(set) var calls: [Call] = []
        let supportsFrontCamera = true
        let backgroundsWorkOnFrontCamera = true
        var cameraSwitchError: CameraSwitchError?

        func switchCamera(to camera: StageCamera) async throws {
            if let cameraSwitchError { throw cameraSwitchError }
        }

        func place(_ item: StageItem) -> Bool {
            calls.append(.place(item.id))
            return true
        }

        func remove(_ id: UUID) { calls.append(.remove(id)) }
        func setMode(_ mode: StageMode) { calls.append(.mode(mode)) }
        func setSelection(_ id: UUID?) { calls.append(.selection(id)) }

        func setVisible(_ visible: Bool, for item: StageItem, animated: Bool) {
            calls.append(.visibility(item.id, visible, animated: animated))
        }
    }
}
