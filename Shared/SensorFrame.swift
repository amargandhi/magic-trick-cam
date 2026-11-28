//  SensorFrame.swift
//  Shared by the iPhone app and the Watch app (the Shared folder belongs to both targets).
//  The Watch sends one frame about five times a second over WatchConnectivity.

import Foundation

/// One reading from the Watch, for the status readout. Gestures do not travel in frames: each one is sent
/// at once in its own message (see `WatchMessage.encode(_:)` for `GestureEvent`).
nonisolated struct SensorFrame: Codable, Sendable, Equatable {
    var date: Date
    /// How much the wrist is moving: user acceleration in g, smoothed. About 0 at rest, 0.3+ when waving.
    var intensity: Double
    /// Hand direction above level, in radians (positive is hand up).
    var elevation: Double
    /// Forearm roll, in radians (0 with the Watch face up).
    var roll: Double
    /// True while the Watch has Start on, so gestures are armed.
    var isArmed: Bool = true
    var wristMoveTakes: Int? = nil
}

/// One gesture, sent the moment it fires. The iPhone ignores a `sequence` it has already handled from the
/// same `source` (one Watch app run), so a gesture is delivered at most once.
nonisolated struct GestureEvent: Sendable, Equatable, Identifiable {
    var source: UUID
    var sequence: Int
    var gesture: WristGesture
    var date: Date

    var id: String { "\(source.uuidString)-\(sequence)" }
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
    case wristMove
    case headMove

    var id: String { rawValue }

    /// The gestures a person can pick as a trigger.
    static var triggers: [WristGesture] { [.raise, .turn, .tap, .nod, .shake, .wristMove, .headMove] }

    /// Where the gesture comes from, for grouping in the editor and for status.
    var needsAirPods: Bool { self == .nod || self == .shake || self == .headMove }

    var title: String {
        switch self {
        case .raise: "Raise wrist"
        case .turn: "Turn wrist"
        case .tap: "Tap Watch"
        case .nod: "Nod head"
        case .shake: "Shake head"
        case .flick: "Flick"
        case .wristMove: "My wrist move"
        case .headMove: "My head move"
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
        case .wristMove: "figure.wave"
        case .headMove: "person.wave.2"
        }
    }
}

/// The WatchConnectivity message format. Messages must be property-list types, so the frame travels as JSON data.
nonisolated enum WatchMessage {
    static let frameKey = "frame"
    static let runningKey = "running"
    static let gestureKey = "gesture"
    /// The Watch asks the iPhone to start or stop a performance: the value is `performStart` or `performStop`.
    static let performKey = "perform"
    static let performStart = "start"
    static let performStop = "stop"
    static let gestureSourceKey = "gestureSource"
    static let gestureSequenceKey = "gestureSequence"
    static let gestureDateKey = "gestureDate"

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

    static func encode(_ event: GestureEvent) -> [String: Any] {
        [gestureKey: event.gesture.rawValue,
         gestureSourceKey: event.source.uuidString,
         gestureSequenceKey: event.sequence,
         gestureDateKey: event.date.timeIntervalSince1970]
    }

    static func decodeGesture(_ message: [String: Any]) -> GestureEvent? {
        guard let raw = message[gestureKey] as? String, let gesture = WristGesture(rawValue: raw),
              let sourceString = message[gestureSourceKey] as? String, let source = UUID(uuidString: sourceString),
              let sequence = message[gestureSequenceKey] as? Int,
              let seconds = message[gestureDateKey] as? Double else { return nil }
        return GestureEvent(source: source, sequence: sequence, gesture: gesture, date: Date(timeIntervalSince1970: seconds))
    }
}
