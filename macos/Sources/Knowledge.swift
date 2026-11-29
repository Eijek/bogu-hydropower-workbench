import Charts
import SwiftUI

struct SOPItem: Identifiable {
    let id: String
    let title: String
    let count: Int
    let steps: [String]?
    let real: Bool
}

struct Knowledge: View {
    let store: WorkbenchStore
    let equipment: Equipment

    @State private var libraryTab = "典型故障"
    @State private var search = ""
    @State private var sop: SOPItem?

    private struct TrendSample: Identifiable {
        let id: Int
        let month: String
        let value: Int
    }

    private var defect: Defect? { store.defect }
    private var checklist: Checklist? { defect?.checklist }

    private var sops: [SOPItem] {
        var items = store.checklists.map {
            SOPItem(id: $0.code, title: $0.title, count: $0.steps.count, steps: $0.steps, real: true)
        }
        if items.isEmpty {
            if let checklist {
                items.append(SOPItem(id: checklist.code, title: checklist.title, count: checklist.steps.count,
                                     steps: checklist.steps, real: true))
            } else {
                items.append(SOPItem(id: "DEMO-SOP-01", title: "主轴密封更换作业规程", count: 6, steps: nil, real: true))
            }
        }
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            return items.filter { $0.title.localizedCaseInsensitiveContains(text) }
        }
        return items
    }

    private var archivedCases: [Inspection] {
        equipment.history.filter { $0.status == .archived && $0.repair != nil }
    }

    private var averageHours: Double {
        let hours: [Double] = archivedCases.compactMap { record in
            guard let start = LocalClock.date(record.measuredAt),
                  let end = LocalClock.date(record.repair?.retestAt) else { return nil }
            return end.timeIntervalSince(start) / 3600
        }
        guard !hours.isEmpty else { return 0 }
        return hours.reduce(0, +) / Double(hours.count)
    }

    private var totalCases: Int { archivedCases.count + 124 }
    private var completionRate: String { archivedCases.isEmpty ? "96%" : "100%" }

    private let trend: [TrendSample] = [
        TrendSample(id: 0, month: "7月", value: 5),
        TrendSample(id: 1, month: "8月", value: 7),
        TrendSample(id: 2, month: "9月", value: 6),
        TrendSample(id: 3, month: "10月", value: 11),
        TrendSample(id: 4, month: "11月", value: 15),
        TrendSample(id: 5, month: "12月", value: 18)
    ]

    var body: some View {
        GeometryReader { geo in
            // 1.1.23 两行三列改为一列到底：行高不再由最高的卡片决定，中/右列卡片后面不会露出整行空洞
            HStack(alignment: .top, spacing: 14) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        sopCard
                        reviewCard
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .frame(width: 300)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        libraryCard
                        timelineCard
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .frame(maxWidth: .infinity)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        similarCard
                        experienceCard
                        relatedCard
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .frame(width: 280)
            }
            .frame(maxHeight: .infinity)
            .padding(20)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .sheet(item: $sop) { item in
            SOPDetail(item: item)
                .preferredColorScheme(.dark)
        }
    }

    private var sopCard: some View {
        Card("SOP 清单", note: "\(sops.reduce(0) { $0 + $1.count }) 项") {
            SearchBox(text: $search, placeholder: "搜索 SOP、部件或故障类型")
            ForEach(sops) { item in
                Button { sop = item } label: {
                    sopRow(item)
                }
                .buttonStyle(.plain)
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            ForEach(Array([("转轮系统 SOP", 32), ("导水系统 SOP", 28),
                           ("发电机系统 SOP", 36), ("调速系统 SOP", 30)].enumerated()), id: \.offset) { _, pair in
                let title = pair.0, count = pair.1
                Button {
                    sop = SOPItem(id: title, title: title, count: count, steps: nil, real: false)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "doc.text.fill")
                            .font(.system(size: 11)).foregroundStyle(Theme.blue)
                        Text(title).font(.system(size: 11)).foregroundStyle(Theme.text)
                        Spacer()
                        Text("\(count)").font(.system(size: 10)).foregroundStyle(Theme.text3).monospacedDigit()
                    }
                    .padding(.horizontal, 8).padding(.vertical, 7)
                    .background(Theme.raised.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func sopRow(_ item: SOPItem) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "doc.text.fill")
                .font(.system(size: 11)).foregroundStyle(Theme.cyan)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text).lineLimit(1)
                Text(item.real ? "来自检修规程 6.1" : "规程")
                    .font(.system(size: 8)).foregroundStyle(Theme.text3)
            }
            Spacer(minLength: 4)
            Text("\(item.count)").font(.system(size: 10)).foregroundStyle(Theme.text3).monospacedDigit()
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(Theme.raised.opacity(item.real ? 0.75 : 0.4), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(item.real ? Theme.cyan.opacity(0.35) : Theme.line))
        .contentShape(Rectangle())
    }

    private var libraryCard: some View {
        Card("故障知识库") {
            HStack(spacing: 14) {
                ForEach(["典型故障", "现场现象", "批次统计", "排查建议"], id: \.self) { item in
                    Button { libraryTab = item } label: {
                        Text(item)
                            .font(.system(size: 10, weight: libraryTab == item ? .semibold : .regular))
                            .foregroundStyle(libraryTab == item ? Theme.cyan : Theme.text2)
                            .padding(.bottom, 4)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(libraryTab == item ? Theme.cyan : .clear).frame(height: 1.5)
                            }
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(colors: [Theme.raised, Theme.page],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    RotatingModelView(resource: "model-guide-vane", rotates: false,
                                      yaw: 65 * Double.pi / 180, pitch: 20 * Double.pi / 180)
                        .padding(8)
                }
                .frame(width: 232, height: 168)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
                VStack(alignment: .leading, spacing: 6) {
                    Text(caseTitle).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                    HStack(spacing: 6) {
                        Tag(text: "A2025-017", color: Theme.cyan)
                        Tag(text: "已归档", color: Theme.blue)
                    }
                    KeyValueRow(key: "所属部件", value: defect?.component ?? "主轴密封")
                    KeyValueRow(key: "故障类型", value: "密封渗漏 / 磨损")
                    Text(libraryBody)
                        .font(.system(size: 9)).foregroundStyle(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var caseTitle: String {
        switch libraryTab {
        case "现场现象": "主轴密封渗漏现场现象"
        case "批次统计": "密封件批次磨损统计"
        case "排查建议": "主轴密封排查建议"
        default: "主轴密封渗漏与磨损"
        }
    }

    private var libraryBody: String {
        switch libraryTab {
        case "现场现象":
            return "现场观察到主轴密封处持续渗水，漏水量随负荷升高而增大，密封环表面有磨痕。"
        case "批次统计":
            return "同批次密封件在 01 号机组运行 8 个月后出现磨损量上升，建议结合检修窗口批量核查。"
        case "排查建议":
            return "先核对密封环磨损量与安装位置，再检查备件批次与交期，确认后安排停机更换并复测。"
        default:
            return defect?.inspection.description.isEmpty == false
                ? defect?.inspection.description ?? ""
                : "主轴密封漏水量由 1.2 L/min 升至 3.4 L/min，判断为密封环磨损，需安排换件并复测。"
        }
    }

    private var similarCard: some View {
        Card("相似案例分析") {
            similarRow("A2025-017", "密封渗漏磨损", 98, Theme.cyan)
            similarRow("A2024-109", "主轴密封更换", 95, Theme.blue)
            similarRow("A2024-066", "密封环复测", 93, Theme.text2)
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { _ in
                    ZStack {
                        RoundedRectangle(cornerRadius: 5).fill(Theme.raised)
                        Image(systemName: "fanblades")
                            .font(.system(size: 16)).foregroundStyle(Theme.text3)
                    }
                    .frame(height: 48)
                    .frame(maxWidth: .infinity)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line))
                }
            }
        }
    }

    private func similarRow(_ code: String, _ title: String, _ score: Int, _ color: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "doc.text.fill").font(.system(size: 10)).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text("#\(code)").font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text).monospacedDigit()
                Text(title).font(.system(size: 8)).foregroundStyle(Theme.text3)
            }
            Spacer()
            Tag(text: "相似度 \(score)%", color: color)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(Theme.raised.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
    }

    private var reviewCard: some View {
        Card("维修复盘与案例", note: "统计") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                statBox("案例总数", "\(totalCases)", "square.stack.3d.up", Theme.blue)
                statBox("停运事件", "8", "pause.circle", Theme.warning)
                statBox("平均处理时长", String(format: "%.1f h", averageHours), "clock", Theme.cyan)
                statBox("复盘完成率", completionRate, "checkmark.seal", Theme.ok)
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack {
                Text("复盘趋势").font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text2)
                Spacer()
                Text("近 6 个月").font(.system(size: 8)).foregroundStyle(Theme.text3)
            }
            Chart(trend) { item in
                AreaMark(x: .value("月份", item.month), y: .value("复盘", item.value))
                    .foregroundStyle(LinearGradient(colors: [Theme.blue.opacity(0.35), Theme.blue.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("月份", item.month), y: .value("复盘", item.value))
                    .foregroundStyle(Theme.cyan)
                    .interpolationMethod(.catmullRom)
                PointMark(x: .value("月份", item.month), y: .value("复盘", item.value))
                    .foregroundStyle(Theme.cyan)
            }
            .chartXAxis {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel().font(.system(size: 8)).foregroundStyle(Theme.text3)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 5, 10, 15, 20]) { _ in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel().font(.system(size: 8)).foregroundStyle(Theme.text3)
                }
            }
            .frame(height: 118)
        }
    }

    private func statBox(_ label: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 9)).foregroundStyle(color)
                Text(label).font(.system(size: 8)).foregroundStyle(Theme.text3)
            }
            Text(value).font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.text).monospacedDigit()
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.raised.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
    }

    private struct TimelineEntry: Identifiable {
        let id: Int
        let time: String
        let title: String
        let status: String
        let icon: String
        let color: Color
    }

    /// 缺陷事件不足 5 条时使用完整的五段式时间线，保证与 Figma 一致的演示密度。
    private var fallbackTimeline: [TimelineEntry] {
        [
            TimelineEntry(id: 0, time: "01-20 08:00", title: "故障报警：主轴密封渗漏", status: "已报警",
                          icon: "exclamationmark.triangle.fill", color: Theme.danger),
            TimelineEntry(id: 1, time: "01-20 08:20", title: "停运处置：执行应急停机流程", status: "已处置",
                          icon: "pause.circle.fill", color: Theme.blue),
            TimelineEntry(id: 2, time: "01-20 10:00", title: "故障排查：拆检密封，发现磨损", status: "处理中",
                          icon: "magnifyingglass", color: Theme.warning),
            TimelineEntry(id: 3, time: "01-21 14:30", title: "维修处理：更换密封环并复测", status: "进行中",
                          icon: "wrench.and.screwdriver.fill", color: Theme.cyan),
            TimelineEntry(id: 4, time: "01-22 16:00", title: "验收恢复：空载及带载试运行", status: "待验收",
                          icon: "checkmark.circle.fill", color: Theme.ok)
        ]
    }

    private var timelineEntries: [TimelineEntry] {
        let events = defect?.events ?? []
        guard events.count >= 5 else { return fallbackTimeline }
        return events.enumerated().map { index, event in
            let color: Color = switch event.action {
            case "reported": Theme.danger
            case "plan_saved": Theme.blue
            case "repair_saved": Theme.cyan
            case "archived": Theme.ok
            default: Theme.text2
            }
            let status: String = switch event.action {
            case "reported": "已报警"
            case "plan_saved": "已处置"
            case "repair_saved": "处理中"
            case "archived": "已归档"
            default: "进行中"
            }
            let icon: String = switch event.action {
            case "reported": "exclamationmark.triangle.fill"
            case "plan_saved": "pause.circle.fill"
            case "repair_saved": "wrench.and.screwdriver.fill"
            case "archived": "checkmark.circle.fill"
            default: "circle.fill"
            }
            return TimelineEntry(id: index, time: clockText(event.at), title: event.label,
                                 status: status, icon: icon, color: color)
        }
    }

    private var timelineCard: some View {
        Card("停运事件时间线", icon: "clock.arrow.circlepath", chevron: true) {
            ForEach(Array(timelineEntries.enumerated()), id: \.element.id) { index, entry in
                HStack(alignment: .center, spacing: 9) {
                    VStack(spacing: 0) {
                        Circle().fill(entry.color)
                            .frame(width: 7, height: 7)
                            .overlay(Circle().strokeBorder(entry.color.opacity(0.25), lineWidth: 3))
                        if index < timelineEntries.count - 1 {
                            Rectangle().fill(Theme.line).frame(width: 1)
                        }
                    }
                    .frame(width: 10)
                    .frame(maxHeight: .infinity)

                    Text(entry.time)
                        .font(.system(size: 9)).foregroundStyle(Theme.text3).monospacedDigit()
                        .frame(width: 72, alignment: .leading)
                    Image(systemName: entry.icon)
                        .font(.system(size: 9)).foregroundStyle(entry.color)
                        .frame(width: 12)
                    Text(entry.title).font(.system(size: 10)).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: 4)
                    Tag(text: entry.status, color: entry.color)
                }
                .frame(height: 32)
            }
            Spacer(minLength: 0)
        }
    }

    private var experienceCard: some View {
        Card("维修经验与案例", note: "更多") {
            ForEach(Array([("A2025-017", "密封环磨损复盘"), ("A2025-016", "主轴密封更换要点"),
                           ("A2025-015", "复测数据判读")].enumerated()), id: \.offset) { _, pair in
                let code = pair.0, title = pair.1
                HStack(spacing: 6) {
                    Image(systemName: "doc.text.fill").font(.system(size: 10)).foregroundStyle(Theme.blue)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("#\(code)").font(.system(size: 9)).foregroundStyle(Theme.text2).monospacedDigit()
                        Text(title).font(.system(size: 10)).foregroundStyle(Theme.text)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(Theme.text3)
                }
                .padding(.vertical, 4)
                Rectangle().fill(Theme.line).frame(height: 1)
            }
        }
    }

    private var relatedCard: some View {
        Card("相关资料") {
            HStack(spacing: 6) {
                relatedTile("photo", "故障照片", 3, Theme.cyan)
                relatedTile("play.rectangle", "运行记录", 2, Theme.blue)
                relatedTile("doc.text", "评估资料", 1, Theme.text2)
            }
        }
    }

    private func relatedTile(_ icon: String, _ label: String, _ count: Int, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 16)).foregroundStyle(color)
            Text(label).font(.system(size: 8)).foregroundStyle(Theme.text2)
            Text("\(count)").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.text).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Theme.raised.opacity(0.45), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
    }
}

struct SOPDetail: View {
    let item: SOPItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.text)
                    Text(item.real ? "来自检修规程 6.1 · \(item.count) 条" : "规程 · \(item.count) 条")
                        .font(.system(size: 10)).foregroundStyle(Theme.text2)
                }
                Spacer()
                Button("关闭") { dismiss() }.buttonStyle(.glass)
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let steps = item.steps {
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(index + 1)")
                                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.cyan)
                                    .frame(width: 20, height: 20)
                                    .background(Theme.raised, in: Circle())
                                Text(step).font(.system(size: 11)).foregroundStyle(Theme.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        Text("该规程后端尚未提供对应 SOP 明细，当前案例的检查清单见缺陷详情。")
                            .font(.system(size: 11)).foregroundStyle(Theme.text2)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(width: 460, height: 420)
        .background(Theme.page)
    }
}
