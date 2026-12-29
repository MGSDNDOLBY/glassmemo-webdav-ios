import Foundation

enum SyncLogLevel: String, Codable {
    case info, success, warning, error

    var symbol: String {
        switch self {
        case .info: return "info.circle"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }
}

struct SyncLogEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var at: Date = Date()
    var level: SyncLogLevel
    var message: String
}

struct SyncResult {
    var pulled: Int = 0
    var pushed: Int = 0
    var deleted: Int = 0
    var conflicts: Int = 0
}
