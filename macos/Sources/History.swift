import SwiftUI

struct History: View {
    let equipment: Equipment
    let open: (Int) -> Void
    @State private var component: Int?
    @State private var status: RecordStatus?
    @State private var from: String?
    @State private var to: String?
    @State private var selection: Int?

    private var components: [Point] {
        var seen = Set<Int>()
        return equipment.points.filter { seen.insert($0.componentId).inserted }
    }

    private var records: [Inspection] {
        var calendar = Calendar.current
        calendar.timeZone = LocalClock.zone
        let start = LocalClock.date(from).map { calendar.startOfDay(for: $0) }
        let end = LocalClock.date(to).flatMap { calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: $0)) }
        return equipment.history.filter { record in
            if let component, equipment.point(record.pointId)?.componentId != component { return false }
            if let status, record.displayStatus != status { return false }
            guard let date = LocalClock.date(record.measuredAt) else { return start == nil && end == nil }
            return (start.map { date >= $0 } ?? true) && (end.map { date < $0 } ?? true)
        }
    }

    var body: some View {
        let selected = records.first { $0.id == selection }
        VStack(alignment: .leading, spacing: 14) {
            Panel(title: "\(machineName(equipment.code)) · 巡检与维修记录") {
                HStack {
                    Picker("部件", selection: $component) {
                        Text("全部").tag(nil as Int?)
                        ForEach(components) { Text($0.component).tag(Optional($0.componentId)) }
                    }
                    Picker("状态", selection: $status) {
                        Text("全部").tag(nil as RecordStatus?)
                        ForEach(RecordStatus.allCases) { Text($0.label).tag(Optional($0)) }
                    }
                    Spacer()
                    Text("\(records.count) 条").foregroundStyle(.secondary)
                }
                DateRangeEditor(label: "限定日期", start: $from, end: $to, datesOnly: true)
            }
            if records.isEmpty {
                ContentUnavailableView("没有符合条件的记录", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(records, selection: $selection) {
                    TableColumn("巡检时间") { Text(LocalClock.label($0.measuredAt)) }.width(min: 118, ideal: 145)
                    TableColumn("测点") { Text(equipment.point($0.pointId)?.name ?? "—") }.width(min: 95, ideal: 145)
                    TableColumn("实测值") {
                        Text("\(measurement($0.value)) \(equipment.point($0.pointId)?.unit ?? "")")
                    }.width(min: 57, ideal: 82)
                    TableColumn("状态") { StatusPill(status: $0.displayStatus) }.width(min: 63, ideal: 78)
                    TableColumn("维修摘要") { Text($0.repair?.result ?? $0.description).lineLimit(1) }
                }
                .contextMenu(forSelectionType: Int.self) { _ in
                    if let id = selected?.defectId { Button("打开缺陷详情") { open(id) } }
                } primaryAction: { ids in
                    if let id = records.first(where: { ids.contains($0.id) })?.defectId { open(id) }
                }
                .clipShape(.rect(cornerRadius: 14))
            }
            if let selected {
                Panel(title: "所选记录") {
                    Text(selected.description.isEmpty ? "巡检记录" : selected.description)
                    if let repair = selected.repair {
                        Text("复测 \(measurement(repair.retestValue)) · \(repair.conclusion)").foregroundStyle(.secondary)
                        if let code = repair.spareCode, let quantity = repair.quantity {
                            Text("备件 \(code) × \(quantity)").foregroundStyle(.secondary)
                        }
                    }
                    if let id = selected.defectId {
                        Button("打开缺陷详情", systemImage: "arrow.up.right") { open(id) }.buttonStyle(.glass)
                    }
                }
            }
        }
        .padding(20)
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
