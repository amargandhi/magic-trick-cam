//  PhoneLink.swift
//  Sends frames to the iPhone. Live messages when the iPhone app is open; otherwise the latest frame
//  waits as application context, which the iPhone reads when it next opens.

import Foundation
import WatchConnectivity

nonisolated final class PhoneLink: NSObject, WCSessionDelegate, @unchecked Sendable {
    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    var isReachable: Bool {
        WCSession.isSupported() && WCSession.default.isReachable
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

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {}
}
