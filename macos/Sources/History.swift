import AppKit
import SwiftUI

private struct LedgerGroup: Identifiable {
    let name: String
    let children: [String]
    var id: String { name }
}

private struct LedgerRecord: Identifiable {
    let id: String
    let unit: String
    let part: String
    let matter: String
    let status: String
}

struct Ledger: View {
    let store: WorkbenchStore
    let equipment: Equipment

    @State private var search = ""
    @State private var selection = "导叶"
    @State private var expanded = "导水机构"

    private let units = ["01号机组", "02号机组"]

    /// 六组子项按《技术手册-页面交互与跳转逻辑》附录的台账树结构取值。
    private let groups: [LedgerGroup] = [
        LedgerGroup(name: "转轮与叶片", children: ["转轮体", "桨叶", "叶片枢轴"]),
        LedgerGroup(name: "导水机构", children: ["导叶", "控制环/拐臂", "导叶接力器"]),
        LedgerGroup(name: "主轴与受油器", children: ["主轴", "受油器"]),
        LedgerGroup(name: "轴承系统", children: ["正推力轴承", "反推力轴承", "发导轴承", "水导轴承"]),
        LedgerGroup(name: "密封系统", children: ["主轴工作密封", "检修密封", "灯泡体密封"]),
        LedgerGroup(name: "结构连接与紧固", children: ["顶盖/灯泡体把合螺栓", "基础螺栓", "紧固件"])
    ]

    /// 1.1.32 演示快捷键：7 个常用小项的键位，按下自动展开分组并选中。
    private let keyHints: [String: String] = [
        "转轮体": "A", "导叶": "S", "控制环/拐臂": "D", "主轴": "F",
        "正推力轴承": "G", "主轴工作密封": "H", "顶盖/灯泡体把合螺栓": "J"
    ]

    /// 已归档行取自故障案例库（交接资料/规程提取/06-故障案例库.csv），编号与故障名称一一对应。
    private let caseRecords: [LedgerRecord] = [
        LedgerRecord(id: "H-01", unit: "01号机组", part: "桨叶",
                     matter: "转轮叶片空蚀与泥沙磨损 · B级（较重）", status: "已归档"),
        LedgerRecord(id: "M-04", unit: "02号机组", part: "导叶",
                     matter: "导叶轴头漏水与磨损 · B级（较重）", status: "已归档"),
        LedgerRecord(id: "B-01", unit: "01号机组", part: "水导轴承",
                     matter: "水导轴承温度过高、烧瓦 · A级（严重）", status: "已归档"),
        LedgerRecord(id: "M-02", unit: "02号机组", part: "主轴工作密封",
                     matter: "主轴密封漏水过大 · B级（较重）", status: "已归档"),
        LedgerRecord(id: "M-01", unit: "01号机组", part: "顶盖/灯泡体把合螺栓",
                     matter: "顶盖紧固螺栓断裂 · A级（严重）", status: "已归档")
    ]

    /// 处理中行来自当前缺陷记录，编号与缺陷研判页的 DF 号一致。
    private var records: [LedgerRecord] {
        var rows = caseRecords
        if let active = equipment.activeDefect {
            rows.insert(LedgerRecord(id: String(format: "DF-%03d", active.defectId ?? 0),
                                     unit: "01号机组", part: "主轴工作密封",
                                     matter: active.description.isEmpty ? "主轴密封异常" : active.description,
                                     status: "处理中"), at: 0)
        }
        return rows
    }

    private var selectionGroup: String {
        groups.first { $0.children.contains(selection) }?.name ?? "导水机构"
    }

    private var filteredGroups: [LedgerGroup] {
        guard !search.isEmpty else { return groups }
        return groups.compactMap { group in
            if group.name.localizedCaseInsensitiveContains(search) { return group }
            let children = group.children.filter { $0.localizedCaseInsensitiveContains(search) }
            return children.isEmpty ? nil : LedgerGroup(name: group.name, children: children)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let treeWidth = min(300, max(238, geo.size.width * 0.195))
            HStack(alignment: .top, spacing: 18) {
                treePanel
                    .frame(width: treeWidth, height: geo.size.height)
                VStack(spacing: 18) {
                    componentCard
                        .frame(height: 306)
                    historyCard
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 18)
        }
        .background { shortcutLayer }
    }

    /// 1.1.32 快捷键层：零尺寸透明按钮只提供 key equivalent，离开本页即随之移除。
    @ViewBuilder
    private var shortcutLayer: some View {
        ForEach(keyHints.sorted { $0.value < $1.value }, id: \.key) { child, key in
            Button("") { shortcutSelect(child) }
                .keyboardShortcut(KeyEquivalent(Character(key.lowercased())), modifiers: [])
                .opacity(0)
                .frame(width: 0, height: 0)
        }
        // 1.1.33 部件检查卡「点击详情」与履历「处理中」。
        Button("") { store.openTriageDetail() }
            .keyboardShortcut("k", modifiers: [])
            .opacity(0)
            .frame(width: 0, height: 0)
        Button("") { openFieldIfProcessing() }
            .keyboardShortcut("l", modifiers: [])
            .opacity(0)
            .frame(width: 0, height: 0)
    }

    /// 仅在确有「处理中」履历时才进入现场作业页。
    private func openFieldIfProcessing() {
        guard records.contains(where: { $0.status == "处理中" }) else { return }
        store.go(.field)
    }

    /// 展开子项所属分组并选中，便于键盘直达。
    private func shortcutSelect(_ child: String) {
        guard let group = groups.first(where: { $0.children.contains(child) }) else { return }
        if !search.isEmpty { search = "" }
        expanded = group.name
        selection = child
    }

    // MARK: 设备台账树

    private var treePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("设备台账")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 14)

            searchField
                .padding(.horizontal, 18)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    unitRow(units[0])
                    ForEach(filteredGroups) { group in
                        groupRow(group)
                        if expanded == group.name || !search.isEmpty {
                            childBlock(group)
                        }
                    }
                    ForEach(units.dropFirst(), id: \.self) { unit in
                        unitRow(unit)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 16)
            }

            Spacer(minLength: 0)
        }
        .liquidGlassCard()
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(Theme.text3)
            TextField("搜索设备、部件或测点", text: $search)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 11)
        .frame(height: 36)
        .background(Color(hex: 0x0B1822), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
    }

    private func orb(_ size: CGFloat) -> some View {
        Circle()
            .fill(LinearGradient(colors: [Color(hex: 0x1E5DB5), Color(hex: 0x8FD6FF)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay(alignment: .topLeading) {
                Circle().fill(.white.opacity(0.8))
                    .frame(width: size * 0.26, height: size * 0.26)
                    .offset(x: size * 0.2, y: size * 0.18)
            }
            .overlay(Circle().strokeBorder(.white.opacity(0.18)))
    }

    private func unitRow(_ unit: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: unit == units[0] ? "chevron.down" : "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Theme.text3)
                .frame(width: 10)
            orb(18)
            Text(unit)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.text)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 7)
    }

    private func groupRow(_ group: LedgerGroup) -> some View {
        Button {
            if !group.children.isEmpty {
                expanded = expanded == group.name ? "" : group.name
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: expanded == group.name && !group.children.isEmpty
                      ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.text3)
                    .frame(width: 10)
                Text(group.name)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func childBlock(_ group: LedgerGroup) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(group.children, id: \.self) { child in
                childRow(child)
            }
        }
        .padding(.leading, 44)
        .padding(.trailing, 4)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(Theme.line)
                .frame(width: 1)
                .padding(.leading, 27)
                .padding(.vertical, 4)
        }
    }

    private func childRow(_ child: String) -> some View {
        let active = selection == child
        return Button {
            selection = child
        } label: {
            HStack(spacing: 6) {
                Text(child)
                    .font(.system(size: 13, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? Color(hex: 0xE6F1FF) : Theme.text2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 32)
            .background(active ? Color(hex: 0x102B3D) : .clear,
                        in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .strokeBorder(active ? Color(hex: 0x2F6BE0) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 1.1.32 树节点右侧的按键角标，仅视觉。

    // MARK: 部件检查卡

    private var componentCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("部件检查卡")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 18)
                .padding(.top, 15)
                .padding(.bottom, 13)

            Rectangle().fill(Theme.line).frame(height: 1)

            HStack(alignment: .top, spacing: 22) {
                modelView

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        Text("\(selectionGroup) / \(selection) / 间隙及漏水评估")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.text)
                        Spacer(minLength: 8)
                        Button("点击详情") { store.openTriageDetail() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 4)
                            .background(Theme.blue, in: Capsule())
                    }

                    Spacer(minLength: 10)

                    HStack(alignment: .center, spacing: 0) {
                        metric("实测漏水量", "3.5", "L/min", color: Theme.warning, arrow: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        divider
                        metric("立面间隙标准", "0", "mm", color: Theme.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        divider
                        metric("上次基准", "1.2", "L/min", color: Theme.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        divider
                        changeBlock
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .background(Color(hex: 0x0B1822), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))

                    Spacer(minLength: 10)

                    Rectangle().fill(Theme.line).frame(height: 1)

                    HStack(spacing: 8) {
                        Text("标准值：全关状态捆绑调节后，全部导水叶立面间隙为零")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.text3)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text("依据：检修规程 7.4.7.9 · GB/T 8564")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.text3)
                    }
                    .padding(.top, 10)
                }
                .frame(maxHeight: .infinity)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxHeight: .infinity)
        }
        .liquidGlassCard()
    }

    /// 部件检查卡中的可旋转 3D 模型，模型随当前选中的元器件切换。
    private var modelView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Theme.raised)
            RotatingModelView(resource: modelName(for: selection))
        }
        .frame(width: 270)
        .frame(maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
    }

    /// 将台账元器件名映射到资料文件夹中的对应 3D 模型；无对应部件时回退到整机装配。
    private func modelName(for part: String) -> String {
        switch part {
        case "导叶":
            return "model-guide-vane"
        case "控制环/拐臂", "导叶接力器":
            return "model-control-ring"
        case "转轮体", "桨叶", "叶片枢轴":
            return "model-runner"
        case "正推力轴承", "反推力轴承", "发导轴承", "水导轴承":
            return "model-bearing"
        case "顶盖/灯泡体把合螺栓", "基础螺栓", "紧固件":
            return "model-cover"
        default:
            return "model-assembly"
        }
    }

    private func metric(_ label: String, _ value: String, _ unit: String,
                        color: Color, arrow: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.text2)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(.system(size: 27, weight: .semibold, design: .rounded))
                    .foregroundStyle(color)
                    .monospacedDigit()
                Text(unit)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.text3)
                if arrow {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.warning)
                }
            }
        }
    }

    private var changeBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("上次更换")
                .font(.system(size: 11))
                .foregroundStyle(Theme.text2)
            Text("2026-06-12")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.text)
                .monospacedDigit()
            Button("历史更换") { store.go(.spares) }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.blue)
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(width: 1, height: 50)
            .padding(.horizontal, 14)
    }

    // MARK: 维修履历

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("维修履历")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 12)
                Button("查看案例复盘") { store.go(.knowledge) }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Theme.blue, in: RoundedRectangle(cornerRadius: 6))
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 12)

            tableHeader
                .padding(.horizontal, 18)

            VStack(spacing: 0) {
                ForEach(records) { record in
                    recordRow(record)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 2)

            Text("H / M / B 编号取自故障案例库（06 表）；DF 为当前缺陷，点击「处理中」进入现场作业")
                .font(.system(size: 9))
                .foregroundStyle(Theme.text3)
                .padding(.horizontal, 18)
                .padding(.top, 8)

            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .liquidGlassCard()
    }

    private var tableHeader: some View {
        HStack(spacing: 0) {
            headerText("编号", width: 96, alignment: .leading)
            headerText("机组", width: 74, alignment: .leading)
            headerText("部件", width: 100, alignment: .leading)
            headerText("维修事项", width: nil, alignment: .leading)
            headerText("状态", width: 128, alignment: .center)
        }
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(Color(hex: 0x222C33), in: RoundedRectangle(cornerRadius: 8))
    }

    private func headerText(_ text: String, width: CGFloat?,
                            alignment: Alignment) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(Color(hex: 0xC9D2DA))
            .frame(width: width, alignment: alignment)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: alignment)
    }

    private func recordRow(_ record: LedgerRecord) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(record.id)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text2)
                .monospacedDigit()
                .frame(width: 96, alignment: .leading)
            Text(record.unit)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text2)
                .frame(width: 74, alignment: .leading)
            Text(record.part)
                .font(.system(size: 12))
                .foregroundStyle(Color(hex: 0xC9D2DA))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 100, alignment: .leading)
            Text(record.matter)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text2)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            statusEntry(record.status)
                .frame(width: 128, alignment: .center)
        }
        .padding(.horizontal, 14)
        .padding(.top, 15)
        .frame(minHeight: 76, alignment: .top)
    }

    @ViewBuilder
    private func statusEntry(_ status: String) -> some View {
        if status == "处理中" {
            Button {
                store.go(.field)
            } label: {
                statusPill(status)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("进入现场作业与验收")
        } else {
            statusPill(status)
        }
    }

    private func statusPill(_ status: String) -> some View {
        let pending = status == "处理中"
        return Text(status)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .padding(.vertical, 4)
            .background(pending ? Theme.warning : Color(hex: 0x314D66),
                        in: RoundedRectangle(cornerRadius: 6))
    }
}

struct DateRangeEditor: View {
    let label: String
    @Binding var start: String?
    @Binding var end: String?
    var datesOnly = false

    var body: some View {
        Toggle(label, isOn: Binding(get: { start != nil || end != nil }, set: { enabled in
            let now = Date.now
            start = enabled ? LocalClock.format(now) : nil
            end = enabled ? LocalClock.format(now.addingTimeInterval(3600)) : nil
        }))
        if start != nil || end != nil {
            ViewThatFits(in: .horizontal) {
                HStack { picker("开始", $start); picker("结束", $end) }
                VStack(alignment: .leading) { picker("开始", $start); picker("结束", $end) }
            }
        }
    }

    private func picker(_ title: String, _ date: Binding<String?>) -> some View {
        DatePicker(title, selection: Binding(get: { LocalClock.date(date.wrappedValue) ?? .now },
                                            set: { date.wrappedValue = LocalClock.format($0) }),
                   displayedComponents: datesOnly ? [.date] : [.date, .hourAndMinute])
    }
}
