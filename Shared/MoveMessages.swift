import Foundation

nonisolated enum MoveCommand: String, Sendable {
    case record, recordAnother, save, redo, clear
}

nonisolated enum MoveStatus: Sendable, Equatable {
    case countdown(Int), recording, captured, tooStill, saved(takes: Int), failed(String)
}

nonisolated enum MoveMessage {
    private static let commandKey = "moveCommand"
    private static let statusKey = "moveStatus"
    private static let countKey = "moveCount"
    private static let errorKey = "moveError"

    static func encode(_ command: MoveCommand) -> [String: Any] {
        [commandKey: command.rawValue]
    }

    static func decodeCommand(_ message: [String: Any]) -> MoveCommand? {
        guard let command = message[commandKey] as? String else { return nil }
        return MoveCommand(rawValue: command)
    }

    static func encode(_ status: MoveStatus) -> [String: Any] {
        switch status {
        case .countdown(let count): [statusKey: "countdown", countKey: count]
        case .recording: [statusKey: "recording"]
        case .captured: [statusKey: "captured"]
        case .tooStill: [statusKey: "tooStill"]
        case .saved(let takes): [statusKey: "saved", countKey: takes]
        case .failed(let message): [statusKey: "failed", errorKey: message]
        }
    }

    static func decodeStatus(_ message: [String: Any]) -> MoveStatus? {
        switch message[statusKey] as? String {
        case "countdown":
            guard let count = message[countKey] as? Int else { return nil }
            return .countdown(count)
        case "recording": return .recording
        case "captured": return .captured
        case "tooStill": return .tooStill
        case "saved":
            guard let takes = message[countKey] as? Int else { return nil }
            return .saved(takes: takes)
        case "failed":
            guard let error = message[errorKey] as? String else { return nil }
            return .failed(error)
        default: return nil
        }
    }
}

nonisolated enum MoveTakeStore {
    static let headKey = "moves.head.takes"
    static let wristKey = "moves.wrist.takes"

    static func load(key: String) -> [MoveMatcher.Take] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([MoveMatcher.Take].self, from: data)) ?? []
    }

    static func save(_ takes: [MoveMatcher.Take], key: String) {
        if takes.isEmpty {
            UserDefaults.standard.removeObject(forKey: key)
        } else if let data = try? JSONEncoder().encode(takes) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
