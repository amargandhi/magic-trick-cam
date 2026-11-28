//  SensorFrame.swift
//  Shared by the iPhone app and the Watch app (the Shared folder belongs to both targets).
//  The Watch sends one frame about five times a second over WatchConnectivity.

import Foundation

/// One reading from the Watch.
nonisolated struct SensorFrame: Codable, Sendable, Equatable {
    var date: Date
    /// Beats per minute; nil until the Watch has its first reading (usually 5–10 s after Start).
    var heartRate: Double?
    /// How much the wrist is moving: user acceleration in g, smoothed. About 0 at rest, 0.3+ when waving.
    var intensity: Double
    /// Wrist attitude in radians.
    var pitch: Double
    var roll: Double
    /// Set on the one frame in which a gesture happened.
    var gesture: WristGesture?
}

nonisolated enum WristGesture: String, Codable, Sendable, CaseIterable, Identifiable {
    /// The hand goes from below the elbow to above it.
    case raise
    /// The forearm rolls about a quarter turn (palm down to palm sideways, or back).
    case turn
    /// The button on the Watch screen, or the double-tap hand gesture.
    case tap
    /// A nod of the head, read from AirPods on the iPhone (no Watch needed).
    case nod
    /// A shake of the head, read from AirPods on the iPhone (no Watch needed).
    case shake
    /// A sharp twist of the wrist (the original starter gesture; not offered as a trigger).
    case flick

    var id: String { rawValue }

    /// The gestures a person can pick as a trigger.
    static var triggers: [WristGesture] { [.raise, .turn, .tap, .nod, .shake] }

    /// Where the gesture comes from, for grouping in the editor and for status.
    var needsAirPods: Bool { self == .nod || self == .shake }

    var title: String {
        switch self {
        case .raise: "Raise wrist"
        case .turn: "Turn wrist"
        case .tap: "Tap Watch"
        case .nod: "Nod head"
        case .shake: "Shake head"
        case .flick: "Flick"
        }
    }

    var symbol: String {
        switch self {
        case .raise: "hand.raised"
        case .turn: "arrow.triangle.2.circlepath"
        case .tap: "hand.tap"
        case .nod: "arrow.up.and.down"
        case .shake: "arrow.left.and.right"
        case .flick: "bolt"
        }
    }
}

/// The WatchConnectivity message format. Messages must be property-list types, so the frame travels as JSON data.
nonisolated enum WatchMessage {
    static let frameKey = "frame"
    static let runningKey = "running"

    static func encode(_ frame: SensorFrame, running: Bool = true) -> [String: Any] {
        var message: [String: Any] = [runningKey: running]
        if let data = try? JSONEncoder().encode(frame) { message[frameKey] = data }
        return message
    }

    static func decodeFrame(_ message: [String: Any]) -> SensorFrame? {
        guard let data = message[frameKey] as? Data else { return nil }
        return try? JSONDecoder().decode(SensorFrame.self, from: data)
    }

    static func isRunning(_ message: [String: Any]) -> Bool {
        message[runningKey] as? Bool ?? false
    }
}
