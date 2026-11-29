import Foundation

/// 运行与检修定值，取自《运行规程》《检修规程》，整理见交接资料/规程提取/03-运行定值阈值.csv。
struct StandardRow: Identifiable {
    let id: Int
    let metric: String
    let limit: String
    let unit: String
    let source: String
    var note: String?
}

enum Standards {
    static let rows: [StandardRow] = [
        .init(id: 0, metric: "推力头摆度", limit: "<0.25", unit: "mm", source: "运行规程 第37条"),
        .init(id: 1, metric: "水机摆度", limit: "<0.20", unit: "mm", source: "运行规程 第37条"),
        .init(id: 2, metric: "上机架水平双振幅", limit: "<0.07", unit: "mm", source: "运行规程 第37条"),
        .init(id: 3, metric: "上机架垂直双振幅", limit: "<0.05", unit: "mm", source: "运行规程 第37条"),
        .init(id: 4, metric: "定子线圈温度", limit: "≤120", unit: "℃", source: "运行规程 第24条"),
        .init(id: 5, metric: "铁心温升", limit: "≤65", unit: "K", source: "运行规程 第24条"),
        .init(id: 6, metric: "转子线圈温度", limit: "≤130", unit: "℃", source: "运行规程 第24条"),
        .init(id: 7, metric: "定子线圈绝缘电阻", limit: "≥6", unit: "MΩ", source: "运行规程 第25条"),
        .init(id: 8, metric: "吸收比 R60/R15", limit: ">1.65", unit: "—", source: "运行规程 第25条"),
        .init(id: 9, metric: "励磁回路绝缘电阻", limit: "≥0.5", unit: "MΩ", source: "运行规程 第26条"),
        .init(id: 10, metric: "补气阀动作真空度", limit: "0.05", unit: "MPa", source: "检修规程 5.1"),
        .init(id: 11, metric: "水导润滑水流量", limit: "8×10⁻³", unit: "m³/s", source: "检修规程 5.1.5"),
        .init(id: 12, metric: "导叶操作最低油压", limit: "≤0.3", unit: "MPa", source: "检修规程 7.4.7.14"),
        .init(id: 13, metric: "主轴密封盘根漏水", limit: "允许少量", unit: "—",
              source: "检修规程 5.1.5", note: "作冷却润滑水，无量化限值"),
        .init(id: 14, metric: "导叶漏水量测试", limit: "≥8 根必测", unit: "根",
              source: "检修规程 6.1.3.9", note: "更换端面/立面止水密封超过 8 根后")
    ]

    /// 主轴密封类的漏水量测点没有量化限值，按规程要求提示测量条件。
    static func row(for point: Point?) -> StandardRow? {
        guard let point else { return nil }
        if point.name.contains("漏水") { return rows[13] }
        if point.name.contains("摆度") { return rows[1] }
        if point.name.contains("绝缘") { return rows[7] }
        if point.name.contains("温度") { return rows[4] }
        return nil
    }

    static func limitText(_ row: StandardRow) -> String {
        row.unit == "—" ? row.limit : "\(row.limit) \(row.unit)"
    }
}
