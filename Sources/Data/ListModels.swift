import Foundation

enum ListScope: Equatable {
    case all
    case custom(String)
    case smart(String)
}

struct CustomList: Identifiable, Equatable, Codable {
    let id: String
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var colorHex: String? = nil
    var icon: String? = nil
    var sortOrder: Double = 0
}

enum SmartListField: String, Codable, CaseIterable, Identifiable {
    case app
    case type
    case text
    case date
    case pinned

    var id: String { rawValue }

    var title: String {
        switch self {
        case .app: return "来源 App"
        case .type: return "内容类型"
        case .text: return "文本"
        case .date: return "日期"
        case .pinned: return "置顶"
        }
    }
}

enum SmartListOperator: String, Codable, CaseIterable, Identifiable {
    case equals
    case notEquals
    case contains
    case notContains
    case withinDays
    case olderThanDays
    case today

    var id: String { rawValue }

    var title: String {
        switch self {
        case .equals: return "等于"
        case .notEquals: return "不等于"
        case .contains: return "包含"
        case .notContains: return "不包含"
        case .withinDays: return "在最近 N 天内"
        case .olderThanDays: return "早于 N 天"
        case .today: return "今天"
        }
    }

    static func options(for field: SmartListField) -> [SmartListOperator] {
        switch field {
        case .app: return [.equals, .notEquals]
        case .type: return [.equals]
        case .text: return [.contains, .notContains]
        case .date: return [.withinDays, .olderThanDays, .today]
        case .pinned: return [.equals]
        }
    }
}

struct SmartListRule: Identifiable, Codable, Equatable {
    var id: String
    var field: SmartListField
    var op: SmartListOperator
    var value: String

    init(
        id: String = UUID().uuidString,
        field: SmartListField,
        op: SmartListOperator,
        value: String
    ) {
        self.id = id
        self.field = field
        self.op = op
        self.value = value
    }

    static func defaultRule() -> SmartListRule {
        SmartListRule(field: .type, op: .equals, value: ClipType.text)
    }

    static func defaultValue(for field: SmartListField) -> String {
        switch field {
        case .app: return ""
        case .type: return ClipType.text
        case .text: return ""
        case .date: return "7"
        case .pinned: return "1"
        }
    }
}

struct SmartList: Identifiable, Equatable, Codable {
    let id: String
    var name: String
    var matchAll: Bool
    var rules: [SmartListRule]
    var createdAt: Date
    var updatedAt: Date
    var colorHex: String? = nil
    var icon: String? = nil
    var sortOrder: Double = 0
}

enum DateFilter: String, CaseIterable, Identifiable {
    case any
    case today
    case last7Days
    case last30Days

    var id: String { rawValue }

    var title: String {
        switch self {
        case .any: return "全部时间"
        case .today: return "今天"
        case .last7Days: return "最近 7 天"
        case .last30Days: return "最近 30 天"
        }
    }

    var cutoff: Date? {
        let now = Date()
        switch self {
        case .any:
            return nil
        case .today:
            return Calendar.current.startOfDay(for: now)
        case .last7Days:
            return now.addingTimeInterval(-7 * 86_400)
        case .last30Days:
            return now.addingTimeInterval(-30 * 86_400)
        }
    }
}

enum ListAppearance {
    static let colors: [(name: String, hex: String)] = [
        ("红", "#FF5A5F"),
        ("橙", "#FF9F0A"),
        ("黄", "#FFD60A"),
        ("绿", "#30D158"),
        ("青", "#5AC8FA"),
        ("蓝", "#0A84FF"),
        ("紫", "#BF5AF2"),
        ("粉", "#FF375F"),
        ("灰", "#8E8E93")
    ]

    static let icons: [String] = [
        "folder", "star.fill", "bookmark.fill", "tag.fill", "tray.fill",
        "archivebox.fill", "doc.text.fill", "lightbulb.fill", "flag.fill",
        "bolt.fill", "photo.fill", "link"
    ]
}

struct KnownApp: Identifiable, Equatable {
    let bundleID: String
    let name: String

    var id: String { bundleID }
}

enum ManagedListRef: Hashable {
    case custom(String)
    case smart(String)
}
