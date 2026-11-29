import Foundation

let demoCode = "HWM-01"
let productName = "波谷"

func machineName(_ code: String) -> String { code == demoCode ? "01 号机组" : code }

enum RecordStatus: String, Codable, CaseIterable, Identifiable {
    case normal, pending, inProgress = "in_progress", archived
    var id: String { rawValue }
    var label: String {
        switch self {
        case .normal: "正常"
        case .pending: "待处理"
        case .inProgress: "处理中"
        case .archived: "已归档"
        }
    }
}

struct Point: Decodable, Identifiable {
    let id: Int
    let name, unit, component: String
    let componentId: Int
    let demoWearMm: Double?
}

struct Repair: Codable {
    var result = ""
    var retestAt: String?
    var retestValue: Double?
    var conclusion = ""
    var spareCode: String?
    var quantity: Int?
    var archiveNote: String?
    var archivedAt: String?
    var shutdown: Bool?
    var shutdownScope: String?
    var shutdownStart: String?
    var shutdownEnd: String?
}

struct Inspection: Decodable, Identifiable {
    let id, pointId: Int
    let measuredAt: String
    let value: Double
    let abnormal: Bool
    let description: String
    let defectId: Int?
    let status: RecordStatus?
    let severity: String?
    let repair: Repair?
    let photo: String?
    var displayStatus: RecordStatus { status ?? .normal }
}

struct Equipment: Decodable {
    let code, name: String
    let points: [Point]
    let history: [Inspection]
    var activeDefect: Inspection? { history.first { $0.defectId != nil && $0.status != .archived } }
    var lastDefect: Inspection? { activeDefect ?? history.first { $0.defectId != nil } }
    func point(_ id: Int) -> Point? { points.first { $0.id == id } }
}

struct FieldInspectionSnapshot: Decodable {
    let hydraulic: [FieldInspectionMetric]
    let vibration: [VibrationTrend]
    let gauges: [FieldInspectionMetric]
    let auxiliary: [FieldInspectionMetric]
}

struct FieldInspectionMetric: Decodable, Identifiable {
    let id, name, unit, valueText, rangeText, measuredAt: String
    let value, lowerLimit, upperLimit, scaleMax: Double?

    var abnormal: Bool {
        if let value {
            if let lowerLimit, value < lowerLimit { return true }
            if let upperLimit, value > upperLimit { return true }
            return false
        }
        return valueText != "正常"
    }
}

struct VibrationTrend: Decodable, Identifiable {
    let id, name, unit: String
    let warning: Double
    let samples: [VibrationSample]
}

struct VibrationSample: Decodable, Identifiable {
    let time: String
    let value: Double
    var id: String { time }
}

struct Plan: Codable, Equatable {
    var severity: String?
    var priority: String?
    var plannedStart: String?
    var plannedEnd: String?
    var shutdown = false
    var shutdownScope = ""
    var shutdownStart: String?
    var shutdownEnd: String?

    init(legacy: Repair? = nil) {
        shutdown = legacy?.shutdown ?? false
        shutdownScope = legacy?.shutdownScope ?? ""
        shutdownStart = legacy?.shutdownStart
        shutdownEnd = legacy?.shutdownEnd
    }
}

struct Spare: Decodable, Identifiable {
    let code, name, specification: String
    let stock, leadDays: Int
    var id: String { code }
}

struct Checklist: Decodable, Identifiable {
    let code, title: String
    let steps: [String]
    var id: String { code }
}

struct WorkEvent: Decodable {
    let at, action: String
    var label: String {
        switch action {
        case "reported": "异常上报"
        case "plan_saved": "保存研判与检修计划"
        case "repair_saved": "保存维修记录"
        case "archived": "确认归档"
        default: "更新记录"
        }
    }
}

struct Defect: Decodable {
    let id: Int
    let status: RecordStatus
    let equipmentCode, component, point, unit: String
    let inspection: Inspection
    let plan: Plan?
    let repair: Repair?
    let events: [WorkEvent]
    let spares: [Spare]
    let checklist: Checklist?
}

struct InspectionPayload: Encodable, Equatable {
    let requestKey: String
    let pointId: Int
    let measuredAt: String
    let value: Double
    let abnormal: Bool
    let description: String
    let photo: String?
}

struct ChangeResult: Decodable {
    let id: Int
    let status: RecordStatus
}

enum LocalClock {
    static let zone = TimeZone(identifier: "Asia/Shanghai")!
    static func format(_ date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.string(from: date)
    }

    static func date(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = raw.count < 19 ? "yyyy-MM-dd'T'HH:mm" : "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: String(raw.prefix(19)))
    }

    static func label(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "—" }
        return String(raw.prefix(16)).replacingOccurrences(of: "T", with: " ")
    }
}

func measurement(_ number: Double?) -> String {
    number.map { $0.formatted(.number.precision(.fractionLength(0...3))) } ?? "—"
}

struct FormIssue: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

func decimal(_ raw: String, name: String) throws -> Double {
    guard let value = Double(raw.trimmingCharacters(in: .whitespacesAndNewlines)), value.isFinite, value >= 0 else {
        throw FormIssue(message: "请输入有效的" + name + "。")
    }
    return value
}
