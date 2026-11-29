import SwiftUI

// 0.1.20 按 Figma 八页重构：深色令牌与共用组件
extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Theme {
    static let page = Color(hex: 0x08121B)
    static let pageEdge = Color(hex: 0x0B141D)
    static let panel = Color(hex: 0x0E1B26)
    static let raised = Color(hex: 0x142635)
    static let line = Color(hex: 0x1C2A36)
    static let blue = Color(hex: 0x0868F7)
    static let cyan = Color(hex: 0x0BEAFA)
    static let danger = Color(hex: 0xC24045)
    static let warning = Color(hex: 0xD89B2C)
    static let ok = Color(hex: 0x2FBF7F)
    static let text = Color(hex: 0xE8EEF5)
    static let text2 = Color(hex: 0x8FA3B5)
    static let text3 = Color(hex: 0x5F7488)
    static let radius: CGFloat = 12
}

func clockText(_ raw: String?) -> String {
    guard let raw, !raw.isEmpty else { return "—" }
    let value = String(raw.prefix(16)).replacingOccurrences(of: "T", with: " ")
    return value.count > 11 ? String(value.dropFirst(5)) : value
}

func demoTime(_ raw: String?) -> String { String(clockText(raw)) }

// MARK: - 卡片

struct Card<Content: View>: View {
    var title: String?
    var note: String?
    /// Figma 卡片标题左侧的系统图标；设置后不再绘制左侧色条。
    var icon: String?
    /// Figma 卡片标题右侧的进入箭头。
    var chevron: Bool
    var accent: Color
    var fillHeight: Bool
    /// 整卡点击动作；设置后点击卡片任意空白处即可触发，卡片内的按钮优先响应。
    var action: (() -> Void)?
    let content: Content

    init(_ title: String? = nil, note: String? = nil, icon: String? = nil,
         accent: Color = Theme.blue, chevron: Bool = false,
         fillHeight: Bool = false,
         action: (() -> Void)? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.icon = icon
        self.accent = accent
        self.chevron = chevron
        self.fillHeight = fillHeight
        self.action = action
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(spacing: 8) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(accent)
                    } else {
                        RoundedRectangle(cornerRadius: 1.5).fill(accent).frame(width: 3, height: 13)
                    }
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                    Spacer(minLength: 8)
                    if let note {
                        Text(note).font(.system(size: 10)).foregroundStyle(Theme.text3)
                    }
                    if chevron {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Theme.text3)
                    }
                }
            }
            content
        }
        // 1.1.21 顶部单独加到 18pt，避免标题行贴上边缘；左右与底部保持 15pt
        .padding(.top, 18)
        .padding(.horizontal, 15)
        .padding(.bottom, 15)
        .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
        .contentShape(.rect(cornerRadius: Theme.radius))
        // 1.1.18：恢复 1.1.11 记载的整卡点击写法。此前漂移成 .background 上的 onTapGesture，
        // 与 LiquidGlassCard 的 DragGesture 叠加后收不到事件；action 为 nil 时用 .subviews 让附加手势失效。
        .simultaneousGesture(
            TapGesture().onEnded { action?() },
            including: action == nil ? .subviews : .all
        )
        .liquidGlassCard()
    }
}

// MARK: - 卡片入场序列（1.1.13）

/// 页面级发号器：进入页面后 0.5s 内登记（onAppear）的卡片按次序发号，之后出现的卡片不再参与错峰。
final class CardEntranceSequencer {
    private let start = Date()
    private var count = 0

    func takeIndex() -> Int? {
        guard Date().timeIntervalSince(start) < 0.5 else { return nil }
        defer { count += 1 }
        return count
    }
}

private struct CardEntranceKey: EnvironmentKey {
    static let defaultValue: CardEntranceSequencer? = nil
}

extension EnvironmentValues {
    var cardEntrance: CardEntranceSequencer? {
        get { self[CardEntranceKey.self] }
        set { self[CardEntranceKey.self] = newValue }
    }
}

/// 挂在页面容器上，页面内的液态玻璃卡片按出现顺序依次弹出；首页关闭，由首页自己的入场编排负责。
struct CardEntranceStagger: ViewModifier {
    var enabled: Bool
    @State private var sequencer = CardEntranceSequencer()

    func body(content: Content) -> some View {
        content.environment(\.cardEntrance, enabled ? sequencer : nil)
    }
}

extension View {
    func cardEntranceStagger(enabled: Bool = true) -> some View {
        modifier(CardEntranceStagger(enabled: enabled))
    }
}

/// 1.1.8：全站卡片统一液态玻璃，按下时缩小、松开时弹簧回弹。
/// 用 simultaneousGesture 只观察按压状态，不吞掉卡片内按钮、列表、输入框的点击。
struct LiquidGlassCard: ViewModifier {
    var cornerRadius: CGFloat
    var tint: Color
    @State private var pressed = false
    /// 1.1.13：入场时先透明缩小，再按页面内序号错峰弹出。
    @State private var entered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.cardEntrance) private var entrance

    private var waitingEntrance: Bool {
        entrance != nil && !entered && !reduceMotion
    }

    func body(content: Content) -> some View {
        content
            .glassEffect(.regular.tint(tint.opacity(0.06)), in: .rect(cornerRadius: cornerRadius))
            .overlay {
                // 1.1.18 边缘折射外层：顶部最亮、向下迅速衰减的亮边，轻微模糊让高光不呈硬线
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(
                        LinearGradient(stops: [
                            .init(color: .white.opacity(0.60), location: 0.00),
                            .init(color: .white.opacity(0.14), location: 0.45),
                            .init(color: .white.opacity(0.10), location: 0.72),
                            .init(color: .white.opacity(0.18), location: 1.00)
                        ], startPoint: .top, endPoint: .bottom),
                        lineWidth: 0.9)
                    .blur(radius: 0.3)
                    .allowsHitTesting(false)
            }
            .overlay {
                // 1.1.18 边缘折射内层：内缩 1pt 的顶部高光，模拟玻璃内侧的折射亮带
                RoundedRectangle(cornerRadius: cornerRadius)
                    .inset(by: 1)
                    .stroke(LinearGradient(colors: [.white.opacity(0.26), .clear],
                                           startPoint: .top, endPoint: .center),
                            lineWidth: 1.1)
                    .blur(radius: 1.3)
                    .allowsHitTesting(false)
            }
            // 1.1.18 中性暗影：参照图没有彩色光晕，卡片靠亮边勾勒轮廓，这里只做与背景的分离
            .shadow(color: .black.opacity(0.28), radius: 10, x: 0, y: 4)
            .scaleEffect(pressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.45), value: pressed)
            .scaleEffect(waitingEntrance ? 0.92 : 1)
            .opacity(waitingEntrance ? 0 : 1)
            .onAppear(perform: enter)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !pressed { pressed = true } }
                    .onEnded { _ in pressed = false }
            )
    }

    /// 取到序号后按 55ms 间隔延迟弹出，上限 0.4s；未取到号（页面已稳定）直接显示。
    private func enter() {
        guard let entrance, !entered else { return }
        if reduceMotion { entered = true; return }
        guard let index = entrance.takeIndex() else { entered = true; return }
        let delay = min(Double(index) * 0.055, 0.4)
        // 延后一帧再改状态，避免和页面插入处在同一个事务里被吞掉
        DispatchQueue.main.async {
            withAnimation(.spring(duration: 0.45, bounce: 0.26).delay(delay)) {
                entered = true
            }
        }
    }
}


extension View {
    func liquidGlassCard(cornerRadius: CGFloat = Theme.radius, tint: Color = Theme.blue) -> some View {
        modifier(LiquidGlassCard(cornerRadius: cornerRadius, tint: tint))
    }
}

struct Tag: View {
    let text: String
    var color: Color = Theme.text2

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 0.6))
    }
}

struct StatusPill: View {
    let status: RecordStatus

    private var color: Color {
        switch status {
        case .normal: Theme.ok
        case .pending: Theme.warning
        case .inProgress: Theme.blue
        case .archived: Theme.blue
        }
    }

    var body: some View {
        Tag(text: status.label, color: color)
    }
}

struct KeyValueRow: View {
    let key: String
    let value: String
    var valueColor: Color = Theme.text

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key).font(.system(size: 11)).foregroundStyle(Theme.text2)
            Spacer(minLength: 8)
            Text(value).font(.system(size: 11, weight: .medium)).foregroundStyle(valueColor).monospacedDigit()
        }
    }
}

struct CheckLine: View {
    let text: String
    var checked: Bool = true

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .font(.system(size: 12)).foregroundStyle(checked ? Theme.blue : Theme.text3)
            Text(text).font(.system(size: 11)).foregroundStyle(checked ? Theme.text : Theme.text2)
            Spacer(minLength: 0)
        }
    }
}

struct SearchBox: View {
    @Binding var text: String
    var placeholder: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 10)).foregroundStyle(Theme.text3)
            TextField("", text: $text, prompt: Text(placeholder))
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(Theme.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
    }
}

struct SectionTabs: View {
    let items: [String]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 18) {
            ForEach(items, id: \.self) { item in
                Button { selection = item } label: {
                    VStack(spacing: 5) {
                        Text(item)
                            .font(.system(size: 11, weight: selection == item ? .semibold : .regular))
                            .foregroundStyle(selection == item ? Theme.text : Theme.text2)
                        Rectangle()
                            .fill(selection == item ? Theme.blue : .clear)
                            .frame(height: 2)
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }
}

struct RingMetric: View {
    let label: String
    let value: String
    let unit: String
    let progress: Double
    var color: Color = Theme.cyan
    var size: CGFloat = 72

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle().stroke(Theme.line, lineWidth: 6)
                Circle()
                    .trim(from: 0, to: max(0.03, min(1, progress)))
                    .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text).monospacedDigit()
                    .overlay(alignment: .bottom) {
                        if !unit.isEmpty {
                            Text(unit)
                                .font(.system(size: 7, weight: .medium))
                                .foregroundStyle(Theme.text2)
                                .fixedSize()
                                .offset(y: 8)
                        }
                    }
            }
            .frame(width: size, height: size)
            Text(label).font(.system(size: 10)).foregroundStyle(Theme.text2)
        }
    }
}

struct FlowStep: View {
    let icon: String
    let title: String
    var color: Color = Theme.blue

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(color.opacity(0.14), in: Circle())
                .overlay(Circle().strokeBorder(color.opacity(0.35), lineWidth: 1))
            Text(title).font(.system(size: 10)).foregroundStyle(Theme.text2).lineLimit(1)
        }
    }
}

struct FlowArrow: View {
    var body: some View {
        Image(systemName: "arrow.right").font(.system(size: 9)).foregroundStyle(Theme.text3)
    }
}

// MARK: - 机组示意

struct DiagramMarker: Identifiable {
    let id = UUID()
    let text: String
    let x: CGFloat
    let y: CGFloat
    var color: Color = Theme.cyan
}

struct MarkerChip: View {
    let text: String
    var color: Color = Theme.cyan

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 8))
            Text(text).font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Theme.raised, in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.5), lineWidth: 0.8))
    }
}

struct TurbineSchematic: View {
    var markers: [DiagramMarker] = []

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                RoundedRectangle(cornerRadius: Theme.radius)
                    .fill(LinearGradient(colors: [Theme.pageEdge, Theme.page], startPoint: .top, endPoint: .bottom))
                Canvas { context, canvas in
                    draw(context: &context, size: canvas)
                }
                ForEach(markers) { marker in
                    MarkerChip(text: marker.text, color: marker.color)
                        .position(x: marker.x * size.width, y: marker.y * size.height)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).strokeBorder(Theme.line))
        }
    }

    private func draw(context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let steel = Color(hex: 0x16242F)
        let edge = Color(hex: 0x3B5567)
        let center = CGPoint(x: w * 0.44, y: h * 0.58)
        let radius = min(w, h) * 0.24

        for index in 1..<7 {
            let x = w * CGFloat(index) / 7
            var grid = Path()
            grid.move(to: CGPoint(x: x, y: h * 0.06))
            grid.addLine(to: CGPoint(x: x, y: h * 0.94))
            context.stroke(grid, with: .color(Theme.line.opacity(0.55)), lineWidth: 0.6)
        }
        for index in 1..<5 {
            let y = h * CGFloat(index) / 5
            var grid = Path()
            grid.move(to: CGPoint(x: w * 0.06, y: y))
            grid.addLine(to: CGPoint(x: w * 0.94, y: y))
            context.stroke(grid, with: .color(Theme.line.opacity(0.4)), lineWidth: 0.6)
        }

        let casing = CGRect(x: center.x - radius * 1.45, y: center.y - radius * 1.2,
                            width: radius * 2.9, height: radius * 2.4)
        context.fill(Path(ellipseIn: casing), with: .color(steel))
        context.stroke(Path(ellipseIn: casing), with: .color(edge), lineWidth: 2)
        context.stroke(Path(ellipseIn: casing.insetBy(dx: 14, dy: 12)),
                       with: .color(edge.opacity(0.55)), lineWidth: 1)

        let water = CGRect(x: center.x - radius * 1.3, y: center.y + radius * 0.1,
                           width: radius * 2.6, height: radius * 0.9)
        context.fill(Path(water), with: .linearGradient(
            Gradient(colors: [Theme.blue.opacity(0.38), Theme.cyan.opacity(0.16)]),
            startPoint: CGPoint(x: water.minX, y: water.midY),
            endPoint: CGPoint(x: water.maxX, y: water.midY)))

        let runner = CGRect(x: center.x - radius * 0.62, y: center.y - radius * 0.62,
                            width: radius * 1.24, height: radius * 1.24)
        context.fill(Path(ellipseIn: runner), with: .color(Color(hex: 0x0C1822)))
        context.stroke(Path(ellipseIn: runner), with: .color(Theme.cyan.opacity(0.65)), lineWidth: 1.4)

        for index in 0..<12 {
            let angle = Double(index) * .pi / 6
            var blade = Path()
            blade.move(to: CGPoint(x: center.x + cos(angle) * radius * 0.14,
                                   y: center.y + sin(angle) * radius * 0.14))
            blade.addLine(to: CGPoint(x: center.x + cos(angle) * radius * 0.56,
                                      y: center.y + sin(angle) * radius * 0.56))
            context.stroke(blade, with: .color(Theme.cyan.opacity(0.75)),
                           style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        context.fill(Path(ellipseIn: CGRect(x: center.x - radius * 0.16, y: center.y - radius * 0.16,
                                            width: radius * 0.32, height: radius * 0.32)),
                     with: .color(Color(hex: 0x1D3446)))

        var shaft = Path()
        shaft.addRect(CGRect(x: center.x - radius * 0.075, y: h * 0.16,
                             width: radius * 0.15, height: center.y - h * 0.16))
        context.fill(shaft, with: .color(Color(hex: 0x22323F)))
        context.stroke(shaft, with: .color(edge), lineWidth: 1)

        let generator = CGRect(x: center.x - radius * 0.36, y: h * 0.1,
                               width: radius * 0.72, height: h * 0.14)
        context.fill(Path(roundedRect: generator, cornerRadius: 8), with: .color(Color(hex: 0x1A2A37)))
        context.stroke(Path(roundedRect: generator, cornerRadius: 8), with: .color(edge), lineWidth: 1)

        var draft = Path()
        draft.move(to: CGPoint(x: center.x - radius * 0.62, y: center.y + radius * 0.5))
        draft.addLine(to: CGPoint(x: center.x + radius * 0.62, y: center.y + radius * 0.5))
        draft.addLine(to: CGPoint(x: center.x + radius * 0.95, y: h * 0.94))
        draft.addLine(to: CGPoint(x: center.x - radius * 0.95, y: h * 0.94))
        draft.closeSubpath()
        context.fill(draft, with: .linearGradient(
            Gradient(colors: [Theme.blue.opacity(0.3), Theme.cyan.opacity(0.08)]),
            startPoint: CGPoint(x: center.x, y: center.y + radius * 0.5),
            endPoint: CGPoint(x: center.x, y: h)))
        context.stroke(draft, with: .color(edge), lineWidth: 1)
    }
}

struct SealIllustration: View {
    var body: some View {
        Canvas { context, size in
            let x = size.width / 174, y = size.height / 84
            func rect(_ a: Double, _ b: Double, _ w: Double, _ h: Double) -> Path {
                Path(CGRect(x: a * x, y: b * y, width: w * x, height: h * y))
            }
            context.fill(rect(13, 20, 147, 44), with: .color(Theme.blue.opacity(0.12)))
            context.stroke(rect(13, 20, 147, 44), with: .color(Theme.blue.opacity(0.4)))
            context.fill(rect(20, 29, 132, 26), with: .color(Theme.page))
            context.fill(rect(7, 39, 159, 7), with: .color(Theme.blue.opacity(0.42)))
            for start in [62.0, 88.0] {
                context.fill(rect(start, 22, 14, 40), with: .color(Theme.cyan.opacity(0.35)))
                context.stroke(rect(start, 22, 14, 40), with: .color(Theme.cyan))
            }
        }
    }
}

// MARK: - 水球主视觉（0.1.20 虚拟数据占位）

struct WaterSphere: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Bubble: Identifiable {
        let id: Int
        let x: CGFloat
        let y: CGFloat
        let radius: CGFloat
        let speed: Double
    }

    private var bubbles: [Bubble] {
        var items: [Bubble] = []
        for index in 0..<10 {
            let x = CGFloat(0.2 + Double(index % 5) * 0.14)
            let y = CGFloat(Double((index * 37) % 100) / 100)
            let radius = CGFloat(3 + (index * 5) % 7)
            let speed = 0.02 + Double(index % 4) * 0.007
            items.append(Bubble(id: index, x: x, y: y, radius: radius, speed: speed))
        }
        return items
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: reduceMotion)) { timeline in
            let raw = timeline.date.timeIntervalSinceReferenceDate
            let phase = raw.truncatingRemainder(dividingBy: 12) / 12 * Double.pi * 2
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Theme.cyan.opacity(0.2), Theme.blue.opacity(0.06), .clear],
                                             center: .center, startRadius: side * 0.1, endRadius: side * 0.64))
                        .frame(width: side * 1.36, height: side * 1.36)
                    ZStack {
                        Circle().fill(RadialGradient(colors: [Color(hex: 0x2A7FA8), Color(hex: 0x0E3B58), Color(hex: 0x050F1A)],
                                                     center: UnitPoint(x: 0.38, y: 0.3),
                                                     startRadius: side * 0.02, endRadius: side * 0.6))
                        Circle()
                            .fill(AngularGradient(colors: [.clear, Theme.cyan.opacity(0.1), .clear,
                                                           Theme.blue.opacity(0.1), .clear],
                                                  center: .center,
                                                  angle: .radians(phase)))
                        Circle()
                            .fill(RadialGradient(colors: [Theme.cyan.opacity(0.16), .clear],
                                                 center: .center, startRadius: 0, endRadius: side * 0.46))
                        Canvas { context, size in
                            context.clip(to: Path(ellipseIn: CGRect(origin: .zero, size: size)))
                            for band in 0..<7 {
                                var path = Path()
                                let base = size.height * (0.16 + Double(band) * 0.11)
                                path.move(to: CGPoint(x: 0, y: base))
                                var x = 0.0
                                while x <= size.width {
                                    let ratio = x / size.width
                                    let wave = sin(ratio * .pi * 2.2 + phase + Double(band) * 0.8) * size.height * 0.028
                                        + sin(ratio * .pi * 4.7 - phase * 0.6) * size.height * 0.01
                                    path.addLine(to: CGPoint(x: x, y: base + wave))
                                    x += 3
                                }
                                context.stroke(path,
                                               with: .color(Theme.cyan.opacity(0.1 + Double(band % 3) * 0.04)),
                                               lineWidth: 1.2)
                            }
                            for ring in 0..<4 {
                                let inset = size.width * (0.12 + Double(ring) * 0.07)
                                let rect = CGRect(x: inset,
                                                  y: inset + sin(phase + Double(ring)) * 6,
                                                  width: size.width - inset * 2,
                                                  height: size.height - inset * 2)
                                context.stroke(Path(ellipseIn: rect), with: .color(Theme.cyan.opacity(0.07)), lineWidth: 1)
                            }
                        }
                        .frame(width: side, height: side)
                        ForEach(bubbles) { bubble in
                            let progress = (raw * bubble.speed + bubble.y).truncatingRemainder(dividingBy: 1)
                            Circle()
                                .fill(.white.opacity(0.14))
                                .frame(width: bubble.radius, height: bubble.radius)
                                .position(x: bubble.x * side,
                                          y: side * (0.24 + CGFloat(progress) * 0.66))
                        }
                        Ellipse()
                            .fill(RadialGradient(colors: [.white.opacity(0.32), .clear], center: .center,
                                                 startRadius: 0, endRadius: side * 0.2))
                            .frame(width: side * 0.5, height: side * 0.22)
                            .rotationEffect(.degrees(-26))
                            .offset(x: -side * 0.16, y: -side * 0.29)
                            .blur(radius: 8)
                        Circle().strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.45), .clear, Theme.cyan.opacity(0.7)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1.2)
                    }
                    .frame(width: side, height: side)
                    .clipShape(Circle())
                    .shadow(color: Theme.cyan.opacity(0.3), radius: 44)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: - 月历

struct MiniCalendar: View {
    var month: Date
    var marked: Set<Int> = []
    @Binding var selection: Int?
    var onSelect: ((Int) -> Void)?
    @State private var offset = 0

    init(month: Date = .now, marked: Set<Int> = [], selection: Binding<Int?>? = nil,
         onSelect: ((Int) -> Void)? = nil) {
        self.month = month
        self.marked = marked
        self._selection = selection ?? .constant(nil)
        self.onSelect = onSelect
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = LocalClock.zone
        calendar.firstWeekday = 2
        return calendar
    }

    private var monthDate: Date {
        calendar.date(byAdding: .month, value: offset, to: month) ?? month
    }

    private var cells: [Int?] {
        guard let range = calendar.range(of: .day, in: .month, for: monthDate),
              let first = calendar.date(from: calendar.dateComponents([.year, .month], from: monthDate)) else {
            return []
        }
        let weekday = calendar.component(.weekday, from: first)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var values: [Int?] = Array(repeating: nil, count: leading)
        values.append(contentsOf: range.map { Optional($0) })
        return values
    }

    private var title: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = LocalClock.zone
        formatter.dateFormat = "yyyy年MM月"
        return formatter.string(from: monthDate)
    }

    private var active: Int? { selection }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button { offset -= 1 } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 28, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.text2)
                Spacer()
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text)
                Spacer()
                Button { offset += 1 } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 28, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.text2)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 3) {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { day in
                    Text(day).font(.system(size: 9)).foregroundStyle(Theme.text3)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        Button {
                            selection = day
                            onSelect?(day)
                        } label: {
                            Text("\(day)")
                                .font(.system(size: 10, weight: active == day ? .bold : .regular))
                                .foregroundStyle(active == day ? .white : (marked.contains(day) ? Theme.cyan : Theme.text2))
                                .frame(maxWidth: .infinity, minHeight: 21)
                                .background(active == day ? Theme.blue : .clear, in: RoundedRectangle(cornerRadius: 5))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: 21)
                    }
                }
            }
        }
    }
}
