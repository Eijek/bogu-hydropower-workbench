import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct InspectionForm: View {
    let equipment: Equipment
    let api: API
    let field: Bool
    let finished: (Int?, Bool) async -> Void
    @State private var pointID: Int?
    @State private var measuredAt = Date.now
    @State private var value = ""
    @State private var abnormal = false
    @State private var description = ""
    @State private var importing = false
    @State private var photo: String?
    @State private var photoName: String?
    @State private var lastSubmission: InspectionPayload?
    @State private var busy = false
    @State private var issue: String?

    private var point: Point? { pointID.flatMap(equipment.point) ?? equipment.points.first }

    var body: some View {
        Form {
            Section {
                LabeledContent("设备", value: "\(machineName(equipment.code)) · \(equipment.name)")
                Picker("测点", selection: Binding(get: { point?.id }, set: { pointID = $0 })) {
                    ForEach(equipment.points) { point in
                        Text("\(point.component) · \(point.name)").tag(Optional(point.id))
                    }
                }
                DatePicker("巡检时间", selection: $measuredAt)
                TextField("实测值（\(point?.unit ?? "—")）", text: $value, prompt: Text("输入读数"))
            } header: { Text(field ? "现场读数" : "巡检数据") }
            Section("异常和附件") {
                Toggle("标记异常并创建缺陷", isOn: $abnormal)
                TextField("现象描述", text: $description, prompt: Text(abnormal ? "请描述可见异常" : "选填"), axis: .vertical)
                    .lineLimit(2...5)
                if let photoName {
                    LabeledContent("现场图片") {
                        HStack {
                            Text(photoName).lineLimit(1)
                            Button("移除") { photo = nil; self.photoName = nil }
                        }
                    }
                } else {
                    Button("选择现场图片…", systemImage: "photo") { importing = true }
                    Text("PNG、JPEG 或 WebP，最大 2 MiB").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let issue { Text(issue).foregroundStyle(.red) }
            Section {
                HStack {
                    Spacer()
                    if busy { ProgressView().controlSize(.small) }
                    Button(abnormal ? "提交并进入缺陷" : "保存巡检", systemImage: "checkmark") {
                        Task { await save() }
                    }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy || point == nil)
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: field ? 540 : 760)
        .frame(maxWidth: .infinity)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.jpeg, .png, .webP]) { result in
            do {
                let url = try result.get()
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let metadata = try url.resourceValues(forKeys: [.contentTypeKey, .fileSizeKey])
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                guard data.count <= 2 * 1024 * 1024, let mime = metadata.contentType?.preferredMIMEType,
                      ["image/png", "image/jpeg", "image/webp"].contains(mime) else {
                    throw FormIssue(message: "请选择不超过 2 MiB 的 PNG、JPEG 或 WebP 图片。")
                }
                photo = "data:\(mime);base64,\(data.base64EncodedString())"
                photoName = url.lastPathComponent
                issue = nil
            } catch { issue = error.localizedDescription }
        }
    }

    private func save() async {
        guard !busy, let point else { return }
        busy = true
        issue = nil
        defer { busy = false }
        do {
            let amount = try decimal(value, name: "实测值")
            let comment = description.trimmingCharacters(in: .whitespacesAndNewlines)
            let at = LocalClock.format(measuredAt)
            let draft = InspectionPayload(requestKey: lastSubmission?.requestKey ?? UUID().uuidString,
                                          pointId: point.id, measuredAt: at, value: amount,
                                          abnormal: abnormal, description: comment, photo: photo)
            let payload = lastSubmission == nil || lastSubmission == draft ? draft :
                InspectionPayload(requestKey: UUID().uuidString, pointId: point.id, measuredAt: at,
                                  value: amount, abnormal: abnormal, description: comment, photo: photo)
            lastSubmission = payload
            let saved: Inspection = try await api.send("inspections", method: "POST", payload: payload)
            await finished(saved.defectId, field)
        } catch { issue = error.localizedDescription }
    }
}
