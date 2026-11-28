//  PhoneLink.swift
//  Sends to the iPhone. Gestures go at once as live messages, and only when the iPhone is reachable:
//  a gesture is never queued, because a late cue is worse than a missed one.
//  Frames (the status readout) go live too; when the iPhone isn't reachable the latest one waits as
//  application context, which the iPhone reads when it next opens.

import Foundation
import WatchConnectivity

nonisolated final class PhoneLink: NSObject, WCSessionDelegate, @unchecked Sendable {
    /// Called on the main actor whenever reachability may have changed.
    var onReachabilityChange: (@MainActor (Bool) -> Void)?
    var onCommand: (@MainActor (MoveCommand) -> Void)?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    var isReachable: Bool {
        WCSession.isSupported() && WCSession.default.activationState == .activated && WCSession.default.isReachable
    }

    /// Sends one gesture now. Returns false (and drops it) when the iPhone isn't reachable.
    @discardableResult
    func send(_ event: GestureEvent) -> Bool {
        guard isReachable else { return false }
        WCSession.default.sendMessage(WatchMessage.encode(event), replyHandler: nil, errorHandler: nil)
        return true
    }

    func send(_ frame: SensorFrame, running: Bool) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        let message = WatchMessage.encode(frame, running: running)
        if session.isReachable {
            session.sendMessage(message, replyHandler: nil, errorHandler: nil)
        } else {
            try? session.updateApplicationContext(message)
        }
    }

    /// Asks the iPhone to start (true) or stop (false) recording a performance. Like a gesture, it goes now
    /// or not at all: returns false (and drops it) when the iPhone isn't reachable.
    @discardableResult
    func sendPerform(start: Bool) -> Bool {
        guard isReachable else { return false }
        let value = start ? WatchMessage.performStart : WatchMessage.performStop
        WCSession.default.sendMessage([WatchMessage.performKey: value], replyHandler: nil, errorHandler: nil)
        return true
    }

    func send(_ status: MoveStatus) {
        guard isReachable else { return }
        WCSession.default.sendMessage(MoveMessage.encode(status), replyHandler: nil, errorHandler: nil)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let command = MoveMessage.decodeCommand(message) else { return }
        let handler = onCommand
        Task { @MainActor in handler?(command) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        self.session(session, didReceiveMessage: message)
        replyHandler([:])
    }

    private func publishReachability(_ session: WCSession) {
        let reachable = session.activationState == .activated && session.isReachable
        let handler = onReachabilityChange
        Task { @MainActor in handler?(reachable) }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        publishReachability(session)
    }

    func sessionReachabilityDidChange(_ session: WCSession) { publishReachability(session) }
}
