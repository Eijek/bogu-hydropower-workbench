import AppKit
import SwiftUI
import WebKit

// 0.1.20 中央水球：直接复用同项目水球页面的 WebGL 渲染，保证与设计一致
// 1.1.8 水球常驻整个工作台底层：showDial 为 true 时显示蓝色仪表盘圆环与读数（首页），
// 为 false 时圆环渐隐、读数隐藏，只留水波流动（其他界面作背景）
struct WaterBallWeb: NSViewRepresentable {
    var showDial: Bool = true
    /// 1.1.12 每次自增表示请求一次仪表盘弧形扫出；初始值 0 不触发。
    var sweepToken: Int = 0
    /// 扫出开始前的延迟（毫秒），用于等水球先入场。
    var sweepDelay: Double = 400

    final class Coordinator {
        var applied: Bool?
        var appliedSweep = 0
        weak var web: WKWebView?

        /// 首次加载时网页脚本可能还没执行完，轮询到 beginHydroSweep 可用再调用。
        func triggerSweep(delay: Double, retries: Int = 0) {
            guard let web else { return }
            web.evaluateJavaScript("typeof window.beginHydroSweep === 'function'") { result, _ in
                if (result as? Bool) == true {
                    web.evaluateJavaScript("window.beginHydroSweep(\(Int(delay)))", completionHandler: nil)
                } else if retries < 40 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        self.triggerSweep(delay: delay, retries: retries + 1)
                    }
                }
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private static func stateScript(_ showDial: Bool) -> String {
        "window.hydroDial = \(showDial ? 1 : 0); document.documentElement.classList.toggle('hide-readout', \(showDial ? "false" : "true"));"
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.suppressesIncrementalRendering = false
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.styleScript + Self.stateScript(showDial),
                         injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
        context.coordinator.applied = showDial
        context.coordinator.appliedSweep = sweepToken
        let web = WKWebView(frame: .zero, configuration: configuration)
        context.coordinator.web = web
        web.wantsLayer = true
        web.layer?.backgroundColor = NSColor(calibratedRed: 0.031, green: 0.071, blue: 0.106, alpha: 1).cgColor
        web.allowsMagnification = false
        web.allowsBackForwardNavigationGestures = false
        if let url = Bundle.main.url(forResource: "water-ball", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return web
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.web = nsView
        if coordinator.applied != showDial {
            coordinator.applied = showDial
            nsView.evaluateJavaScript(Self.stateScript(showDial), completionHandler: nil)
        }
        if coordinator.appliedSweep != sweepToken {
            coordinator.appliedSweep = sweepToken
            coordinator.triggerSweep(delay: sweepDelay)
        }
    }

    private static let styleScript = """
    (() => {
      const style = document.createElement('style');
      style.textContent = `
        html, body { overflow: hidden !important; background: #08121B !important; }
        .dock, .panel, .panel-backdrop, .fallback { display: none !important; }
        .ball-readout { pointer-events: none !important; transition: opacity 0.5s ease; }
        .hide-readout .ball-readout { opacity: 0 !important; }
        * { -webkit-user-select: none !important; cursor: default !important; }
      `;
      document.head.appendChild(style);
    })();
    """
}
