import AppKit
import SwiftUI

enum Destination: String, CaseIterable, Identifiable {
    case dashboard = "工作台"
    case ledger = "设备台账与维修履历"
    case monitoring = "状态监测与定期巡检"
    case triage = "缺陷研判与应急协同"
    case scheduling = "检修排程与派工"
    case field = "现场作业与验收"
    case spares = "备件与换新管理"
    case knowledge = "SOP · 知识库与维修复盘"

    var id: String { rawValue }

    /// 左栏只保留 3 个入口，其余页面（含缺陷研判）从页内跳转进入。
    static let railCases: [Destination] = [.dashboard, .monitoring, .ledger]

    /// 非左栏入口的页面按 Figma 设计作为子界面：隐藏左栏、左上角显示返回键。
    var isSubPage: Bool { !Self.railCases.contains(self) }

    var icon: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .ledger: "doc.text"
        case .monitoring: "waveform.path.ecg"
        case .triage: "hexagon"
        case .scheduling: "calendar"
        case .field: "wrench.and.screwdriver"
        case .spares: "cube.box"
        case .knowledge: "book"
        }
    }
}

// RepairForm 等既有视图沿用的强调色
let brand = Theme.blue
let issueColor = Theme.warning

@MainActor @Observable final class WorkbenchStore {
    let backend = BackendRuntime()
    var api: API?
    var equipment: Equipment?
    var fieldInspection: FieldInspectionSnapshot?
    var defect: Defect?
    var checklists: [Checklist] = []
    var selection: Destination = .dashboard
    /// 子界面返回栈：页内跳转时压栈，返回键出栈。
    private(set) var backStack: [Destination] = []
    var defectID: Int?
    var issue: String?
    var booting = false
    var lastSync: Date?
    var showInspection = false
    var showRepair = false
    /// 1.1.30 状态监测页当前标签，提到 store 以便键盘快捷键跨页设置。
    var monitoringTab = "运行监测"

    var activeRecord: Inspection? {
        defect?.inspection ?? equipment?.history.first { $0.defectId == defectID }
    }

    var syncLabel: String {
        guard let lastSync else { return "—" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = LocalClock.zone
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: lastSync)
    }

    func start() async {
        guard !booting else { return }
        if api != nil { await refresh(); return }
        booting = true
        defer { booting = false }
        do {
            let environment = ProcessInfo.processInfo.environment
            let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
                .appending(path: "cn.hydropower.maintenance.Workbench", directoryHint: .isDirectory)
            let database = environment["HWM_MAC_DATABASE"].map { URL(fileURLWithPath: $0) }
                ?? base.appending(path: "maintenance.sqlite")
            api = try await backend.start(database: database, importFrom: environment["HWM_IMPORT_DB"])
            await refresh()
        } catch { issue = error.localizedDescription }
    }

    func refresh() async {
        guard let api else { return }
        do {
            let loaded: Equipment = try await api.get("equipment/" + demoCode)
            equipment = loaded
            fieldInspection = try await api.get("monitoring/field-inspection")
            if defectID == nil || !loaded.history.contains(where: { $0.defectId == defectID }) {
                defectID = loaded.lastDefect?.defectId
            }
            if let id = defectID {
                defect = try? await api.get("defects/\(id)")
            } else {
                defect = nil
            }
            checklists = (try? await api.get("checklists")) ?? []
            lastSync = .now
            issue = nil
        } catch { issue = error.localizedDescription }
    }

    func selectDefect(_ id: Int) async {
        defectID = id
        guard let api else { return }
        do {
            defect = try await api.get("defects/\(id)")
            issue = nil
        } catch { issue = error.localizedDescription }
    }

    func savePlan(_ plan: Plan) async throws -> Plan {
        guard let api, let defectID else { throw FormIssue(message: "尚未选择缺陷。") }
        let saved: Plan = try await api.send("defects/\(defectID)/plan", method: "PUT", payload: plan)
        await refresh()
        return saved
    }

    /// 页内跳转：进入子界面，记录来源以便返回。
    func go(_ destination: Destination) {
        guard destination != selection else { return }
        backStack.append(selection)
        withAnimation(Self.pageSpring) { selection = destination }
    }

    /// 页面转场用的弹簧曲线。
    static let pageSpring: Animation = .spring(duration: 0.5, bounce: 0.15)

    /// 从设备台账「点击详情」进入缺陷研判子界面，并选中该设备最近的缺陷。
    func openTriageDetail() {
        if let id = equipment?.lastDefect?.defectId, id != defectID {
            Task { await selectDefect(id) }
        }
        go(.triage)
    }

    /// 左栏顶层切换：清空返回栈。
    func select(_ destination: Destination) {
        guard destination != selection else { return }
        backStack.removeAll()
        selection = destination
    }

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        withAnimation(Self.pageSpring) { selection = previous }
    }

    func openInspection() { showInspection = true }

    func openRepair() { showRepair = true }

    /// 1.1.36 演示快捷键：`·` 返回上一页；弹窗打开时交给弹窗自己处理。
    func backShortcut() {
        guard !showInspection, !showRepair else { return }
        goBack()
    }

    /// 1.1.31 演示快捷键：Q/W/E 依次切到导航胶囊三个一级入口。
    func navShortcut(_ key: String) {
        guard !showInspection, !showRepair else { return }
        let targets: [String: Destination] = ["q": .dashboard, "w": .monitoring, "e": .ledger]
        guard let destination = targets[key.lowercased()] else { return }
        select(destination)
    }

    /// 1.1.30 演示快捷键：3–7 依次切换状态监测页五个标签，不在该页时先跳转过去。
    func tabShortcut(_ key: Int) {
        guard !showInspection, !showRepair else { return }
        let tabs = ["运行监测", "趋势分析", "告警管理", "巡检管理", "设备履历"]
        guard key >= 3, key <= 7 else { return }
        monitoringTab = tabs[key - 3]
        if selection != .monitoring { go(.monitoring) }
    }

    /// 1.1.28 演示快捷键：1 进缺陷研判、2 进检修排程；已在目标页时再按返回工作台。
    func cardShortcut(_ key: Int) {
        guard !showInspection, !showRepair else { return }
        let target: Destination = key == 2 ? .scheduling : .triage
        if selection == target {
            backStack.removeAll()
            withAnimation(Self.pageSpring) { selection = .dashboard }
        } else {
            go(target)
        }
    }
}

struct WorkbenchView: View {
    @Bindable var store: WorkbenchStore
    @State private var selectedUnit = "01 号机组"
    @Namespace private var navGlass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 1.1.12 首页入场：水球是否已入场、卡片是否可以滑入，以及驱动网页弧形扫出的 token。
    @State private var ballEntered = false
    @State private var cardsIn = false
    @State private var sweepToken = 0
    @State private var entryRun = 0
    @State private var entryTask: Task<Void, Never>?
    private let units = ["01 号机组", "02 号机组"]

    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = LocalClock.zone
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            topBar
            content
        }
        // 三个主入口做成悬浮在左上角的液态玻璃胶囊；子界面按 Figma 设计不显示，改用返回键
        .overlay(alignment: .topLeading) {
            if !store.selection.isSubPage {
                navCapsule
                    .padding(.leading, 16)
                    .padding(.top, 3)
            }
        }
        .background { backdrop }
        .environment(\.timeZone, LocalClock.zone)
        .preferredColorScheme(.dark)
        .task { await store.start() }
        .onChange(of: store.selection) { _, new in
            // 离开首页时取消尚未执行的入场，并让卡片回到隐藏态；返回时由 Dashboard 的 onAppear 重新编排。
            if new != .dashboard {
                entryTask?.cancel()
                cardsIn = false
            }
        }
        .sheet(isPresented: $store.showInspection) { inspectionSheet }
        .sheet(isPresented: $store.showRepair) { repairSheet }
        .background {
            // 1.1.28/1.1.30 演示快捷键：无修饰键 1–7，零尺寸透明按钮只提供 key equivalent。
            ForEach(Array(1...7), id: \.self) { key in
                Button("") {
                    if key <= 2 { store.cardShortcut(key) } else { store.tabShortcut(key) }
                }
                .keyboardShortcut(KeyEquivalent(Character("\(key)")), modifiers: [])
                .opacity(0)
                .frame(width: 0, height: 0)
            }
            // 1.1.36 演示快捷键：`·` 返回上一页；同时注册英文输入法下的 ` 。
            ForEach(["`", "·"], id: \.self) { key in
                Button("") { store.backShortcut() }
                    .keyboardShortcut(KeyEquivalent(Character(key)), modifiers: [])
                    .opacity(0)
                    .frame(width: 0, height: 0)
            }
            // 1.1.31 演示快捷键：Q/W/E 切换顶部导航三个入口。
            ForEach(["q", "w", "e"], id: \.self) { key in
                Button("") { store.navShortcut(key) }
                    .keyboardShortcut(KeyEquivalent(Character(key)), modifiers: [])
                    .opacity(0)
                    .frame(width: 0, height: 0)
            }
        }
    }

    private static let topBarHeight: CGFloat = 52

    // 3D 水球作为全局背景常驻：首页对齐中列，其余界面居中放大、隐藏仪表盘圆环并略微调暗
    private var backdrop: some View {
        GeometryReader { geo in
            let onDashboard = store.selection == .dashboard
            // 首页首次进入时球从隐藏状态入场；其他界面与数据异常时作为背景始终可见
            let ballShown = !onDashboard || ballEntered || store.issue != nil
            let home = Dashboard.ballGeometry(in: geo.size, topInset: Self.topBarHeight)
            let side = onDashboard ? home.side : max(geo.size.height * 1.1, 1)
            let center = onDashboard ? home.center : CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                Theme.page
                Group {
                    if Bundle.main.url(forResource: "water-ball", withExtension: "html") != nil {
                        WaterBallWeb(showDial: onDashboard, sweepToken: sweepToken)
                    } else {
                        WaterSphere()
                    }
                }
                .frame(width: 1024, height: 1024)
                .scaleEffect((side / 900) * (ballShown ? 1 : 0.9))
                .frame(width: side, height: side)
                .clipped()
                .position(center)
                .opacity(ballShown ? 1 : 0)
                Color.black.opacity(onDashboard ? 0 : 0.35)
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.1), value: onDashboard)
            .animation(reduceMotion ? nil : .spring(duration: 0.75, bounce: 0.12), value: ballEntered)
        }
        .allowsHitTesting(false)
    }

    // 1.1.17 玻璃只做视觉层（不参与命中测试），按钮单独一层叠在上面，避免合并后的玻璃吞掉点击。
    // 选中高亮靠 glassEffectID + matchedGeometry 在入口间变形移动。
    private var navCapsule: some View {
        GlassEffectContainer(spacing: 8) {
            ZStack {
                navGlassLayer
                    .allowsHitTesting(false)
                navHitLayer
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.2), value: store.selection)
    }

    /// 导航胶囊的玻璃外观：图标 + 三块玻璃合成一条胶囊 + 选中气泡 + 边缘亮边 + 外缘柔光，只负责视觉。
    private var navGlassLayer: some View {
        HStack(spacing: 0) {
            ForEach(Destination.railCases) { destination in
                let selected = store.selection == destination
                Image(systemName: destination.icon)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.62))
                    .frame(width: 44, height: 44)
                    .background {
                        if selected {
                            // 1.1.16 参考视频：柔边圆形气泡 = 玻璃圆 + 白色径向柔光
                            Circle()
                                .fill(.clear)
                                .frame(width: 38, height: 38)
                                .glassEffect(.regular.tint(Color.white.opacity(0.30)), in: .circle)
                                .glassEffectID("navSelection", in: navGlass)
                                .glassEffectTransition(.matchedGeometry)
                                .overlay {
                                    Circle()
                                        .fill(RadialGradient(
                                            colors: [.white.opacity(0.38), .white.opacity(0.10), .clear],
                                            center: .center, startRadius: 0, endRadius: 21))
                                        .blur(radius: 5)
                                }
                        }
                    }
                    .glassEffect(.regular.tint(Color(red: 0.42, green: 0.68, blue: 0.95).opacity(0.14)), in: .capsule)
                    .glassEffectUnion(id: "navPill", namespace: navGlass)
            }
        }
        .overlay {
            // 1.1.16 边缘折射外层：上下渐变亮边，顶部最亮，轻微模糊让高光不呈硬线
            Capsule().strokeBorder(
                LinearGradient(colors: [.white.opacity(0.62), .white.opacity(0.10), .white.opacity(0.22)],
                               startPoint: .top, endPoint: .bottom),
                lineWidth: 0.9)
                .blur(radius: 0.4)
        }
        .overlay {
            // 1.1.16 边缘折射内层：内缩 1pt 的顶部高光，模拟玻璃内侧的折射亮带
            Capsule().inset(by: 1)
                .stroke(LinearGradient(colors: [.white.opacity(0.30), .clear],
                                       startPoint: .top, endPoint: .center),
                        lineWidth: 1.2)
                .blur(radius: 1.4)
        }
        // 1.1.15 外缘柔光：与胶囊同色的淡蓝光晕 + 黑色投影
        .shadow(color: Color(red: 0.42, green: 0.68, blue: 0.95).opacity(0.32), radius: 16, x: 0, y: 4)
        .shadow(color: .black.opacity(0.32), radius: 12, x: 0, y: 6)
    }

    /// 导航胶囊的命中层：透明按钮叠在玻璃之上，保证三个入口都能点到。
    private var navHitLayer: some View {
        HStack(spacing: 0) {
            ForEach(Destination.railCases) { destination in
                Button {
                    store.select(destination)
                } label: {
                    Color.clear
                        .frame(width: 44, height: 44)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(destination.rawValue)
                .accessibilityLabel(destination.rawValue)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            if store.selection.isSubPage {
                Button {
                    store.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .frame(width: 30, height: 30)
                        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
                }
                .buttonStyle(.plain)
                .help("返回")
                .accessibilityLabel("返回")
                .padding(.leading, 16)

                Text(store.selection.rawValue)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.text)
            } else {
                Text(productName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.leading, 150)
            }
            Spacer(minLength: 20)
            Menu {
                ForEach(units, id: \.self) { unit in
                    Button {
                        selectedUnit = unit
                    } label: {
                        if unit == selectedUnit {
                            Label(unit, systemImage: "checkmark")
                        } else {
                            Text(unit)
                        }
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Text(selectedUnit).font(.system(size: 12, weight: .medium))
                    Image(systemName: "chevron.down").font(.system(size: 9))
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 16).padding(.vertical, 6)
                .background(Theme.raised, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.line))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            Spacer(minLength: 20)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 5) {
                    Image(systemName: "clock").font(.system(size: 10))
                    Text(Self.clock.string(from: context.date))
                        .font(.system(size: 10)).monospacedDigit()
                }
                .foregroundStyle(Theme.text2)
            }
        }
        .padding(.horizontal, 20)
        .frame(height: Self.topBarHeight)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    @ViewBuilder private var content: some View {
        Group {
            if let equipment = store.equipment {
                page(equipment: equipment)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let issue = store.issue {
                ContentUnavailableView {
                    Label("数据尚未就绪", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(issue).textSelection(.enabled)
                } actions: {
                    Button("重试") { Task { await store.start() } }.buttonStyle(.glassProminent)
                }
            } else {
                ProgressView("正在准备本地数据…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 页面外层：子页缩小到 0.95；`go`/`goBack` 带动画切换时，首页放大淡出、子页由小放大淡入，返回时反向。
    /// 1.1.13：首页以外的页面卡片按出现顺序依次弹出，首页入场由 1.1.12 编排。
    private func page(equipment: Equipment) -> some View {
        let sub = store.selection.isSubPage
        return pageBody(equipment: equipment)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardEntranceStagger(enabled: store.selection != .dashboard)
            .scaleEffect(sub ? 0.95 : 1)
            .id(store.selection)
            .transition(.scale(scale: sub ? 0.6 : 1.08).combined(with: .opacity))
    }

    /// 1.1.12 首页入场：水球 → 仪表盘弧形扫出 → 卡片依次滑入。
    private func runEntry() {
        entryTask?.cancel()
        entryRun += 1
        let run = entryRun
        if reduceMotion {
            ballEntered = true
            cardsIn = true
            return
        }
        cardsIn = false
        if !ballEntered { ballEntered = true }
        // 水球先入场，0.4s 后网页开始弧形扫出；1.0s 后卡片开始滑入
        sweepToken += 1
        entryTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.0))
            guard !Task.isCancelled, run == entryRun, store.selection == .dashboard else { return }
            cardsIn = true
        }
    }

    @ViewBuilder private func pageBody(equipment: Equipment) -> some View {
        switch store.selection {
        case .dashboard: Dashboard(store: store, equipment: equipment, reveal: cardsIn, onEnter: runEntry)
        case .ledger: Ledger(store: store, equipment: equipment)
        case .monitoring: Monitoring(store: store, equipment: equipment)
        case .triage: Triage(store: store, equipment: equipment)
        case .scheduling: Scheduling(store: store, equipment: equipment)
        case .field: FieldWork(store: store, equipment: equipment)
        case .spares: Spares(store: store, equipment: equipment)
        case .knowledge: Knowledge(store: store, equipment: equipment)
        }
    }

    @ViewBuilder private var inspectionSheet: some View {
        if let api = store.api, let equipment = store.equipment {
            NavigationStack {
                InspectionForm(equipment: equipment, api: api, field: false) { id, _ in
                    store.showInspection = false
                    await store.refresh()
                    if let id {
                        await store.selectDefect(id)
                        store.go(.triage)
                    } else {
                        store.go(.ledger)
                    }
                }
                .navigationTitle("新建巡检单")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { store.showInspection = false }
                    }
                }
            }
            .frame(minWidth: 760, minHeight: 660)
            .preferredColorScheme(.dark)
        }
    }

    @ViewBuilder private var repairSheet: some View {
        if let api = store.api, let id = store.defect?.id ?? store.defectID {
            NavigationStack {
                RepairForm(id: id, api: api, field: false,
                           refreshed: { await store.refresh() },
                           openDesktop: { store.showRepair = false },
                           openHistory: { store.showRepair = false; store.go(.ledger) })
                    .navigationTitle("缺陷处理")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { store.showRepair = false }
                        }
                    }
            }
            .frame(minWidth: 900, minHeight: 720)
            .preferredColorScheme(.dark)
        }
    }
}
