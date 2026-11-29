import Charts
import SwiftUI

private struct Sample: Identifiable { let id: Int; let hour: Double; let value: Double }

struct Dashboard: View {
    let store: WorkbenchStore
    let equipment: Equipment
    /// 1.1.12 首页入场：为 true 时卡片滑入到位，由 WorkbenchView 的入场编排驱动。
    var reveal: Bool = true
    /// 首次出现时回调，交给 WorkbenchView 启动水球、弧形扫出和卡片时序。
    var onEnter: () -> Void = {}
    @State private var scheduleDay: Int? = 20

    private var defect: Defect? { store.defect }
    private var pending: [Inspection] { equipment.history.filter { $0.status == .pending || $0.status == .inProgress } }
    private var sealPoint: Point? {
        equipment.points.first { $0.component.contains("密封") } ?? equipment.points.first
    }

    private var powerSamples: [Sample] {
        let values: [Double] = [2860, 2920, 3040, 2980, 3120, 3080, 3260, 3180, 3340, 3290,
                                3200, 3240, 3300, 3250, 3120, 3080, 3140, 3200, 3260, 3220,
                                3180, 3150, 3220, 3280]
        return values.enumerated().map { Sample(id: $0.offset, hour: Double($0.offset), value: $0.element) }
    }

    var body: some View {
        GeometryReader { geo in
            // 不再用 512 的硬下限：窗口偏矮时按实际可用高度收缩，保证整页落在可视区内
            let height = max(360, geo.size.height - 40)
            let leftWidth = max(280, geo.size.width * 0.25)
            let rightWidth = max(280, geo.size.width * 0.23)
            HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 14) {
                        alertsCard.cardEntrance(reveal, order: 0, fromLeft: true)
                        ratingCard.cardEntrance(reveal, order: 1, fromLeft: true)
                        paramsCard.cardEntrance(reveal, order: 2, fromLeft: true)
                        powerCard.cardEntrance(reveal, order: 3, fromLeft: true)
                            .frame(minHeight: 108, maxHeight: .infinity)
                    }
                    .frame(width: leftWidth)
                    .frame(height: height, alignment: .top)

                    VStack {
                        unitCard
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: height)

                    VStack(spacing: 14) {
                        statusCard.cardEntrance(reveal, order: 0, fromLeft: false)
                        scheduleCard.cardEntrance(reveal, order: 1, fromLeft: false)
                        assistantCard.cardEntrance(reveal, order: 2, fromLeft: false)
                        Spacer(minLength: 0)
                    }
                    .frame(width: rightWidth)
                    .frame(height: height, alignment: .top)
                }
                .padding(20)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .onAppear(perform: onEnter)
    }

    private var alertsCard: some View {
        Card("告警总览", note: "近24小时", action: { store.go(.triage) }) {
            HStack(spacing: 0) {
                alertCount(dot: Theme.danger, label: "高危", count: pending.isEmpty ? 0 : 1)
                alertCount(dot: Theme.warning, label: "中危", count: 0)
                alertCount(dot: Theme.cyan, label: "低危", count: 12)
            }
        }
    }

    private func alertCount(dot: Color, label: String, count: Int) -> some View {
        Button {
            store.go(.triage)
        } label: {
            VStack(spacing: 7) {
                HStack(spacing: 5) {
                    Circle().fill(dot).frame(width: 5, height: 5)
                    Text(label).font(.system(size: 10)).foregroundStyle(Theme.text2)
                }
                Text("\(count)")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text).monospacedDigit()
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var ratingCard: some View {
        Card("当前工况安全评级", action: { store.go(.triage) }) {
            HStack(spacing: 6) {
                Circle().fill(Theme.warning).frame(width: 6, height: 6)
                Text("中等风险").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.warning)
                Text("· 处于涡带高发区")
                    .font(.system(size: 11)).foregroundStyle(Theme.text)
                Spacer(minLength: 4)
                Button("查看研判") { store.go(.triage) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.cyan)
            }
            Text("当前有功 3 200 kW、导叶开度 78%，负荷偏低易进入涡带区，请及时调整导叶开度！")
                .font(.system(size: 10)).foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var paramsCard: some View {
        Card("运行参数", note: "01 号机组") {
            HStack {
                RingMetric(label: "电流", value: "310", unit: "A", progress: 0.52, size: 58)
                Spacer()
                RingMetric(label: "功率因数", value: "0.98", unit: "", progress: 0.98,
                           color: Theme.blue, size: 58)
                Spacer()
                RingMetric(label: "导叶开度", value: "78", unit: "%", progress: 0.78,
                           color: Theme.ok, size: 58)
            }
            Rectangle().fill(Theme.line.opacity(0.8)).frame(height: 0.5)
            HStack {
                Text("振动").font(.system(size: 10)).foregroundStyle(Theme.text2)
                Text("2.8 mm/s").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text).monospacedDigit()
                Spacer()
                Text("轴承温度趋势").font(.system(size: 10)).foregroundStyle(Theme.text2)
                Text("-0.6 °C / 24h").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ok).monospacedDigit()
            }
        }
    }

    private var powerCard: some View {
        Card("有功趋势", note: "有功（kW）· 近24小时", fillHeight: true) {
            PowerChart(samples: powerSamples)
        }
    }

    // 水球由 WorkbenchView 的全局背景绘制，这里只占住中列位置
    private var unitCard: some View {
        Color.clear.allowsHitTesting(false)
    }

    /// 首页水球的边长与中心（相对整个窗口），需与 body 的布局保持一致
    static func ballGeometry(in size: CGSize, topInset: CGFloat) -> (side: CGFloat, center: CGPoint) {
        let height = max(360, size.height - topInset - 40)
        let leftWidth = max(280, size.width * 0.25)
        let rightWidth = max(280, size.width * 0.23)
        let midWidth = max(1, size.width - 40 - 28 - leftWidth - rightWidth)
        return (max(1, min(midWidth, height)),
                CGPoint(x: 20 + leftWidth + 14 + midWidth / 2, y: topInset + 20 + height / 2))
    }

    private var statusCard: some View {
        Card("机组状态") {
            HStack(spacing: 6) {
                Circle().fill(Theme.ok).frame(width: 7, height: 7)
                Text("运行中").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.ok)
                Spacer()
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            KeyValueRow(key: "运行时长", value: "12天08小时")
            KeyValueRow(key: "累计发电量", value: "312.4 GWh")
            KeyValueRow(key: "可用率", value: "99.6 %")
        }
    }

    private var scheduleCard: some View {
        Card("检修排程", action: { store.go(.scheduling) }) {
            MiniCalendar(selection: $scheduleDay)
            HStack {
                Text("已选 \(Calendar.current.component(.month, from: Date())) 月 \(scheduleDay ?? 20) 日")
                    .font(.system(size: 9)).foregroundStyle(Theme.cyan)
                Spacer()
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            Button {
                store.go(.scheduling)
            } label: {
                HStack(spacing: 6) {
                    Circle().fill(Theme.blue).frame(width: 5, height: 5)
                    Text(defect?.plan?.plannedStart == nil ? "主轴承检查与状态评估" : "主轴密封检修与复测")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(Theme.text3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("进入检修排程与派工")
            Text(planWindow).font(.system(size: 9)).foregroundStyle(Theme.text2).monospacedDigit()
        }
    }

    private var planWindow: String {
        if let plan = defect?.plan, let start = plan.plannedStart, let end = plan.plannedEnd {
            return "\(clockText(start)) – \(clockText(end))"
        }
        return "01-20 08:00 – 01-22 16:00"
    }

    private var assistantCard: some View {
        Card("运维助手", action: { store.go(.triage) }) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "sparkles").font(.system(size: 13)).foregroundStyle(Theme.cyan)
                Text("基于运行数据与历史案例，评估设备健康状态并推荐运维方案。")
                    .font(.system(size: 10)).foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("查看研判") { store.go(.triage) }
                    .buttonStyle(.glassProminent)
                    .font(.system(size: 10))
            }
        }
    }
}

private struct PowerChart: View {
    let samples: [Sample]
    private let yMin = 2800.0
    private let yMax = 3400.0
    private let leftInset: CGFloat = 30

    var body: some View {
        GeometryReader { geo in
            let labelHeight: CGFloat = 14
            VStack(spacing: 0) {
                Canvas { context, size in
                    guard samples.count > 1 else { return }
                    let plotW = max(1, size.width - leftInset)
                    let plotH = max(1, size.height - 2)
                    func point(_ index: Int, _ value: Double) -> CGPoint {
                        let x = leftInset + CGFloat(samples[index].hour / 23) * plotW
                        let y = 1 + (1 - CGFloat((value - yMin) / (yMax - yMin))) * (plotH - 2)
                        return CGPoint(x: x, y: y)
                    }
                    for value in stride(from: 2900.0, through: 3300.0, by: 100.0) {
                        let y = 1 + (1 - CGFloat((value - yMin) / (yMax - yMin))) * (plotH - 2)
                        var grid = Path()
                        grid.move(to: CGPoint(x: leftInset, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(grid, with: .color(Theme.line.opacity(0.55)), lineWidth: 0.5)
                        context.draw(Text(String(format: "%.0f", value))
                            .font(.system(size: 8))
                            .foregroundColor(Theme.text3),
                            at: CGPoint(x: leftInset - 14, y: min(max(y, 7), plotH - 7)))
                    }
                    var area = Path()
                    let first = point(0, samples[0].value)
                    area.move(to: CGPoint(x: first.x, y: size.height))
                    for index in samples.indices {
                        area.addLine(to: point(index, samples[index].value))
                    }
                    if let last = samples.last {
                        area.addLine(to: CGPoint(x: point(samples.count - 1, last.value).x, y: size.height))
                    }
                    area.closeSubpath()
                    context.fill(area, with: .linearGradient(
                        Gradient(colors: [Theme.cyan.opacity(0.35), Theme.cyan.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: 0, y: size.height)))
                    var line = Path()
                    line.addLines(samples.indices.map { point($0, samples[$0].value) })
                    context.stroke(line, with: .color(Theme.cyan),
                                   style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
                .frame(height: max(1, geo.size.height - labelHeight))

                HStack(spacing: 0) {
                    Text("00:00")
                    Spacer()
                    Text("06:00")
                    Spacer()
                    Text("12:00")
                    Spacer()
                    Text("18:00")
                }
                .font(.system(size: 9))
                .foregroundStyle(Theme.text3)
                .padding(.leading, leftInset)
                .frame(height: labelHeight)
            }
        }
    }
}

/// 1.1.12 首页卡片入场：按列内顺序延迟，左列从左侧、右列从右侧滑入。
private struct CardEntrance: ViewModifier {
    var reveal: Bool
    var order: Int
    var fromLeft: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(reveal ? 1 : 0)
            .offset(x: reveal || reduceMotion ? 0 : (fromLeft ? -56 : 56))
            .animation(reduceMotion ? nil
                       : .spring(duration: 0.55, bounce: 0.2).delay(Double(order) * 0.07),
                       value: reveal)
    }
}

private extension View {
    func cardEntrance(_ reveal: Bool, order: Int, fromLeft: Bool) -> some View {
        modifier(CardEntrance(reveal: reveal, order: order, fromLeft: fromLeft))
    }
}
