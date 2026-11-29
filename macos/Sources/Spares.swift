import Charts
import SwiftUI

struct Spares: View {
    let store: WorkbenchStore
    let equipment: Equipment

    @State private var search = ""
    @State private var category = "全部"

    private struct MonthSample: Identifiable {
        let id: Int
        let month: String
        let consumption: Int
        let replacements: Int
    }

    private let categories = ["轴承", "叶轮", "密封件", "传动件"]

    private let months: [MonthSample] = [
        MonthSample(id: 0, month: "7月", consumption: 42, replacements: 30),
        MonthSample(id: 1, month: "8月", consumption: 48, replacements: 34),
        MonthSample(id: 2, month: "9月", consumption: 58, replacements: 44),
        MonthSample(id: 3, month: "10月", consumption: 66, replacements: 52),
        MonthSample(id: 4, month: "11月", consumption: 82, replacements: 64),
        MonthSample(id: 5, month: "12月", consumption: 96, replacements: 78)
    ]

    private var spares: [Spare] { store.defect?.spares ?? [] }

    private var filtered: [Spare] {
        spares.filter { part in
            let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = text.isEmpty
                || part.name.localizedCaseInsensitiveContains(text)
                || part.specification.localizedCaseInsensitiveContains(text)
                || part.code.localizedCaseInsensitiveContains(text)
            let matchesCategory = category == "全部"
                || part.name.localizedCaseInsensitiveContains(category)
                || part.specification.localizedCaseInsensitiveContains(category)
                || (category == "密封件" && part.name.localizedCaseInsensitiveContains("密封"))
            return matchesSearch && matchesCategory
        }
    }

    var body: some View {
        GeometryReader { geo in
            // 1.1.25 整页可滚动、内容自然高度：原来锁死窗口高度又让两行抢剩余空间，内容一高就把最下面一排卡片的底边挤出窗口
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    overviewCard
                    HStack(alignment: .top, spacing: 14) {
                        adequacyCard.frame(width: 330)
                        searchCard.frame(maxWidth: .infinity)
                    }
                    HStack(alignment: .top, spacing: 14) {
                        preparationCard.frame(width: 300)
                        usageCard.frame(maxWidth: .infinity)
                        dynamicsCard.frame(width: 310)
                    }
                }
                .padding(20)
                .frame(width: geo.size.width, alignment: .top)
            }
        }
    }

    private var overviewCard: some View {
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("库存运营概览").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                    Text("实时掌握备件库存与使用情况，保障机组稳定运行。")
                        .font(.system(size: 9)).foregroundStyle(Theme.text3)
                }
                Spacer()
            }
            HStack(spacing: 12) {
                statTile("shippingbox", "库存总量", "1,248", "-26%", Theme.danger, Theme.blue)
                statTile("diamond", "关键备件", "86", "0%", Theme.text3, Theme.cyan)
                statTile("exclamationmark.triangle", "低库存预警", "3", "-1", Theme.text3, Theme.warning)
            }
        }
    }

    private func statTile(_ icon: String, _ label: String, _ value: String, _ delta: String,
                          _ deltaColor: Color, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 16)).foregroundStyle(color)
                .frame(width: 40, height: 40)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.system(size: 10)).foregroundStyle(Theme.text2)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(value).font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.text).monospacedDigit()
                    Text(delta).font(.system(size: 9)).foregroundStyle(deltaColor).monospacedDigit()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity)
        .background(Theme.raised.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
    }

    private var adequacyCard: some View {
        Card("库存充足率", fillHeight: true) {
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(Theme.line, lineWidth: 8)
                    Circle().trim(from: 0, to: 0.96)
                        .stroke(Theme.cyan, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 1) {
                        Text("96%").font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.text).monospacedDigit()
                        Text("库存充足").font(.system(size: 8)).foregroundStyle(Theme.text3)
                    }
                }
                .frame(width: 104, height: 104)
                VStack(spacing: 8) {
                    KeyValueRow(key: "在库数量", value: "1,248")
                    KeyValueRow(key: "关键备件", value: "86")
                    KeyValueRow(key: "低库存预警", value: "3", valueColor: Theme.warning)
                }
            }
        }
    }

    private var searchCard: some View {
        Card("备件查询", note: "数据来自缺陷备件清单") {
            SearchBox(text: $search, placeholder: "按规格、适用部件、编号搜索")
            HStack(spacing: 8) {
                categoryChip("全部")
                ForEach(categories, id: \.self) { item in
                    categoryChip(item)
                }
                Spacer()
            }
            HStack(spacing: 12) {
                partCircle("fanblades", "叶轮")
                partCircle("circle.hexagongrid", "轴承")
                partCircle("square.stack.3d.down.right", "密封件")
                partCircle("gearshape", "传动件")
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
            if filtered.isEmpty {
                Text(spares.isEmpty ? "当前缺陷没有关联备件，先完成研判后再查看。" : "没有符合条件的备件。")
                    .font(.system(size: 11)).foregroundStyle(Theme.text2)
                    .frame(maxWidth: .infinity).padding(.vertical, 24)
            } else {
                ForEach(filtered) { part in
                    HStack(spacing: 10) {
                        Image(systemName: "diamond")
                            .font(.system(size: 13)).foregroundStyle(Theme.cyan)
                            .frame(width: 34, height: 34)
                            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(part.name) · \(part.specification)")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text)
                            Text(part.code).font(.system(size: 9)).foregroundStyle(Theme.text3).monospacedDigit()
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("库存 \(part.stock)").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.text).monospacedDigit()
                            Text("交期 \(part.leadDays) 天").font(.system(size: 9)).foregroundStyle(Theme.text3).monospacedDigit()
                        }
                        Tag(text: part.stock > 3 ? "充足" : "偏低",
                            color: part.stock > 3 ? Theme.ok : Theme.warning)
                    }
                    .padding(.vertical, 5)
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
            }
        }
    }

    private func partCircle(_ icon: String, _ label: String) -> some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().fill(Theme.raised)
                Circle().strokeBorder(Theme.line)
                Image(systemName: icon).font(.system(size: 18)).foregroundStyle(Theme.text2)
            }
            .frame(width: 52, height: 52)
            Text(label).font(.system(size: 9)).foregroundStyle(Theme.text2)
        }
    }

    private func categoryChip(_ item: String) -> some View {        Button { category = item } label: {
            Text(item)
                .font(.system(size: 10, weight: category == item ? .semibold : .regular))
                .foregroundStyle(category == item ? Theme.cyan : Theme.text2)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(category == item ? Theme.raised : .clear, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(category == item ? Theme.cyan.opacity(0.4) : Theme.line))
        }
        .buttonStyle(.plain)
    }

    private var preparationCard: some View {
        Card("备件准备", fillHeight: true) {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Theme.raised.opacity(0.5))
                RotatingModelView(resource: "model-bearing", secondsPerRotation: 28)
                    .padding(6)
            }
            .frame(height: 92)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
            CheckLine(text: "样例库存检查", checked: true)
            CheckLine(text: "交期与换件周期", checked: true)
            CheckLine(text: "准备优先级", checked: false)
        }
    }

    private var usageCard: some View {
        Card("用料与换件", fillHeight: true) {
            HStack(spacing: 0) {
                FlowStep(icon: "diamond", title: "选择备件", color: Theme.cyan)
                FlowArrow()
                FlowStep(icon: "doc.text", title: "作业记录", color: Theme.blue)
                FlowArrow()
                FlowStep(icon: "calendar", title: "更换时间", color: Theme.cyan)
                FlowArrow()
                FlowStep(icon: "list.bullet.rectangle", title: "设备履历", color: Theme.ok)
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            if let repair = store.defect?.repair, let code = repair.spareCode {
                KeyValueRow(key: "已登记换件", value: "\(code) × \(repair.quantity ?? 0)")
            } else {
                KeyValueRow(key: "已登记换件", value: "尚未登记")
            }
            HStack {
                Spacer()
                Button("去现场作业") { store.go(.field) }.buttonStyle(.glass)
                Button("查看履历") { store.go(.ledger) }.buttonStyle(.glass)
            }
        }
    }

    private var dynamicsCard: some View {
        Card("备件动态", note: "近 6 个月", fillHeight: true) {
            HStack(spacing: 5) {
                legendDot(Theme.blue, "备件消耗")
                Text("·").font(.system(size: 8)).foregroundStyle(Theme.text3)
                legendDot(Theme.cyan, "更换次数")
                Spacer()
            }
            Chart(months) { item in
                BarMark(x: .value("月份", item.month), y: .value("消耗", item.consumption))
                    .foregroundStyle(Theme.blue)
                    .cornerRadius(3)
                LineMark(x: .value("月份", item.month), y: .value("更换", item.replacements))
                    .foregroundStyle(Theme.cyan)
                    .interpolationMethod(.catmullRom)
            }
            .chartXAxis {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel().font(.system(size: 8)).foregroundStyle(Theme.text3)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel().font(.system(size: 8)).foregroundStyle(Theme.text3)
                }
            }
            .frame(height: 120)
        }
    }

    private func legendDot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(text).font(.system(size: 8)).foregroundStyle(Theme.text2)
        }
    }
}
