import SwiftUI

struct Scheduling: View {
    let store: WorkbenchStore
    let equipment: Equipment

    @State private var prepared = true
    @State private var arranged = true
    @State private var demoReady = true
    @State private var windowDay = 23

    private var defect: Defect? { store.defect }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 14) {
                        priorityCard
                        preparationCard
                        Spacer(minLength: 0)
                    }
                    .frame(width: 300)

                    modelCard
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    VStack(spacing: 14) {
                        windowCard
                        previewCard
                        Spacer(minLength: 0)
                    }
                    .frame(width: 340)
                }
                .frame(maxHeight: .infinity)

                dispatchCard
            }
            .padding(20)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
    }

    // MARK: - 计划与优先级

    private var priorityCard: some View {
        Card("计划与优先级", icon: "calendar", chevron: true) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Theme.line, lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: 0.72)
                        .stroke(AngularGradient(colors: [Theme.blue, Theme.cyan, Theme.blue],
                                                center: .center),
                                style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 1) {
                        Text("12").font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.text).monospacedDigit()
                        Text("待检修缺陷").font(.system(size: 8)).foregroundStyle(Theme.text2)
                    }
                }
                .frame(width: 96, height: 96)

                VStack(spacing: 9) {
                    badgeTile("square.stack.3d.up", "高优先级", "3", Theme.cyan)
                    badgeTile("shippingbox", "备件待到货", "2", Theme.blue)
                }
            }
        }
    }

    private func badgeTile(_ icon: String, _ label: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(color)
            Text(label).font(.system(size: 10)).foregroundStyle(Theme.text2).lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                .monospacedDigit()
        }
        .padding(.horizontal, 9).padding(.vertical, 8)
        .background(Theme.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.line))
    }

    private var preparationCard: some View {
        Card("作业准备", icon: "square.3.layers.3d", chevron: true) {
            VStack(alignment: .leading, spacing: 12) {
                Button { prepared.toggle() } label: {
                    CheckLine(text: "绑定检查清单、作业安排和注意事项", checked: prepared)
                }
                .buttonStyle(.plain)
                Button { arranged.toggle() } label: {
                    CheckLine(text: "进入「现场维修与复测」", checked: arranged)
                }
                .buttonStyle(.plain)
                Button { demoReady.toggle() } label: {
                    CheckLine(text: "单机检查清单和作业安排", checked: demoReady)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 3D 模型

    private var modelCard: some View {
        Card(fillHeight: true) {
            HStack(spacing: 6) {
                Tag(text: machineName(equipment.code), color: Theme.cyan)
                Tag(text: "主轴密封检修", color: Theme.blue)
                Spacer(minLength: 4)
                Text("模型自动旋转").font(.system(size: 9)).foregroundStyle(Theme.text3)
            }
            RotatingModelView(resource: "model-assembly", secondsPerRotation: 30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 30)
                .background(
                    RadialGradient(colors: [Theme.blue.opacity(0.12), .clear],
                                   center: .center, startRadius: 20, endRadius: 280)
                )
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("01 号机组 · 主轴密封检修")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text)
                    Text(windowText)
                        .font(.system(size: 10)).foregroundStyle(Theme.text3).monospacedDigit()
                }
                Spacer(minLength: 4)
                Button("调整计划") { store.openRepair() }
                    .buttonStyle(.glass)
                    .font(.system(size: 10))
            }
        }
    }

    // MARK: - 检修窗口

    private var days: [Int] { Array(20...26) }

    private struct MachineTask {
        let machine: String
        let title: String
        let start: Int
        let span: Int
        let color: Color
    }

    private let machineTasks: [MachineTask] = [
        MachineTask(machine: "01 号机组", title: "检修窗口", start: 1, span: 3, color: Theme.blue),
        MachineTask(machine: "02 号机组", title: "电压支撑任务", start: 1, span: 2, color: Theme.blue),
        MachineTask(machine: "03 号机组", title: "计划检修", start: 3, span: 2, color: Theme.blue)
    ]

    private var windowCard: some View {
        Card("检修窗口", icon: "calendar", chevron: true) {
            HStack(spacing: 8) {
                Button { windowDay = max(20, windowDay - 7) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 9, weight: .semibold))
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.text2)
                Spacer()
                Text("2025年01月")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text)
                Spacer()
                Button { windowDay = min(26, windowDay + 7) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.text2)
            }

            HStack(spacing: 4) {
                ForEach(days, id: \.self) { day in
                    Button { windowDay = day } label: {
                        Text("\(day)")
                            .font(.system(size: 10, weight: windowDay == day ? .semibold : .regular))
                            .foregroundStyle(windowDay == day ? .white : Theme.text2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 24)
                            .background(windowDay == day ? Theme.blue : Theme.raised.opacity(0.55),
                                        in: RoundedRectangle(cornerRadius: 5))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 10) {
                ForEach(machineTasks, id: \.machine) { task in
                    HStack(spacing: 8) {
                        Text(task.machine)
                            .font(.system(size: 9)).foregroundStyle(Theme.text2)
                            .frame(width: 56, alignment: .leading)
                        GeometryReader { row in
                            let gap: CGFloat = 4
                            let column = (row.size.width - gap * 6) / 7
                            let width = column * CGFloat(task.span) + gap * CGFloat(task.span - 1)
                            let offset = CGFloat(task.start) * (column + gap)
                            Text(task.title)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .frame(width: width, height: 21)
                                .background(task.color, in: RoundedRectangle(cornerRadius: 4))
                                .offset(x: offset)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(height: 21)
                    }
                }
            }
        }
    }

    // MARK: - 缺陷与排程预览

    private struct PreviewItem: Identifiable {
        let id: String
        let issue: String
        let part: String
        let priority: String
        let high: Bool
        let arrival: String
    }

    private let previewItems: [PreviewItem] = [
        PreviewItem(id: "#001", issue: "轴承温度偏高", part: "主轴承", priority: "高", high: true, arrival: "01-22"),
        PreviewItem(id: "#002", issue: "叶片轻微气蚀", part: "转轮", priority: "中", high: false, arrival: "01-25"),
        PreviewItem(id: "#003", issue: "密封渗漏", part: "密封装置", priority: "中", high: false, arrival: "01-26")
    ]

    private var previewCard: some View {
        Card("缺陷与排程预览", icon: "list.clipboard", chevron: true) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    previewHeader("序号", width: 40)
                    previewHeader("缺陷 / 问题", width: nil)
                    previewHeader("涉及部件", width: 62)
                    previewHeader("优先级", width: 42)
                    previewHeader("到货时间", width: 52, alignment: .trailing)
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(Theme.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))

                ForEach(Array(previewItems.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: 0) {
                        Text(item.id)
                            .font(.system(size: 9)).foregroundStyle(Theme.text3).monospacedDigit()
                            .frame(width: 40, alignment: .leading)
                        Text(item.issue)
                            .font(.system(size: 9.5)).foregroundStyle(Theme.text).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(item.part)
                            .font(.system(size: 9)).foregroundStyle(Theme.text2).lineLimit(1)
                            .frame(width: 62, alignment: .leading)
                        priorityBadge(item)
                            .frame(width: 42, alignment: .leading)
                        Text(item.arrival)
                            .font(.system(size: 9)).foregroundStyle(Theme.text2).monospacedDigit()
                            .frame(width: 52, alignment: .trailing)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    if index < previewItems.count - 1 {
                        // Figma 中表格行间只有一条极细的浅色分隔线
                        Rectangle().fill(Theme.line.opacity(0.75)).frame(height: 0.5)
                    }
                }
            }

            HStack {
                Text("按优先级与到货时间排序").font(.system(size: 8.5)).foregroundStyle(Theme.text3)
                Spacer()
                Button("查看研判") { store.go(.triage) }.buttonStyle(.glass).font(.system(size: 9))
            }
        }
    }

    private func previewHeader(_ text: String, width: CGFloat?,
                               alignment: Alignment = .leading) -> some View {
        Text(text)
            .font(.system(size: 8.5)).foregroundStyle(Theme.text2)
            .frame(width: width, alignment: alignment)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: alignment)
    }

    private func priorityBadge(_ item: PreviewItem) -> some View {
        let color = item.high ? Theme.danger : Theme.warning
        return Text(item.priority)
            .font(.system(size: 8.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(color.opacity(0.16), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.3), lineWidth: 0.6))
    }

    // MARK: - 检修派工流程

    private struct DispatchStep {
        let icon: String
        let title: String
        let target: Destination?
        let done: Bool
    }

    private let dispatchSteps: [DispatchStep] = [
        DispatchStep(icon: "doc.text", title: "计划制定", target: .triage, done: true),
        DispatchStep(icon: "square.stack.3d.up", title: "资源评估", target: .spares, done: true),
        DispatchStep(icon: "calendar", title: "排程安排", target: nil, done: true),
        DispatchStep(icon: "person.2", title: "派工作业", target: .field, done: false),
        DispatchStep(icon: "checkmark.seal", title: "验收复测", target: .field, done: false)
    ]

    private var dispatchCard: some View {
        Card("检修派工流程", icon: "person.3.fill", chevron: true) {
            HStack(spacing: 8) {
                ForEach(Array(dispatchSteps.enumerated()), id: \.offset) { index, step in
                    Button {
                        if let target = step.target { store.go(target) }
                    } label: {
                        VStack(spacing: 9) {
                            Image(systemName: step.icon)
                                .font(.system(size: 19, weight: .regular))
                                .foregroundStyle(step.done ? Theme.cyan : Theme.text2)
                            Text(step.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.text)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 78)
                        .background(Theme.raised.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < dispatchSteps.count - 1 {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.text3)
                            .frame(width: 22)
                    }
                }
            }
        }
    }

    private var windowText: String {
        if let plan = store.defect?.plan, let start = plan.plannedStart, let end = plan.plannedEnd {
            return "\(clockText(start)) – \(clockText(end))"
        }
        return "计划窗口 01-21 08:00 – 01-23 16:00"
    }
}
