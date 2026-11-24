import AppKit
import Charts
import SwiftUI

enum Destination: String, CaseIterable, Identifiable {
    case overview = "设备总览", inspection = "巡检上报", defect = "缺陷与维修", history = "设备履历"
    case fieldInspection = "现场巡检", fieldRepair = "维修与复测"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .inspection: "plus.circle"
        case .defect: "wrench.and.screwdriver"
        case .history: "list.bullet.rectangle"
        case .fieldInspection: "camera"
        case .fieldRepair: "checkmark.seal"
        }
    }
    var field: Bool { self == .fieldInspection || self == .fieldRepair }
}

@MainActor @Observable final class WorkbenchStore {
    let backend = BackendRuntime()
    var api: API?
    var equipment: Equipment?
    var selection: Destination? = .overview
    var defectID: Int?
    var issue: String?
    var booting = false

    func start() async {
        guard !booting else { return }
        if api != nil { await refresh(); return }
        booting = true
        defer { booting = false }
        do {
            let environment = ProcessInfo.processInfo.environment
            let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
                .appending(path: "cn.hydropower.maintenance.Workbench", directoryHint: .isDirectory)
            let database = environment["HWM_MAC_DATABASE"].map { URL(fileURLWithPath: $0) }
                ?? base.appending(path: "maintenance.sqlite")
            api = try await backend.start(database: database, importFrom: environment["HWM_IMPORT_DB"])
            await refresh()
        } catch { issue = error.localizedDescription }
    }

    func refresh() async {
        guard let api else { return }
        do { equipment = try await api.get("equipment/" + demoCode); issue = nil }
        catch { issue = error.localizedDescription }
    }

    func navigate(_ destination: Destination, record: Int? = nil) {
        if destination == .defect || destination == .fieldRepair {
            defectID = record ?? equipment?.lastDefect?.defectId
        }
        selection = destination
    }
}

let brand = Color(red: 0.04, green: 0.46, blue: 0.43)
let issueColor = Color(red: 0.58, green: 0.32, blue: 0.08)

struct WorkbenchView: View {
    @Bindable var store: WorkbenchStore

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { store.selection }, set: { choice in if let choice { store.navigate(choice) } })) {
                Section("设备与作业") {
                    ForEach(Destination.allCases.filter { !$0.field }) { item in
                        Label(item.rawValue, systemImage: item.icon).tag(item)
                    }
                }
                Section("现场作业") {
                    ForEach(Destination.allCases.filter(\.field)) { item in
                        Label(item.rawValue, systemImage: item.icon).tag(item)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 168, ideal: 198, max: 249)
            .safeAreaInset(edge: .bottom, alignment: .leading) {
                Label("01 号机组 · 课题演示", systemImage: "drop")
                    .font(.caption).foregroundStyle(.secondary).padding(14)
            }
        } detail: {
            Group {
                if let api = store.api, let equipment = store.equipment {
                    destination(equipment: equipment, api: api)
                } else if let issue = store.issue {
                    ContentUnavailableView {
                        Label("数据尚未就绪", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(issue).textSelection(.enabled)
                    } actions: {
                        Button("重试") { Task { await store.start() } }.buttonStyle(.glassProminent)
                    }
                } else {
                    ProgressView("正在准备本地数据…").frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background {
                LinearGradient(colors: [Color(nsColor: .windowBackgroundColor), brand.opacity(0.09)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
            }
            .navigationTitle(store.selection?.rawValue ?? productName)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            Button { Task { await store.refresh() } } label: { Label("刷新", systemImage: "arrow.clockwise") }
                                .buttonStyle(.glass)
                            Button { store.navigate(.inspection) } label: { Label("新建巡检", systemImage: "plus") }
                                .tint(brand).buttonStyle(.glassProminent)
                        }
                    }
                }
            }
        }
        .tint(brand)
        .environment(\.timeZone, LocalClock.zone)
        .task { await store.start() }
    }

    @ViewBuilder private func destination(equipment: Equipment, api: API) -> some View {
        switch store.selection ?? .overview {
        case .overview:
            Overview(equipment: equipment, open: store.navigate)
        case .history:
            History(equipment: equipment) { store.navigate(.defect, record: $0) }
        case .inspection, .fieldInspection:
            InspectionForm(equipment: equipment, api: api, field: store.selection == .fieldInspection) { id, field in
                await store.refresh()
                store.navigate(id == nil ? .history : field ? .fieldRepair : .defect, record: id)
            }
            .id(store.selection)
        case .defect, .fieldRepair:
            if let id = store.defectID ?? equipment.lastDefect?.defectId {
                RepairForm(id: id, api: api, field: store.selection == .fieldRepair, refreshed: { await store.refresh() },
                           openDesktop: { store.navigate(.defect, record: id) },
                           openHistory: { store.navigate(.history) })
                    .id("\(id)-\(store.selection?.rawValue ?? "")")
            } else {
                ContentUnavailableView {
                    Label("暂无缺陷", systemImage: "checkmark.circle")
                } description: {
                    Text("巡检标记为异常后会在这里生成缺陷。")
                } actions: {
                    Button("填写巡检") { store.navigate(.inspection) }.buttonStyle(.glassProminent)
                }
            }
        }
    }
}

struct Panel<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title).font(.headline)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.primary.opacity(0.075)))
    }
}

struct StatusPill: View {
    let status: RecordStatus
    var body: some View {
        let color: Color = status == .pending ? issueColor : status == .inProgress ? .blue : brand
        Text(status.label).font(.caption.weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal, 9).padding(.vertical, 4).background(color.opacity(0.12), in: Capsule())
    }
}

struct Overview: View {
    let equipment: Equipment
    let open: (Destination, Int?) -> Void
    @State private var pointID: Int?
    @State private var trend = "全部"

    var point: Point? { equipment.points.first { $0.id == pointID } ?? equipment.points.first }
    var rows: [Inspection] { equipment.history.filter { $0.pointId == point?.id } }
    var pending: [Inspection] { equipment.history.filter { $0.status == .pending || $0.status == .inProgress } }
    var latestRetest: Repair? {
        rows.filter { $0.status == .archived }.compactMap(\.repair).max { ($0.retestAt ?? "") < ($1.retestAt ?? "") }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(productName).font(.largeTitle.weight(.bold))
                    Text("\(machineName(equipment.code)) · \(equipment.name)").foregroundStyle(.secondary)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) { metrics }.frame(minWidth: 635)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), spacing: 12) { metrics }
                }
                .zIndex(1)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        trendPanel.frame(minWidth: 350, maxWidth: .infinity)
                        workPanel.frame(width: 258)
                    }
                    VStack(spacing: 14) { trendPanel; workPanel }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        historyPreview.frame(minWidth: 350, maxWidth: .infinity)
                        componentPanel.frame(width: 258)
                    }
                    VStack(spacing: 14) { historyPreview; componentPanel }
                }
            }.padding(20)
        }
    }

    @ViewBuilder private var metrics: some View {
        let value = measurement(rows.first?.value)
        let unit = point?.unit ?? ""
        ExpandableCard(title: "最近巡检测值", value: "\(value) \(unit)", tint: brand) {
            metricContent("最近巡检测值", value, unit, "drop", labelColor: brand)
        } detail: {
            if let reading = rows.first, let point {
                VStack(alignment: .leading, spacing: 3) {
                    Text("测点").font(.caption).foregroundStyle(.secondary)
                    Text(point.name)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("巡检时间").font(.caption).foregroundStyle(.secondary)
                    Text(LocalClock.label(reading.measuredAt)).monospacedDigit()
                }
                StatusPill(status: reading.displayStatus)
                if !reading.description.isEmpty {
                    Text(reading.description).foregroundStyle(.secondary)
                }
            } else {
                Label("此测点暂无巡检记录", systemImage: "drop").foregroundStyle(.secondary)
            }
        }
        metric("未归档缺陷", String(pending.count), "条", "exclamationmark.triangle")
        metric("巡检记录", String(rows.count), "条", "list.bullet.rectangle")
        metric("最近复测", measurement(latestRetest?.retestValue), point?.unit ?? "", "chart.line.uptrend.xyaxis")
    }

    private func metric(_ label: String, _ value: String, _ unit: String, _ icon: String) -> some View {
        metricContent(label, value, unit, icon)
            .padding(15)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 17))
    }

    private func metricContent(_ label: String, _ value: String, _ unit: String, _ icon: String, labelColor: Color = .secondary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: icon).font(.subheadline.weight(.medium)).foregroundStyle(labelColor)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var trendPanel: some View {
        Panel(title: point?.name.appending("趋势") ?? "测点趋势") {
            HStack {
                if equipment.points.count > 1 {
                    Picker("测点", selection: $pointID) {
                        ForEach(equipment.points) { point in Text(point.name).tag(Optional(point.id)) }
                    }.fixedSize()
                }
                Spacer()
                Picker("记录类型", selection: $trend) {
                    ForEach(["全部", "巡检", "复测"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 178)
            }
            let samples = chartSamples
            if samples.isEmpty { Text("暂无此类型的测量值。").foregroundStyle(.secondary).padding(.vertical, 31) }
            else {
                Chart(samples) { row in
                    if samples.count > 1 {
                        LineMark(x: .value("时间", row.date), y: .value("漏水量", row.value))
                            .foregroundStyle(brand)
                    }
                    PointMark(x: .value("时间", row.date), y: .value("漏水量", row.value))
                        .foregroundStyle(row.abnormal ? issueColor : brand)
                        .annotation(position: .top) {
                            if row.abnormal { Text("异常").font(.caption2).foregroundStyle(issueColor) }
                            else if row.retest { Text("复测").font(.caption2).foregroundStyle(brand) }
                        }
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.hour().minute()) } }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: 173)
                .accessibilityLabel("密封漏水量历史趋势")
            }
        }
    }

    private struct Reading: Identifiable {
        let id: String
        let date: Date
        let value: Double
        let abnormal, retest: Bool
    }

    private var chartSamples: [Reading] {
        var samples: [Reading] = []
        for row in rows {
            if trend != "复测", let date = LocalClock.date(row.measuredAt) {
                samples.append(Reading(id: "i\(row.id)", date: date, value: row.value, abnormal: row.abnormal, retest: false))
            }
            if trend != "巡检", row.status == .archived, let date = LocalClock.date(row.repair?.retestAt), let value = row.repair?.retestValue {
                samples.append(Reading(id: "r\(row.id)", date: date, value: value, abnormal: false, retest: true))
            }
        }
        return samples.sorted { $0.date < $1.date }
    }

    private var workPanel: some View {
        Panel(title: "当前待办") {
            if let record = pending.first {
                StatusPill(status: record.displayStatus)
                Text(record.description).font(.subheadline.weight(.semibold))
                Text(LocalClock.label(record.measuredAt) + " · " + measurement(record.value) + " " + (equipment.point(record.pointId)?.unit ?? ""))
                    .font(.caption).foregroundStyle(.secondary)
                Button("进入缺陷详情") { open(.defect, record.defectId) }.buttonStyle(.glass)
            } else { Text("当前无待处理记录。").foregroundStyle(.secondary) }
        }
    }

    private var historyPreview: some View {
        Panel(title: "最近记录") {
            ForEach(Array(equipment.history.prefix(3))) { row in
                HStack {
                    Text(row.description.isEmpty ? "巡检记录" : row.description).lineLimit(1)
                    Spacer()
                    StatusPill(status: row.displayStatus)
                    if let id = row.defectId { Button("查看") { open(.defect, id) }.buttonStyle(.borderless) }
                }
                Divider()
            }
            Button("查看完整履历") { open(.history, nil) }.buttonStyle(.glass)
        }
    }

    private var componentPanel: some View {
        Panel(title: (point?.component ?? "部件") + "检查卡") {
            if let wear = point?.demoWearMm {
                SealIllustration().frame(height: 67).accessibilityLabel("主轴密封截面示意，青绿色为密封环")
                Text("模拟磨损量 \(measurement(wear)) mm").font(.subheadline.weight(.semibold))
                if let repair = rows.first(where: { $0.status == .archived && $0.repair?.spareCode != nil })?.repair {
                    Text("最近换件：\(repair.spareCode ?? "") × \(repair.quantity ?? 0) 件").font(.caption)
                } else { Text("本案例待登记换件。").font(.caption).foregroundStyle(.secondary) }
            } else { Text("暂无部件检查数据。").foregroundStyle(.secondary) }
        }
    }
}

struct SealIllustration: View {
    var body: some View {
        Canvas { context, size in
            let x = size.width/174, y = size.height/84
            func rect(_ a: Double, _ b: Double, _ w: Double, _ h: Double) -> Path {
                Path(CGRect(x:a*x,y:b*y,width:w*x,height:h*y))
            }
            context.fill(rect(13,20,147,44), with: .color(.blue.opacity(0.12)))
            context.stroke(rect(13,20,147,44), with: .color(.blue.opacity(0.4)))
            context.fill(rect(20,29,132,26), with: .color(Color(nsColor: .windowBackgroundColor)))
            context.fill(rect(7,39,159,7), with: .color(.blue.opacity(0.42)))
            for start in [62.0, 88.0] {
                context.fill(rect(start,22,14,40), with: .color(brand.opacity(0.48)))
                context.stroke(rect(start,22,14,40), with: .color(brand))
            }
        }
    }
}
