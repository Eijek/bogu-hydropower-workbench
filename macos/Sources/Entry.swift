import AppKit
import SwiftUI

@MainActor final class AppObserver: NSObject, NSApplicationDelegate {
    var backend: BackendRuntime?

    func applicationWillTerminate(_ notification: Notification) { backend?.stop() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@MainActor struct DesktopApp: App {
    @NSApplicationDelegateAdaptor(AppObserver.self) private var observer
    @State private var store = WorkbenchStore()

    var body: some Scene {
        Window(productName, id: "workbench") {
            WorkbenchView(store: store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1180, minHeight: 700)
                .onAppear { observer.backend = store.backend }
        }
        .windowStyle(.hiddenTitleBar)
        // 不超过常见笔记本屏幕可用区（约 1408×881），避免窗口下沿被屏幕裁掉
        .defaultSize(width: 1360, height: 820)
    }
}

@main @MainActor enum Entry {
    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            Task {
                do {
                    try await selfTest()
                    print("PASS: packaged runtime, inspection, plan, repair, archive, restart, import")
                    exit(EXIT_SUCCESS)
                } catch {
                    FileHandle.standardError.write(Data(("FAIL: \(error.localizedDescription)\n").utf8))
                    exit(EXIT_FAILURE)
                }
            }
            RunLoop.main.run()
        } else {
            DesktopApp.main()
        }
    }

    private static func selfTest() async throws {
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appending(path: "maintenance-test-" + UUID().uuidString)
        let database = directory.appending(path: "test.sqlite")
        let runtime = BackendRuntime()
        defer { runtime.stop(); try? fm.removeItem(at: directory) }

        let api = try await runtime.start(database: database, historyOnly: true)
        let equipment: Equipment = try await api.get("equipment/" + demoCode)
        guard let point = equipment.points.first, point.demoWearMm == 0.6 else {
            throw FormIssue(message: "主轴密封测点初始化失败。")
        }
        let field: FieldInspectionSnapshot = try await api.get("monitoring/field-inspection")
        guard field.hydraulic.count == 9, field.vibration.count == 5,
              field.gauges.count == 3, field.auxiliary.count == 7,
              field.vibration.allSatisfy({ $0.samples.count > 1 }),
              field.hydraulic[0].abnormal, !field.hydraulic[1].abnormal,
              field.auxiliary[4].abnormal else {
            throw FormIssue(message: "现场巡检监测配置或阈值判断失败。")
        }

        let measuredAt = LocalClock.format(.now.addingTimeInterval(-3600))
        let payload = InspectionPayload(requestKey: UUID().uuidString, pointId: point.id, measuredAt: measuredAt,
                                        value: 4.1, abnormal: true, description: "原生应用自检：主轴密封渗漏", photo: nil)
        let reported: Inspection = try await api.send("inspections", method: "POST", payload: payload)
        let retry: Inspection = try await api.send("inspections", method: "POST", payload: payload)
        guard let defectID = reported.defectId, reported.status == .pending, retry.id == reported.id else {
            throw FormIssue(message: "异常巡检提交或重试失败。")
        }

        let path = "defects/\(defectID)"
        let detail: Defect = try await api.get(path)
        guard let spare = detail.spares.first, detail.checklist != nil else {
            throw FormIssue(message: "备件或作业检查表未加载。")
        }
        var plan = Plan()
        plan.severity = "moderate"
        plan.priority = "P2"
        plan.shutdown = true
        plan.shutdownScope = "01 号机组"
        plan.shutdownStart = LocalClock.format(.now.addingTimeInterval(-1800))
        plan.shutdownEnd = LocalClock.format()
        plan.plannedStart = plan.shutdownStart
        plan.plannedEnd = plan.shutdownEnd
        let savedPlan: Plan = try await api.send(path + "/plan", method: "PUT", payload: plan)
        guard savedPlan == plan else { throw FormIssue(message: "检修计划未完整保存。") }

        let repair = Repair(result: "更换主轴密封件", retestAt: LocalClock.format(), retestValue: 0.7,
                            conclusion: "复测合格", spareCode: spare.code, quantity: 1, archiveNote: "原生应用验证")
        let savedRepair: ChangeResult = try await api.send(path + "/repair", method: "PUT", payload: repair)
        let archive: ChangeResult = try await api.post(path + "/archive")
        guard savedRepair.status == .inProgress, archive.status == .archived else {
            throw FormIssue(message: "维修状态未正确流转。")
        }
        let reopened = try await runtime.start(database: database, historyOnly: true)
        let history: Equipment = try await reopened.get("equipment/" + demoCode)
        guard let result = history.history.first(where: { $0.id == reported.id }),
              result.status == .archived, result.repair?.retestValue == 0.7, result.repair?.quantity == 1 else {
            throw FormIssue(message: "重开后未找到归档与换件记录。")
        }

        let imported = try await runtime.start(database: directory.appending(path: "imported.sqlite"),
                                               historyOnly: true, importFrom: database.path(percentEncoded: false))
        let migrated: Defect = try await imported.get(path)
        guard migrated.status == .archived, migrated.plan == plan,
              migrated.events.map(\.action) == ["reported", "plan_saved", "repair_saved", "archived"] else {
            throw FormIssue(message: "导入后未找到完整的归档和处理记录。")
        }
    }
}
