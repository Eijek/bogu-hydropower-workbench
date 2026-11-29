import Charts
import SwiftUI

struct Monitoring: View {
    @Bindable var store: WorkbenchStore
    let equipment: Equipment

    @State private var pointID: Int?
    @State private var replayMode = "有功趋势"
    @State private var replayPosition = 22.0
    @State private var templates: Set<String> = ["日常养护"]
    @State private var vibrationIndex = 0

    private var point: Point? {
        pointID.flatMap(equipment.point) ?? equipment.points.first { $0.component.contains("密封") } ?? equipment.points.first
    }

    private var readings: [Reading] {
        equipment.history.filter { $0.pointId == point?.id }.compactMap { record in
            guard let date = LocalClock.date(record.measuredAt) else { return nil }
            return Reading(id: record.id, date: date, value: record.value, abnormal: record.abnormal)
        }
    }

    private struct Reading: Identifiable {
        let id: Int
        let date: Date
        let value: Double
        let abnormal: Bool
    }

    private struct ReplaySample: Identifiable {
        let id: Int
        let minute: Double
        let value: Double
    }

    private struct ReplaySeries {
        let values: [Double]
        let domain: ClosedRange<Double>
        let ticks: [Double]
    }

    private var replaySeries: ReplaySeries {
        if replayMode == "导叶开度" {
            return ReplaySeries(values: [78, 76, 72, 64, 58, 52, 49, 53, 60, 66,
                                         71, 74, 77, 80, 74, 69, 63, 59, 62, 68],
                                domain: 40...90, ticks: [40, 55, 70, 90])
        }
        return ReplaySeries(values: [2980, 3040, 3120, 2860, 2600, 2420, 2350, 2480, 2680, 2820,
                                     2920, 2960, 2900, 2790, 2620, 2660, 2810, 2900, 2960, 3010],
                            domain: 2200...3300, ticks: [2200, 2600, 3000, 3300])
    }

    private var abnormalRecord: Inspection? {
        equipment.history.first { $0.abnormal }
    }

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    SectionTabs(items: ["运行监测", "趋势分析", "告警管理", "巡检管理", "设备履历"],
                                selection: $store.monitoringTab)
                        .frame(maxWidth: 520)
                    Spacer()
                    HStack(spacing: 10) {
                        legend(Theme.ok, "正常")
                        legend(Theme.warning, "预警")
                        legend(Theme.danger, "故障")
                    }
                }
                Group {
                    switch store.monitoringTab {
                    case "趋势分析": trendPanel
                    case "告警管理": ScrollView { alarmPanel }
                    case "巡检管理": ScrollView { inspectionPanel }
                    case "设备履历": ScrollView { historyPanel }
                    default: runPanel
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .padding(20)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .background { shortcutLayer }
    }

    /// 1.1.35 趋势分析页「机械振动」五个测点的键位。
    private let vibrationKeys = ["r", "t", "y", "u", "i"]

    /// 仅在趋势分析标签下注册测点快捷键，其余标签不响应。
    @ViewBuilder
    private var shortcutLayer: some View {
        if store.monitoringTab == "趋势分析",
           let trends = store.fieldInspection?.vibration, !trends.isEmpty {
            ForEach(Array(trends.prefix(vibrationKeys.count).enumerated()), id: \.element.id) { index, _ in
                Button("") { selectVibration(index, count: trends.count) }
                    .keyboardShortcut(KeyEquivalent(Character(vibrationKeys[index])), modifiers: [])
                    .opacity(0)
                    .frame(width: 0, height: 0)
            }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(text).font(.system(size: 9)).foregroundStyle(Theme.text3)
        }
    }

    private var runPanel: some View {
        HStack(alignment: .top, spacing: 14) {
            Card("机组模型", fillHeight: true) {
                RotatingModelView(resource: "model-assembly")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ScrollView {
                VStack(spacing: 14) {
                    alarmCard
                    standardsCard
                    replayCard
                    templateCard
                    entryCard
                }
            }
            .frame(width: 330)
        }
        .frame(maxHeight: .infinity)
    }

    private var alarmCard: some View {
        Card("告警详情") {
            alarmRow(icon: "exclamationmark.triangle.fill", color: Theme.warning,
                     title: "热风温度偏高", subtitle: "02 号机组 · 发电机热风", value: "58.2 °C")
            Rectangle().fill(Theme.line).frame(height: 1)
            alarmRow(icon: "exclamationmark.triangle.fill", color: Theme.danger,
                     title: "密封漏水量偏大", subtitle: "01 号机组 · 主轴密封",
                     value: "\(measurement(abnormalRecord?.value ?? 3.2)) L/min")
        }
    }

    private func alarmRow(icon: String, color: Color, title: String, subtitle: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text)
                Text(subtitle).font(.system(size: 9)).foregroundStyle(Theme.text3)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                Text("原始读数").font(.system(size: 9)).foregroundStyle(Theme.text3)
                Text(value).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text).monospacedDigit()
            }
        }
    }

    private var standardsCard: some View {
        Card("测点定值", note: "运行/检修规程 · \(Standards.rows.count) 项") {
            ForEach(Standards.rows) { row in
                HStack(spacing: 6) {
                    Text(row.metric)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(Standards.limitText(row))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(row.id == Standards.row(for: point)?.id ? Theme.cyan : Theme.text)
                        .monospacedDigit()
                }
                .padding(.vertical, 2)
                .help(row.source + (row.note.map { " · " + $0 } ?? ""))
            }
        }
    }

    private var replayCard: some View {
        Card("异常回看", note: "失电前 1 小时") {
            HStack(spacing: 12) {
                replayTab("有功趋势")
                replayTab("导叶开度")
                Spacer()
            }
            replayChart

            HStack(spacing: 8) {
                Image(systemName: "play.fill").font(.system(size: 9)).foregroundStyle(Theme.text2)
                Text("00:00").font(.system(size: 8)).foregroundStyle(Theme.text3).monospacedDigit()
                Slider(value: $replayPosition, in: 0...57)
                    .tint(Theme.blue).controlSize(.mini)
                Text("00:58").font(.system(size: 8)).foregroundStyle(Theme.text3).monospacedDigit()
            }
        }
    }

    private var replayChart: some View {
        let series = replaySeries
        let samples = series.values.enumerated().map {
            ReplaySample(id: $0.offset, minute: Double($0.offset) * 3, value: $0.element)
        }
        return Chart(samples) { sample in
            AreaMark(x: .value("分钟", sample.minute), y: .value(replayMode, sample.value))
                .foregroundStyle(LinearGradient(colors: [Theme.cyan.opacity(0.28), Theme.cyan.opacity(0.02)],
                                                startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("分钟", sample.minute), y: .value(replayMode, sample.value))
                .foregroundStyle(Theme.cyan)
                .interpolationMethod(.catmullRom)
        }
        .chartXScale(domain: 0...57)
        .chartYScale(domain: series.domain)
        .chartXAxis {
            AxisMarks(values: [0, 15, 30, 45, 57]) { value in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel {
                    Text(String(format: "00:%02d", value.as(Int.self) ?? 0))
                        .font(.system(size: 8)).foregroundStyle(Theme.text3)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: series.ticks) { _ in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel().font(.system(size: 8)).foregroundStyle(Theme.text3)
            }
        }
        .frame(height: 100)
    }

    private func replayTab(_ text: String) -> some View {
        Button { replayMode = text } label: {
            Text(text).font(.system(size: 10, weight: replayMode == text ? .semibold : .regular))
                .foregroundStyle(replayMode == text ? Theme.cyan : Theme.text2)
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(replayMode == text ? Theme.cyan : .clear).frame(height: 1.5)
                }
        }
        .buttonStyle(.plain)
    }

    private var templateCard: some View {
        Card("巡检模板") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                ForEach(["日常养护", "定期检修", "专项检查", "叶片复检"], id: \.self) { item in
                    Button {
                        if templates.contains(item) { templates.remove(item) } else { templates.insert(item) }
                    } label: {
                        CheckLine(text: item, checked: templates.contains(item))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var entryCard: some View {
        Card("巡检录入") {
            Button {
                store.openInspection()
            } label: {
                HStack {
                    Image(systemName: "square.and.pencil")
                    Text("新建巡检单")
                    Spacer()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(Theme.blue.opacity(0.85), in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            HStack(alignment: .top, spacing: 8) {
                Text("正常 → 设备履历").font(.system(size: 9)).foregroundStyle(Theme.text3)
                Text("异常 → 缺陷研判").font(.system(size: 9)).foregroundStyle(Theme.text3)
            }
        }
    }

    @ViewBuilder private var trendPanel: some View {
        if let snapshot = store.fieldInspection {
            GeometryReader { geo in
                let usableWidth = max(0, geo.size.width - 28)
                HStack(spacing: 14) {
                    hydraulicCard(snapshot.hydraulic)
                        .frame(width: usableWidth * 3 / 11, height: geo.size.height)
                    vibrationCard(snapshot.vibration)
                        .frame(width: usableWidth * 5 / 11, height: geo.size.height)
                    electricalCard(gauges: snapshot.gauges, auxiliary: snapshot.auxiliary)
                        .frame(width: usableWidth * 3 / 11, height: geo.size.height)
                }
            }
        } else {
            ContentUnavailableView("监测数据尚未就绪", systemImage: "waveform.path.ecg")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func hydraulicCard(_ metrics: [FieldInspectionMetric]) -> some View {
        Card("水力工况", note: "9 项 · 实时", icon: "drop.fill", accent: Theme.cyan, fillHeight: true) {
            HStack {
                Text("监测参数 / 正常范围")
                Spacer()
                Text("实测值 / 时间")
            }
            .font(.system(size: 9))
            .foregroundStyle(Theme.text3)

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(metrics) { metric in
                        liveMetricRow(metric, showsRange: true)
                        if metric.id != metrics.last?.id {
                            Rectangle().fill(Theme.line.opacity(0.72)).frame(height: 1)
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func liveMetricRow(_ metric: FieldInspectionMetric, showsRange: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: metric.abnormal ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: showsRange ? 12 : 11))
                .foregroundStyle(metric.abnormal ? Theme.danger : Theme.ok)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 4) {
                Text(metric.name)
                    .font(.system(size: showsRange ? 11 : 10, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(showsRange ? "(\(metric.rangeText))" : metric.rangeText)
                    .font(.system(size: 8))
                    .foregroundStyle(metric.abnormal ? Theme.danger.opacity(0.85) : Theme.text3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(metric.valueText)
                        .font(.system(size: showsRange ? 14 : 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(metric.abnormal ? Theme.danger : Theme.text)
                        .monospacedDigit()
                    if !metric.unit.isEmpty {
                        Text(metric.unit)
                            .font(.system(size: 8))
                            .foregroundStyle(metric.abnormal ? Theme.danger : Theme.text2)
                    }
                }
                Text(metric.measuredAt)
                    .font(.system(size: 8))
                    .foregroundStyle(Theme.text3)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, showsRange ? 10 : 8)
        .background(metric.abnormal ? Theme.danger.opacity(0.07) : .clear,
                    in: RoundedRectangle(cornerRadius: 6))
        .accessibilityLabel("\(metric.name)，\(metric.valueText) \(metric.unit)，正常范围 \(metric.rangeText)，\(metric.abnormal ? "异常" : "正常")")
    }

    @ViewBuilder private func vibrationCard(_ trends: [VibrationTrend]) -> some View {
        if trends.isEmpty {
            Card("机械振动", icon: "waveform.path.ecg", accent: Theme.cyan, fillHeight: true) {
                ContentUnavailableView("暂无振动测点", systemImage: "waveform.path.ecg")
            }
        } else {
            let index = min(vibrationIndex, trends.count - 1)
            let trend = trends[index]
            Card("机械振动", note: String(format: "%02d / %02d", index + 1, trends.count),
                 icon: "waveform.path.ecg", accent: Theme.cyan, fillHeight: true) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(Array(trends.enumerated()), id: \.element.id) { itemIndex, item in
                            Button {
                                selectVibration(itemIndex, count: trends.count)
                            } label: {
                                Text(item.name)
                                    .font(.system(size: 9, weight: itemIndex == index ? .semibold : .regular))
                                    .foregroundStyle(itemIndex == index ? Theme.cyan : Theme.text2)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 7)
                                    .frame(maxWidth: .infinity)
                                    .background(itemIndex == index ? Theme.cyan.opacity(0.11) : Theme.raised.opacity(0.42),
                                                in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .contentShape(Rectangle())
                        }
                    }
                }
                .frame(height: 32)

                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(trend.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text)
                        Text("近 1 小时 · 5 分钟采样").font(.system(size: 8)).foregroundStyle(Theme.text3)
                    }
                    Spacer()
                    if let latest = trend.samples.last {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(measurement(latest.value))
                                .font(.system(size: 24, weight: .semibold, design: .rounded))
                                .foregroundStyle(latest.value > trend.warning ? Theme.danger : Theme.text)
                                .monospacedDigit()
                            Text(trend.unit).font(.system(size: 10)).foregroundStyle(Theme.text2)
                        }
                    }
                }

                MechanicalVibrationChart(trend: trend)
                    .id(trend.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .gesture(
                        DragGesture(minimumDistance: 30).onEnded { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            if value.translation.width < -45 {
                                selectVibration(index + 1, count: trends.count)
                            } else if value.translation.width > 45 {
                                selectVibration(index - 1, count: trends.count)
                            }
                        }
                    )

                HStack {
                    vibrationArrow("chevron.left", index: index - 1, count: trends.count)
                    Spacer()
                    HStack(spacing: 5) {
                        ForEach(Array(trends.enumerated()), id: \.element.id) { dotIndex, _ in
                            Circle()
                                .fill(dotIndex == index ? Theme.cyan : Theme.text3.opacity(0.45))
                                .frame(width: dotIndex == index ? 14 : 5, height: 5)
                        }
                    }
                    Spacer()
                    vibrationArrow("chevron.right", index: index + 1, count: trends.count)
                }
                .frame(height: 24)
            }
        }
    }

    private func selectVibration(_ index: Int, count: Int) {
        let target = min(max(index, 0), count - 1)
        guard target != vibrationIndex else { return }
        withAnimation(.easeInOut(duration: 0.22)) { vibrationIndex = target }
    }

    private func vibrationArrow(_ icon: String, index: Int, count: Int) -> some View {
        Button {
            selectVibration(index, count: count)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.text2)
                .frame(width: 28, height: 24)
                .background(Theme.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(index < 0 || index >= count)
        .opacity(index < 0 || index >= count ? 0.3 : 1)
    }

    private func electricalCard(gauges: [FieldInspectionMetric], auxiliary: [FieldInspectionMetric]) -> some View {
        Card("电气辅机", note: "实时电气参数", icon: "bolt.fill", accent: Theme.ok, fillHeight: true) {
            HStack(spacing: 5) {
                ForEach(gauges) { metric in
                    gaugeView(metric)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)

            Rectangle().fill(Theme.line).frame(height: 1)
            HStack {
                Text("辅机参数").font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text2)
                Spacer()
                Text("\(auxiliary.count) 项").font(.system(size: 8)).foregroundStyle(Theme.text3)
            }

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(auxiliary) { metric in
                        liveMetricRow(metric, showsRange: false)
                        if metric.id != auxiliary.last?.id {
                            Rectangle().fill(Theme.line.opacity(0.72)).frame(height: 1)
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func gaugeView(_ metric: FieldInspectionMetric) -> some View {
        let maximum = metric.scaleMax ?? 1
        let progress = min(max((metric.value ?? 0) / maximum, 0), 1)
        return VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Theme.line.opacity(0.9), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(metric.abnormal ? Theme.danger : Theme.cyan,
                            style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: (metric.abnormal ? Theme.danger : Theme.cyan).opacity(0.35), radius: 4)
                VStack(spacing: 2) {
                    Text(metric.valueText)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(metric.abnormal ? Theme.danger : Theme.text)
                        .monospacedDigit()
                    Text(metric.unit).font(.system(size: 8)).foregroundStyle(Theme.text2)
                }
            }
            .frame(width: 76, height: 76)
            Text(metric.name)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.text2)
                .lineLimit(1)
            HStack(spacing: 3) {
                Circle().fill(metric.abnormal ? Theme.danger : Theme.ok).frame(width: 4, height: 4)
                Text(metric.abnormal ? "超限" : "正常")
                    .font(.system(size: 8))
                    .foregroundStyle(metric.abnormal ? Theme.danger : Theme.ok)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var alarmPanel: some View {
        Card("告警管理", note: "异常巡检自动生成") {
            let rows = equipment.history.filter { $0.abnormal }
            if rows.isEmpty {
                Text("暂无异常告警。").font(.system(size: 11)).foregroundStyle(Theme.text2)
                    .frame(maxWidth: .infinity).padding(.vertical, 40)
            } else {
                ForEach(rows) { row in
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11)).foregroundStyle(Theme.danger)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.description.isEmpty ? "异常巡检" : row.description)
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text)
                            Text("\(equipment.point(row.pointId)?.component ?? "—") · \(clockText(row.measuredAt))")
                                .font(.system(size: 9)).foregroundStyle(Theme.text3)
                        }
                        Spacer()
                        Text("\(measurement(row.value)) \(equipment.point(row.pointId)?.unit ?? "")")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.warning).monospacedDigit()
                        StatusPill(status: row.displayStatus)
                        Button("处理") {
                            guard let id = row.defectId else { return }
                            Task {
                                await store.selectDefect(id)
                                store.go(.triage)
                            }
                        }
                        .buttonStyle(.glass)
                        .font(.system(size: 10))
                    }
                    .padding(.vertical, 7)
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
            }
        }
    }

    private var inspectionPanel: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 14) {
                templateCard
                entryCard
            }
            .frame(width: 300)
            Card("最近巡检记录", note: "\(equipment.history.count) 条") {
                ForEach(equipment.history.prefix(8)) { row in
                    HStack {
                        Text(clockText(row.measuredAt)).font(.system(size: 10)).foregroundStyle(Theme.text2).monospacedDigit()
                        Text(equipment.point(row.pointId)?.component ?? "—")
                            .font(.system(size: 10)).foregroundStyle(Theme.text)
                        Spacer()
                        Text("\(measurement(row.value)) \(equipment.point(row.pointId)?.unit ?? "")")
                            .font(.system(size: 10)).foregroundStyle(Theme.text2).monospacedDigit()
                        StatusPill(status: row.displayStatus)
                    }
                    .padding(.vertical, 6)
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
            }
        }
    }

    private var historyPanel: some View {
        Card("设备履历", note: "与台账共用同一数据") {
            ForEach(equipment.history.prefix(10)) { row in
                HStack {
                    Text(clockText(row.measuredAt)).font(.system(size: 10)).foregroundStyle(Theme.text2).monospacedDigit()
                    Text(equipment.point(row.pointId)?.component ?? "—").font(.system(size: 10)).foregroundStyle(Theme.text)
                    Text(row.repair?.result ?? (row.description.isEmpty ? "例行巡检" : row.description))
                        .font(.system(size: 10)).foregroundStyle(Theme.text2).lineLimit(1)
                    Spacer()
                    StatusPill(status: row.displayStatus)
                }
                .padding(.vertical, 6)
                Rectangle().fill(Theme.line).frame(height: 1)
            }
            HStack {
                Spacer()
                Button("打开完整台账") { store.go(.ledger) }.buttonStyle(.glass)
            }
        }
    }
}

private struct MechanicalVibrationChart: View {
    let trend: VibrationTrend
    @State private var selectedIndex: Int?

    private let leftInset: CGFloat = 42
    private let rightInset: CGFloat = 12
    private let topInset: CGFloat = 18
    private let bottomInset: CGFloat = 10

    private var yDomain: ClosedRange<Double> {
        let values = trend.samples.map(\.value) + [trend.warning]
        let lower = values.min() ?? 0
        let upper = values.max() ?? 1
        let padding = max((upper - lower) * 0.18, (abs(upper) + 1) * 0.04)
        return max(0, lower - padding)...(upper + padding)
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                Canvas { context, size in
                    let samples = trend.samples
                    guard samples.count > 1 else { return }
                    let domain = yDomain
                    let plotWidth = max(1, size.width - leftInset - rightInset)
                    let plotHeight = max(1, size.height - topInset - bottomInset)

                    func point(_ index: Int) -> CGPoint {
                        let x = leftInset + CGFloat(index) / CGFloat(samples.count - 1) * plotWidth
                        let ratio = (samples[index].value - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
                        let y = topInset + (1 - CGFloat(ratio)) * plotHeight
                        return CGPoint(x: x, y: y)
                    }

                    for step in 0...3 {
                        let value = domain.lowerBound + (domain.upperBound - domain.lowerBound) * Double(step) / 3
                        let ratio = (value - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
                        let y = topInset + (1 - CGFloat(ratio)) * plotHeight
                        var grid = Path()
                        grid.move(to: CGPoint(x: leftInset, y: y))
                        grid.addLine(to: CGPoint(x: size.width - rightInset, y: y))
                        context.stroke(grid, with: .color(Theme.line.opacity(0.72)), lineWidth: 0.6)
                        context.draw(
                            Text(axisText(value)).font(.system(size: 8)).foregroundColor(Theme.text3),
                            at: CGPoint(x: leftInset - 8, y: y), anchor: .trailing)
                    }

                    for step in 0...4 {
                        let x = leftInset + CGFloat(step) / 4 * plotWidth
                        var grid = Path()
                        grid.move(to: CGPoint(x: x, y: topInset))
                        grid.addLine(to: CGPoint(x: x, y: topInset + plotHeight))
                        context.stroke(grid, with: .color(Theme.line.opacity(0.28)), lineWidth: 0.5)
                    }

                    let warningRatio = (trend.warning - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
                    let warningY = topInset + (1 - CGFloat(warningRatio)) * plotHeight
                    var warning = Path()
                    warning.move(to: CGPoint(x: leftInset, y: warningY))
                    warning.addLine(to: CGPoint(x: size.width - rightInset, y: warningY))
                    context.stroke(warning, with: .color(Theme.danger),
                                   style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    context.draw(
                        Text("警戒线 \(measurement(trend.warning))")
                            .font(.system(size: 8, weight: .medium)).foregroundColor(Theme.danger),
                        at: CGPoint(x: size.width - rightInset, y: max(9, warningY - 9)), anchor: .trailing)

                    var area = Path()
                    let first = point(0)
                    area.move(to: CGPoint(x: first.x, y: topInset + plotHeight))
                    area.addLine(to: first)
                    for index in samples.indices.dropFirst() { area.addLine(to: point(index)) }
                    let last = point(samples.count - 1)
                    area.addLine(to: CGPoint(x: last.x, y: topInset + plotHeight))
                    area.closeSubpath()
                    context.fill(area, with: .linearGradient(
                        Gradient(colors: [Theme.cyan.opacity(0.24), Theme.cyan.opacity(0.015)]),
                        startPoint: CGPoint(x: 0, y: topInset),
                        endPoint: CGPoint(x: 0, y: topInset + plotHeight)))

                    var line = Path()
                    line.addLines(samples.indices.map(point))
                    context.stroke(line, with: .color(Theme.cyan),
                                   style: StrokeStyle(lineWidth: 2, lineJoin: .round))

                    if let selectedIndex {
                        let selected = point(selectedIndex)
                        var guide = Path()
                        guide.move(to: CGPoint(x: selected.x, y: topInset))
                        guide.addLine(to: CGPoint(x: selected.x, y: topInset + plotHeight))
                        context.stroke(guide, with: .color(Theme.text2.opacity(0.55)),
                                       style: StrokeStyle(lineWidth: 0.8, dash: [3, 4]))
                    }

                    for index in samples.indices {
                        let sample = samples[index]
                        let color = sample.value > trend.warning ? Theme.danger : Theme.cyan
                        let center = point(index)
                        context.fill(Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)),
                                     with: .color(color))
                        if selectedIndex == index {
                            context.fill(Path(ellipseIn: CGRect(x: center.x - 2, y: center.y - 2, width: 4, height: 4)),
                                         with: .color(Theme.text))
                            context.stroke(Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12)),
                                           with: .color(color.opacity(0.75)), lineWidth: 1.5)
                        }
                    }
                }
                .frame(height: max(1, geo.size.height - 42))
                .background(Theme.page.opacity(0.42), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line.opacity(0.65), lineWidth: 0.7))
                .contentShape(Rectangle())
                .onTapGesture { location in selectPoint(at: location, width: geo.size.width) }

                timeLabels
                    .frame(height: 16)
                selectedReadout
                    .frame(height: 26)
            }
        }
        .onChange(of: trend.id) { _, _ in selectedIndex = nil }
    }

    private var timeLabels: some View {
        let last = trend.samples.count - 1
        let indices = [0, last / 4, last / 2, last * 3 / 4, last]
        return HStack(spacing: 0) {
            ForEach(Array(indices.enumerated()), id: \.offset) { position, index in
                if position > 0 { Spacer() }
                Text(trend.samples[index].time)
                    .font(.system(size: 8))
                    .foregroundStyle(Theme.text3)
                    .monospacedDigit()
            }
        }
        .padding(.leading, leftInset)
        .padding(.trailing, rightInset)
    }

    private var selectedReadout: some View {
        let index = min(selectedIndex ?? trend.samples.count - 1, trend.samples.count - 1)
        let sample = trend.samples[index]
        let abnormal = sample.value > trend.warning
        return HStack(spacing: 7) {
            Circle().fill(abnormal ? Theme.danger : Theme.ok).frame(width: 5, height: 5)
            Text(selectedIndex == nil ? "最新测值" : "选中测值")
                .foregroundStyle(Theme.text3)
            Text(sample.time)
                .foregroundStyle(Theme.text2)
                .monospacedDigit()
            Text("\(measurement(sample.value)) \(trend.unit)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(abnormal ? Theme.danger : Theme.cyan)
                .monospacedDigit()
            Spacer()
            Text("点击数据点查看详情")
                .foregroundStyle(Theme.text3)
        }
        .font(.system(size: 9))
        .padding(.horizontal, 4)
    }

    private func selectPoint(at location: CGPoint, width: CGFloat) {
        let plotWidth = max(1, width - leftInset - rightInset)
        let ratio = (location.x - leftInset) / plotWidth
        let nearest = Int((ratio * CGFloat(trend.samples.count - 1)).rounded())
        selectedIndex = min(max(nearest, 0), trend.samples.count - 1)
    }

    private func axisText(_ value: Double) -> String {
        trend.unit == "mm" ? String(format: "%.2f", value) : String(format: "%.0f", value)
    }
}
