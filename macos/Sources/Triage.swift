import AppKit
import SwiftUI

struct Triage: View {
    let store: WorkbenchStore
    let equipment: Equipment

    @State private var plan = Plan()
    @State private var message: String?
    @State private var busy = false
    @State private var pointText = "导叶执行机构A侧"
    @State private var specText = "Φ1.5 mm"
    @State private var batchText = "BL-20241008"
    @State private var notice: String?

    private var defect: Defect? { store.defect }
    private var queue: [Inspection] { equipment.history.filter { $0.defectId != nil } }
    private var archived: Bool { defect?.status == .archived }

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .top, spacing: 14) {
                ScrollView(showsIndicators: false) {
                    queueCard.frame(maxWidth: .infinity, minHeight: geo.size.height - 40, alignment: .top)
                }
                .frame(width: 300)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        timelineCard
                        judgementCard
                        reviewCard
                    }
                    .frame(maxWidth: .infinity, minHeight: geo.size.height - 40, alignment: .top)
                }
                .frame(maxWidth: .infinity)
                ScrollView(showsIndicators: false) {
                    destinations.frame(maxWidth: .infinity, minHeight: geo.size.height - 40, alignment: .top)
                }
                .frame(width: 270)
            }
            .padding(20)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .background { shortcutLayer }
        .alert(notice ?? "", isPresented: Binding(get: { notice != nil },
                                                 set: { if !$0 { notice = nil } })) {
            Button("知道了", role: .cancel) { notice = nil }
        }
        .task(id: store.defect?.id) {
            plan = defect?.plan ?? Plan()
            message = nil
        }
    }

    private var queueCard: some View {
        Card("缺陷队列", note: "\(queue.count) 条", fillHeight: true) {
            HStack(spacing: 5) {
                ForEach(["机组", "等级", "优先级", "状态"], id: \.self) { item in
                    HStack(spacing: 2) {
                        Text(item).font(.system(size: 9)).foregroundStyle(Theme.text2)
                        Image(systemName: "chevron.down").font(.system(size: 6)).foregroundStyle(Theme.text3)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(Theme.raised.opacity(0.6), in: RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line))
                }
                Spacer(minLength: 0)
            }
            if queue.isEmpty {
                Text("暂无缺陷记录，先从巡检录入异常。").font(.system(size: 11)).foregroundStyle(Theme.text2)
                    .padding(.vertical, 20)
                Button("新建巡检单") { store.openInspection() }.buttonStyle(.glass)
            } else {
                ForEach(queue) { record in
                    queueRow(record)
                }
            }
        }
    }

    private func queueRow(_ record: Inspection) -> some View {
        let isSelected = record.defectId == defect?.id
        let severity = isSelected ? (defect?.plan?.severity ?? record.severity) : record.severity
        let color = severityColor(severity)
        return Button {
            guard let id = record.defectId else { return }
            Task { await store.selectDefect(id) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Text(severityLabel(severity))
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2.5)
                        .background(color, in: RoundedRectangle(cornerRadius: 4))
                    Text(record.description.isEmpty ? "设备异常" : record.description)
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(Theme.text3)
                }
                Text("设备：\(equipment.point(record.pointId)?.component ?? "—")  编号：DF-\(String(format: "%03d", record.defectId ?? 0))")
                    .font(.system(size: 9)).foregroundStyle(Theme.text2).lineLimit(1)
                HStack {
                    Text(clockText(record.measuredAt)).font(.system(size: 9)).foregroundStyle(Theme.text3).monospacedDigit()
                    Spacer()
                    StatusPill(status: record.displayStatus)
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
            .padding(9)
            .background(isSelected ? Theme.raised : Theme.panel, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7)
                .strokeBorder(isSelected ? Theme.cyan.opacity(0.6) : Theme.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxHeight: 92)
    }

    private var timelineCard: some View {
        Card("研判与检查范围", note: "事件时间线", fillHeight: true) {
            HStack(spacing: 0) {
                timelineStep("巡检发现", reportedAt, done: reportedAt != nil)
                timelineLine
                timelineStep("报警触发", reportedAt, done: reportedAt != nil)
                timelineLine
                timelineStep("数据分析", analysisAt, done: analysisAt != nil)
                timelineLine
                timelineStep("研判确认", planAt, done: planAt != nil)
            }
            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { index in
                    photoTile(index)
                }
            }
            .padding(.top, 2)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(Theme.raised)
                RotatingModelView(resource: "model-guide-vane", rotates: false,
                                  yaw: 65 * Double.pi / 180, pitch: 20 * Double.pi / 180)
                Text("部件三维模型").font(.system(size: 8)).foregroundStyle(Theme.text3)
                    .padding(.horizontal, 8).padding(.vertical, 5)
            }
            .frame(minHeight: 104, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
        }
    }

    private var timelineLine: some View {
        Rectangle().fill(Theme.line).frame(height: 1).frame(maxWidth: .infinity)
    }

    private func timelineStep(_ title: String, _ time: String?, done: Bool) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.system(size: 10, weight: .medium))
                .foregroundStyle(done ? Theme.text : Theme.text3)
            Text(done ? clockText(time) : "待完成").font(.system(size: 8))
                .foregroundStyle(done ? Theme.text2 : Theme.text3).monospacedDigit()
            Circle().fill(done ? Theme.blue : Theme.raised)
                .frame(width: 7, height: 7)
                .overlay(Circle().strokeBorder(done ? Theme.blue.opacity(0.4) : Theme.line, lineWidth: 1))
        }
        .frame(width: 92)
    }

    private static let photoCaptions = ["", "[频谱分析] 2.3倍频异常", "[红外热成像] 螺栓温升", "[红圈标注] 螺栓松动"]

    /// 研判依据图（线缆、频谱、红外、螺栓），位于应用包 Resources/evidence/，只加载一次。
    private static let evidenceImages: [NSImage?] = ["wire", "spectrum", "thermal", "bolt"].map { name in
        Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "evidence")
            .flatMap { NSImage(contentsOf: $0) }
    }

    /// 第 1 格优先显示巡检上传的现场照片，其余格显示研判依据图。
    private func photoTile(_ index: Int) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 6).fill(Theme.raised)
            if index == 0, let photo = defect?.inspection.photo, let comma = photo.firstIndex(of: ","),
               let data = Data(base64Encoded: String(photo[photo.index(after: comma)...])),
               let image = NSImage(data: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else if let image = Self.evidenceImages[index] {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            }
            if !Self.photoCaptions[index].isEmpty {
                Text(Self.photoCaptions[index])
                    .font(.system(size: 7)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.6))
            }
        }
        .frame(height: 62)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
    }

    private var judgementCard: some View {
        Card("研判表单", note: "保存后写入检修计划") {
            HStack(alignment: .top, spacing: 10) {
                fieldBox("故障等级", required: true) {
                    Picker("", selection: $plan.severity) {
                        Text("未设置").tag(nil as String?)
                        Text("轻微").tag(Optional("minor"))
                        Text("一般").tag(Optional("moderate"))
                        Text("严重").tag(Optional("major"))
                    }
                    .labelsHidden().frame(maxWidth: .infinity)
                }
                fieldBox("优先级", required: true) {
                    Picker("", selection: $plan.priority) {
                        Text("未设置").tag(nil as String?)
                        Text("P1 立即处置").tag(Optional("P1"))
                        Text("P2 计划处置").tag(Optional("P2"))
                        Text("P3 观察").tag(Optional("P3"))
                    }
                    .labelsHidden().frame(maxWidth: .infinity)
                }
            }
            fieldBox("故障描述", required: true) {
                Text(defect?.inspection.description.isEmpty == false
                     ? defect?.inspection.description ?? ""
                     : "巡检标记异常，等待补充描述。")
                    .font(.system(size: 11)).foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if let message {
                    Text(message).font(.system(size: 10))
                        .foregroundStyle(message.hasPrefix("已") ? Theme.ok : Theme.danger)
                }
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("保存研判") { Task { await save() } }
                    .buttonStyle(.glassProminent)
                    .disabled(busy || archived)
            }
        }
    }

    private var reviewCard: some View {
        Card("防松线错位回看") {
            HStack(spacing: 10) {
                inputBox("点位 *", text: $pointText)
                inputBox("规格 *", text: $specText)
                inputBox("批次 *", text: $batchText)
            }
        }
    }

    private func fieldBox<Content: View>(_ title: String, required: Bool = false,
                                         @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                Text(title).font(.system(size: 9)).foregroundStyle(Theme.text2)
                if required { Text("*").font(.system(size: 9)).foregroundStyle(Theme.danger) }
            }
            content()
                .padding(.horizontal, 9).padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
        }
        .frame(maxWidth: .infinity)
    }

    private func inputBox(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 9)).foregroundStyle(Theme.text2)
            TextField("", text: text)
                .textFieldStyle(.plain).font(.system(size: 11)).foregroundStyle(Theme.text)
                .padding(.horizontal, 9).padding(.vertical, 7)
                .background(Theme.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
        }
    }

    private var destinations: some View {
        VStack(spacing: 14) {
            Card("处置去向", fillHeight: true) {
                destinationButton("book", "知识库", "查看同类问题") { store.go(.knowledge) }
                destinationButton("cube.box", "备件与换新", "查规格和交期") { store.go(.spares) }
                destinationButton("phone.arrow.up.right", "呼叫技术专家", "发起视频/语音会诊") {
                    notice = "已发起视频/语音会诊请求，等待专家接入。"
                }
                destinationButton("power", "发起紧急停机", "触发 A 级应急联动") {
                    notice = "已发起紧急停机，A 级应急联动已触发。"
                }
            }
        }
    }

    /// 1.1.34 快捷键层：Z 知识库、X 备件与换新，离开研判页即失效。
    @ViewBuilder
    private var shortcutLayer: some View {
        Button("") { store.go(.knowledge) }
            .keyboardShortcut("z", modifiers: [])
            .opacity(0)
            .frame(width: 0, height: 0)
        Button("") { store.go(.spares) }
            .keyboardShortcut("x", modifiers: [])
            .opacity(0)
            .frame(width: 0, height: 0)
    }

    private func destinationButton(_ icon: String, _ title: String, _ subtitle: String,
                                   action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 18)).foregroundStyle(Theme.text)
                    .frame(width: 38, height: 38)
                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text)
                    Text(subtitle).font(.system(size: 9)).foregroundStyle(Theme.text3)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(Theme.text3)
            }
            .padding(9)
            .frame(maxHeight: .infinity)
            .background(Theme.raised.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxHeight: 84)
    }

    private var reportedAt: String? {
        defect?.events.first { $0.action == "reported" }?.at ?? defect?.inspection.measuredAt
    }

    private var planAt: String? {
        defect?.events.first { $0.action == "plan_saved" }?.at
    }

    private var analysisAt: String? {
        guard let reported = LocalClock.date(reportedAt), let confirmed = LocalClock.date(planAt) else { return nil }
        return LocalClock.format(Date(timeIntervalSince1970: (reported.timeIntervalSince1970 + confirmed.timeIntervalSince1970) / 2))
    }

    private func severityLabel(_ raw: String?) -> String {
        switch raw {
        case "major": "高危"
        case "moderate": "中危"
        case "minor": "低危"
        default: "待研判"
        }
    }

    private func severityColor(_ raw: String?) -> Color {
        switch raw {
        case "major": Theme.danger
        case "moderate": Theme.warning
        case "minor": Theme.ok
        default: Theme.text3
        }
    }

    private func save() async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            plan = try await store.savePlan(plan)
            message = "已保存研判与计划"
        } catch { message = error.localizedDescription }
    }
}
