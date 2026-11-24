import AppKit
import SwiftUI

struct RepairForm: View {
    let id: Int
    let api: API
    let field: Bool
    let refreshed: () async -> Void
    let openDesktop: () -> Void
    let openHistory: () -> Void
    @State private var defect: Defect?
    @State private var plan = Plan()
    @State private var repair = Repair()
    @State private var retest = ""
    @State private var quantity = ""
    @State private var busy = false
    @State private var issue: String?
    @State private var message: String?

    private var path: String { "defects/\(id)" }
    private var archived: Bool { defect?.status == .archived }

    var body: some View {
        Group {
            if let defect {
                Form {
                    Section("原始巡检") {
                        LabeledContent("状态") { StatusPill(status: defect.status) }
                        LabeledContent("位置", value: "\(machineName(defect.equipmentCode)) · \(defect.component) · \(defect.point)")
                        LabeledContent("实测值", value: "\(measurement(defect.inspection.value)) \(defect.unit)")
                        LabeledContent("巡检时间", value: LocalClock.label(defect.inspection.measuredAt))
                        if !defect.inspection.description.isEmpty {
                            LabeledContent("异常描述") { Text(defect.inspection.description).textSelection(.enabled) }
                        }
                        if let photo = defect.inspection.photo, let comma = photo.firstIndex(of: ","),
                           let data = Data(base64Encoded: String(photo[photo.index(after: comma)...])),
                           let image = NSImage(data: data) {
                            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                                .frame(maxHeight: 160).accessibilityLabel("巡检附件")
                        }
                    }
                    if field {
                        Section("检修计划") {
                            LabeledContent("优先级", value: plan.priority ?? "未设置")
                            LabeledContent("计划开始", value: LocalClock.label(plan.plannedStart))
                            LabeledContent("是否停机", value: plan.shutdown ? "是 · \(plan.shutdownScope)" : "否")
                        }
                    } else {
                        planSection
                    }
                    repairSection(defect)
                    if let checklist = defect.checklist {
                        Section(checklist.title) {
                            ForEach(Array(checklist.steps.enumerated()), id: \.offset) { index, step in
                                Text("\(index + 1). \(step)")
                            }
                        }
                    }
                    if !field, !defect.events.isEmpty {
                        Section("处理记录") {
                            ForEach(Array(defect.events.enumerated()), id: \.offset) { _, event in
                                LabeledContent(event.label, value: LocalClock.label(event.at))
                            }
                        }
                    }
                }
                .formStyle(.grouped)
                .frame(maxWidth: field ? 540 : 850)
                .frame(maxWidth: .infinity)
                .safeAreaInset(edge: .bottom) { actions }
            } else if let issue {
                ContentUnavailableView {
                    Label("缺陷详情读取失败", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(issue)
                } actions: {
                    Button("重试") { Task { await load() } }.buttonStyle(.glass)
                }
            } else {
                ProgressView("正在读取缺陷…")
            }
        }
        .task { await load() }
    }

    private var planSection: some View {
        Section("缺陷研判与检修计划") {
            Group {
                Picker("等级", selection: $plan.severity) {
                    Text("未设置").tag(nil as String?)
                    Text("轻微").tag(Optional("minor"))
                    Text("一般").tag(Optional("moderate"))
                    Text("严重").tag(Optional("major"))
                }
                Picker("优先级", selection: $plan.priority) {
                    Text("未设置").tag(nil as String?)
                    ForEach(["P1", "P2", "P3"], id: \.self) { Text($0).tag(Optional($0)) }
                }
                DateRangeEditor(label: "安排检修时间", start: $plan.plannedStart, end: $plan.plannedEnd)
                Toggle("需要停机", isOn: $plan.shutdown)
                if plan.shutdown {
                    TextField("停机范围", text: $plan.shutdownScope)
                    DateRangeEditor(label: "安排停机时间", start: $plan.shutdownStart, end: $plan.shutdownEnd)
                }
            }.disabled(archived || busy)
            if !archived {
                Button("保存研判与计划") { Task { await change(.plan) } }
                    .buttonStyle(.glass).disabled(busy)
            }
        }
    }

    private func repairSection(_ defect: Defect) -> some View {
        Section("维修与复测") {
            Group {
                TextField("处理结果", text: $repair.result, axis: .vertical).lineLimit(2...5)
                Picker("使用备件", selection: $repair.spareCode) {
                    Text("无").tag(nil as String?)
                    ForEach(defect.spares) { part in
                        Text("\(part.name) · \(part.specification)（库存 \(part.stock)）").tag(Optional(part.code))
                    }
                }
                if repair.spareCode != nil { TextField("使用数量", text: $quantity) }
                Toggle("记录复测时间", isOn: Binding(get: { repair.retestAt != nil }, set: { repair.retestAt = $0 ? LocalClock.format() : nil }))
                if repair.retestAt != nil {
                    DatePicker("复测时间", selection: Binding(get: { LocalClock.date(repair.retestAt) ?? .now },
                                                              set: { repair.retestAt = LocalClock.format($0) }))
                }
                TextField("复测值（\(defect.unit)）", text: $retest)
                TextField("复测结论", text: $repair.conclusion, axis: .vertical).lineLimit(2...5)
                if !field { TextField("归档备注", text: Binding(get: { repair.archiveNote ?? "" }, set: { repair.archiveNote = $0 })) }
            }.disabled(archived || busy)
            if archived {
                LabeledContent("同测点前后对比",
                               value: "\(measurement(defect.inspection.value)) → \(measurement(repair.retestValue)) \(defect.unit)")
                LabeledContent("归档时间", value: LocalClock.label(repair.archivedAt))
            }
        }
    }

    private var actions: some View {
        VStack(alignment: .trailing, spacing: 5) {
            if let issue { Text(issue).foregroundStyle(.red) }
            if let message { Text(message).foregroundStyle(brand) }
            GlassEffectContainer(spacing: 8) {
                HStack {
                    if busy { ProgressView().controlSize(.small) }
                    if archived {
                        Button("查看设备履历", systemImage: "list.bullet") { openHistory() }.buttonStyle(.glassProminent)
                    } else {
                        Button("保存维修", systemImage: "square.and.arrow.down") { Task { await change(.repair) } }
                            .buttonStyle(.glass)
                        if field {
                            Button("打开完整详情", systemImage: "arrow.up.right") { openDesktop() }.buttonStyle(.glassProminent)
                        } else {
                            Button("确认归档", systemImage: "archivebox") { Task { await change(.archive) } }.buttonStyle(.glassProminent)
                        }
                    }
                }.disabled(busy)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .background(.bar)
    }

    private func load() async {
        do {
            let record: Defect = try await api.get(path)
            defect = record
            plan = record.plan ?? Plan(legacy: record.repair)
            repair = record.repair ?? Repair()
            retest = repair.retestValue.map { String($0) } ?? ""
            quantity = repair.quantity.map { String($0) } ?? ""
            issue = nil
        } catch { issue = error.localizedDescription }
    }

    private enum Action { case plan, repair, archive }

    private func change(_ action: Action) async {
        guard !busy else { return }
        busy = true
        issue = nil
        message = nil
        defer { busy = false }
        do {
            if action == .plan {
                plan = try await api.send(path + "/plan", method: "PUT", payload: plan)
                defect = try await api.get(path)
                message = "已保存研判与计划"
                return
            }
            var payload = repair
            payload.archivedAt = nil
            payload.retestValue = retest.isEmpty ? nil : try decimal(retest, name: "复测值")
            if payload.spareCode != nil {
                guard let count = Int(quantity), (1...10000).contains(count) else {
                    throw FormIssue(message: "备件数量须为 1 至 10000 的整数。")
                }
                payload.quantity = count
            } else { payload.quantity = nil }
            if action == .archive {
                guard !payload.result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      payload.retestAt != nil, payload.retestValue != nil,
                      !payload.conclusion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw FormIssue(message: "归档前须填写处理结果、复测时间、复测值及结论。")
                }
                if plan.shutdown && (plan.shutdownScope.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                     || plan.shutdownStart == nil || plan.shutdownEnd == nil) {
                    throw FormIssue(message: "计划停机须填写范围、开始及结束时间。")
                }
                if plan != (defect?.plan ?? Plan(legacy: defect?.repair)) {
                    plan = try await api.send(path + "/plan", method: "PUT", payload: plan)
                }
            }
            let _: ChangeResult = try await api.send(path + "/repair", method: "PUT", payload: payload)
            if action == .archive {
                let _: ChangeResult = try await api.post(path + "/archive")
                await load()
                if issue == nil { message = "已确认归档" }
            } else {
                defect = try await api.get(path)
                message = "已保存维修与复测"
            }
            await refreshed()
        } catch { issue = error.localizedDescription }
    }
}
