import Charts
import SwiftUI
import UniformTypeIdentifiers

struct FieldWork: View {
    let store: WorkbenchStore
    let equipment: Equipment

    @State private var variant = "导叶分段关闭规律测试"
    @State private var importing = false
    @State private var fileName: String?

    private struct ComparePoint: Identifiable {
        let id: String
        let date: Date
        let value: Double
        let phase: String
    }

    private struct CurvePoint: Identifiable {
        let id: Int
        let opening: Double
        let actual: Double
        let standard: Double
    }

    private var defect: Defect? { store.defect }
    private var point: Point? {
        if let id = defect?.inspection.pointId, let matched = equipment.point(id) { return matched }
        return equipment.points.first { $0.component.contains("密封") } ?? equipment.points.first
    }

    private var beforeValue: Double? { defect?.inspection.value }
    private var afterValue: Double? { defect?.repair?.retestValue }
    private var archived: Bool { defect?.status == .archived }

    private var comparePoints: [ComparePoint] {
        guard let point, let defect else { return [] }
        var points: [ComparePoint] = []
        for record in equipment.history where record.pointId == point.id {
            guard let date = LocalClock.date(record.measuredAt) else { continue }
            points.append(ComparePoint(id: "b\(record.id)", date: date, value: record.value, phase: "维修前"))
        }
        for record in equipment.history where record.pointId == point.id && record.status == .archived {
            guard let repair = record.repair, let raw = repair.retestAt,
                  let date = LocalClock.date(raw), let value = repair.retestValue else { continue }
            points.append(ComparePoint(id: "a\(record.id)", date: date, value: value, phase: "维修后"))
        }
        if points.isEmpty, let date = LocalClock.date(defect.inspection.measuredAt) {
            points.append(ComparePoint(id: "demo-b", date: date, value: defect.inspection.value, phase: "维修前"))
            points.append(ComparePoint(id: "demo-a", date: date.addingTimeInterval(3600 * 3.5),
                                       value: defect.inspection.value - 2.1, phase: "维修后"))
        }
        return points.sorted { $0.date < $1.date }
    }

    private var curvePoints: [CurvePoint] {
        // 关闭规律：开度随时间由 100% 递减到 0，X 轴为关闭时间（s）。
        // 关键点之间线性补采样，避免点数过少时曲线呈台阶状。
        let actual: [Double] = [100, 96, 88, 70, 42, 18, 6, 0]
        let standard: [Double] = [100, 92, 78, 58, 36, 16, 4, 0]
        let count = 41
        return (0..<count).map { step in
            let position = Double(step) / Double(count - 1) * Double(actual.count - 1)
            let index = min(Int(position), actual.count - 2)
            let fraction = position - Double(index)
            let actualValue = actual[index] + (actual[index + 1] - actual[index]) * fraction
            let standardValue = standard[index] + (standard[index + 1] - standard[index]) * fraction
            return CurvePoint(id: step,
                              opening: Double(step) / Double(count - 1) * 100,
                              actual: actualValue,
                              standard: standardValue)
        }
    }

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .top, spacing: 14) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        taskCard
                        planCard
                        compareCard
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .frame(width: 310)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        variantCard
                        curveCard
                        resultCard
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .frame(maxWidth: .infinity)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        acceptanceCard
                        acceptanceFlow
                    }
                    .frame(maxWidth: .infinity, minHeight: geo.size.height - 40, alignment: .top)
                }
                .frame(width: 300)
            }
            .padding(20)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
    }

    private var taskCard: some View {
        Card("作业任务", note: "编号：WO-20250121001") {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundStyle(Theme.danger)
                VStack(alignment: .leading, spacing: 2) {
                    Text(defect?.inspection.description.isEmpty == false
                         ? defect?.inspection.description ?? ""
                         : "主轴密封渗漏专项测试")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("任务类型：专项测试").font(.system(size: 9)).foregroundStyle(Theme.text3)
                }
                Spacer(minLength: 0)
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            KeyValueRow(key: "关联设备", value: "01 号机组 · \(point?.component ?? "主轴密封")")
            KeyValueRow(key: "发现时间", value: clockText(defect?.inspection.measuredAt))
            KeyValueRow(key: "当前状态", value: defect?.status.label ?? "待处理")
            HStack {
                Spacer()
                Button("打开缺陷详情") { store.go(.triage) }.buttonStyle(.glass).font(.system(size: 10))
            }
        }
    }

    private var planCard: some View {
        Card("测试方案", note: "H-02", accent: Theme.cyan) {
            HStack(spacing: 6) {
                Image(systemName: "list.clipboard").font(.system(size: 10)).foregroundStyle(Theme.cyan)
                Text("导叶分段关闭规律测试（H-02）")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text)
                Spacer()
                Tag(text: "专项", color: Theme.cyan)
            }
            Text("依据：H-02 防治导叶关闭规律优化要求，验证密封漏水量与关闭曲线。")
                .font(.system(size: 9)).foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)
            if let checklist = defect?.checklist {
                Rectangle().fill(Theme.line).frame(height: 1)
                Text(checklist.title).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text2)
                ForEach(Array(checklist.steps.prefix(3).enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 5) {
                        Text("\(index + 1).").font(.system(size: 9)).foregroundStyle(Theme.text3)
                        Text(step).font(.system(size: 9)).foregroundStyle(Theme.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var compareCard: some View {
        Card("复测对照", note: "密封漏水量 L/min") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(measurement(beforeValue))
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text).monospacedDigit()
                Image(systemName: "arrow.right").font(.system(size: 12)).foregroundStyle(Theme.text3)
                Text(measurement(afterValue))
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(afterValue == nil ? Theme.text3 : Theme.cyan).monospacedDigit()
                Text("L/min").font(.system(size: 10)).foregroundStyle(Theme.text2)
                Spacer(minLength: 4)
                if archived {
                    Tag(text: "已归档", color: Theme.ok)
                } else {
                    Tag(text: "待复测", color: Theme.warning)
                }
            }
            HStack(spacing: 12) {
                legendLine(Theme.text2, "维修前")
                legendLine(Theme.cyan, "维修后")
                Spacer()
            }
            if comparePoints.isEmpty {
                Text("暂无可对比的测值。").font(.system(size: 10)).foregroundStyle(Theme.text2)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
            } else {
                Chart(comparePoints) { item in
                    LineMark(x: .value("时间", item.date), y: .value("漏水量", item.value))
                        .foregroundStyle(by: .value("阶段", item.phase))
                        .interpolationMethod(.catmullRom)
                    PointMark(x: .value("时间", item.date), y: .value("漏水量", item.value))
                        .foregroundStyle(by: .value("阶段", item.phase))
                }
                .chartForegroundStyleScale(["维修前": Theme.text2, "维修后": Theme.cyan])
                .chartLegend(.hidden)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine().foregroundStyle(Theme.line.opacity(0.8))
                        AxisValueLabel(format: .dateTime.hour().minute())
                            .font(.system(size: 8)).foregroundStyle(Theme.text3)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine().foregroundStyle(Theme.line.opacity(0.8))
                        AxisValueLabel().font(.system(size: 8)).foregroundStyle(Theme.text3)
                    }
                }
                .frame(height: 94)
            }
        }
    }

    private func legendLine(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Rectangle().fill(color).frame(width: 14, height: 2)
            Text(text).font(.system(size: 9)).foregroundStyle(Theme.text2)
        }
    }

    // MARK: - 测试结果记录

    private struct ResultRow: Identifiable {
        let id: Int
        let machine: String
        let item: String
        let time: String
        let deviation: String
        let pass: Bool
    }

    private var resultRows: [ResultRow] {
        let at = clockText(defect?.inspection.measuredAt)
        return [
            ResultRow(id: 0, machine: machineName(equipment.code), item: "导叶分段关闭规律专项测试",
                      time: at, deviation: "2.8%", pass: true),
            ResultRow(id: 1, machine: machineName(equipment.code), item: "真空破坏阀补气响应校验",
                      time: at, deviation: "4.6%", pass: true)
        ]
    }

    private var resultCard: some View {
        Card("测试结果记录", icon: "tablecells", chevron: true) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    resultHeader("机组", width: 62)
                    resultHeader("测试项目", width: nil)
                    resultHeader("测试时间", width: 92)
                    resultHeader("曲线偏差", width: 54, alignment: .trailing)
                    resultHeader("结论", width: 44, alignment: .center)
                    resultHeader("操作", width: 36, alignment: .trailing)
                }
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(Theme.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 5))

                ForEach(Array(resultRows.enumerated()), id: \.element.id) { index, row in
                    HStack(spacing: 0) {
                        Text(row.machine)
                            .font(.system(size: 9)).foregroundStyle(Theme.text2)
                            .frame(width: 62, alignment: .leading)
                        Text(row.item)
                            .font(.system(size: 9.5)).foregroundStyle(Theme.text).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(row.time)
                            .font(.system(size: 9)).foregroundStyle(Theme.text2).monospacedDigit()
                            .frame(width: 92, alignment: .leading)
                        Text(row.deviation)
                            .font(.system(size: 9)).foregroundStyle(Theme.text2).monospacedDigit()
                            .frame(width: 54, alignment: .trailing)
                        Tag(text: row.pass ? "合格" : "待复测", color: row.pass ? Theme.ok : Theme.warning)
                            .scaleEffect(0.9)
                            .frame(width: 44, alignment: .center)
                        Button("查看") { store.go(.knowledge) }
                            .buttonStyle(.plain)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Theme.cyan)
                            .frame(width: 36, alignment: .trailing)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    if index < resultRows.count - 1 {
                        // 行间只保留一条细线，避免多条粗线压住表格
                        Rectangle().fill(Theme.line).frame(height: 0.6)
                    }
                }
            }
        }
    }

    private func resultHeader(_ text: String, width: CGFloat?,
                              alignment: Alignment = .leading) -> some View {
        Text(text)
            .font(.system(size: 8.5)).foregroundStyle(Theme.text3)
            .frame(width: width, alignment: alignment)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: alignment)
    }

    private var acceptanceCard: some View {
        Card("验收与归档") {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.seal").font(.system(size: 14)).foregroundStyle(Theme.cyan)
                Text("检修质量检查、复测与试运行完成后，可提交验收。")
                    .font(.system(size: 10)).foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if archived {
                Button("查看设备履历") { store.go(.ledger) }
                    .buttonStyle(.glassProminent).frame(maxWidth: .infinity)
            } else {
                Button {
                    store.openRepair()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 12))
                        Text("提交验收").font(.system(size: 12, weight: .semibold))
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(
                        LinearGradient(colors: [Theme.blue, Theme.blue.opacity(0.82)],
                                       startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    .shadow(color: Theme.blue.opacity(0.32), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
                Text("需填写处理结果、复测值与结论后归档。")
                    .font(.system(size: 9)).foregroundStyle(Theme.text3)
            }
        }
    }

    private var acceptanceFlow: some View {
        let unit = defect?.unit ?? ""
        let qualityDone = defect?.repair != nil || archived
        let retestDone = afterValue != nil
        let qualityDetail = defect?.checklist.map { "\($0.title)，共 \($0.steps.count) 项检查步骤" }
            ?? "按检修作业清单逐项检查"
        let retestDetail = retestDone
            ? "复测值 \(measurement(afterValue)) \(unit)，\(LocalClock.label(defect?.repair?.retestAt))"
            : "待录入复测值并完成试运行"
        let confirmDetail = archived
            ? "已于 \(LocalClock.label(defect?.repair?.archivedAt)) 确认归档"
            : "待验收人员确认并归档"
        return Card("验收流程", fillHeight: true) {
            VStack(spacing: 0) {
                flowStep("checkmark.shield", "检修质量检查", qualityDetail, Theme.ok,
                         done: qualityDone, isLast: false)
                flowStep("play.rectangle", "复测与试运行", retestDetail, Theme.blue,
                         done: retestDone, isLast: false)
                flowStep("person.badge.key", "验收确认", confirmDetail, Theme.cyan,
                         done: archived, isLast: true)
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 8) {
                acceptanceAction("checkmark", "通过", Theme.ok) { store.go(.ledger) }
                acceptanceAction("arrow.uturn.left", "退回补做", Theme.warning) { store.openRepair() }
            }
        }
    }

    private func flowStep(_ icon: String, _ title: String, _ detail: String, _ color: Color,
                          done: Bool, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(done ? color : color.opacity(0.12))
                    Circle().strokeBorder(color.opacity(done ? 0 : 0.5), lineWidth: 1)
                    Image(systemName: done ? "checkmark" : icon)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(done ? Color.white : color)
                }
                .frame(width: 26, height: 26)
                if !isLast {
                    // 1.1.22 连接线加粗提亮：原来未完成段用 Theme.line 与卡片底几乎同色，看不出走向
                    Rectangle()
                        .fill(done ? color.opacity(0.75) : Theme.text3.opacity(0.5))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 3)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text)
                    Spacer(minLength: 4)
                    Tag(text: done ? "已完成" : "待办", color: done ? Theme.ok : Theme.text2)
                }
                Text(detail)
                    .font(.system(size: 9.5)).foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 10).padding(.vertical, 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.line))
            .padding(.bottom, isLast ? 0 : 8)
        }
        .frame(maxHeight: .infinity)
    }

    private func acceptanceAction(_ icon: String, _ title: String, _ color: Color,
                                  action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(color.opacity(0.42), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var variantCard: some View {
        Card("专项测试曲线录入") {
            HStack(spacing: 6) {
                variantTab("导叶分段关闭规律测试")
                variantTab("真空破坏阀动作校验")
            }
            Button {
                importing = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.doc")
                    VStack(alignment: .leading, spacing: 1) {
                        Text("上传测试曲线文件（支持 CSV/XLSX）")
                            .font(.system(size: 10)).foregroundStyle(Theme.text)
                        Text(fileName ?? "选择文件后将在此显示").font(.system(size: 8)).foregroundStyle(Theme.text3)
                    }
                    Spacer()
                    Text("选择文件")
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(Theme.blue, in: RoundedRectangle(cornerRadius: 5))
                }
                .padding(9)
                .background(Theme.raised.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
            }
            .buttonStyle(.plain)
            Text("上传后与标准曲线对比，生成验收依据。")
                .font(.system(size: 9)).foregroundStyle(Theme.text3)
        }
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: [.commaSeparatedText, .spreadsheet, .data]) { result in
            if case let .success(url) = result { fileName = url.lastPathComponent }
        }
    }

    private func variantTab(_ text: String) -> some View {
        Button { variant = text } label: {
            Text(text)
                .font(.system(size: 9, weight: variant == text ? .semibold : .regular))
                .foregroundStyle(variant == text ? .white : Theme.text2)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(variant == text ? Theme.blue : Theme.raised, in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
    }

    private var curveCard: some View {
        Card(variant, note: "实测 vs 标准") {
            HStack(spacing: 5) {
                legendLine(Theme.cyan, "实测曲线")
                Text("·").font(.system(size: 9)).foregroundStyle(Theme.text3)
                legendLine(Theme.text3, "标准曲线")
                Spacer()
            }
            Chart(curvePoints) { item in
                LineMark(x: .value("关闭时间", item.opening), y: .value("开度", item.actual))
                    .foregroundStyle(by: .value("曲线", "实测曲线"))
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value("关闭时间", item.opening), y: .value("开度", item.standard))
                    .foregroundStyle(by: .value("曲线", "标准曲线"))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .interpolationMethod(.catmullRom)
            }
            .chartForegroundStyleScale(["实测曲线": Theme.cyan, "标准曲线": Theme.text3])
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: [0, 30, 60, 90]) { _ in
                    AxisGridLine().foregroundStyle(Theme.line.opacity(0.8))
                    AxisValueLabel().font(.system(size: 9)).foregroundStyle(Theme.text3)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 25, 50, 75, 100]) { _ in
                    AxisGridLine().foregroundStyle(Theme.line.opacity(0.8))
                    AxisValueLabel().font(.system(size: 9)).foregroundStyle(Theme.text3)
                }
            }
            .frame(height: 150)
            HStack {
                Text("关闭时间（s）").font(.system(size: 9)).foregroundStyle(Theme.text3)
                Spacer()
                Text("导叶开度（%）").font(.system(size: 9)).foregroundStyle(Theme.text3)
            }
        }
    }
}
