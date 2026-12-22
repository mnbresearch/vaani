import AppKit
import WebKit
import VaaniCore

/// Shows a Mermaid flowchart. Mermaid is loaded from jsDelivr pinned to one
/// version with a Subresource Integrity hash, so a changed file is refused.
/// The diagram itself is rendered in this window and isn't sent anywhere.
@MainActor
final class FlowchartWindow: NSObject {
    static let shared = FlowchartWindow()
    private var window: NSWindow?
    private var web: WKWebView?
    private var code = ""
    struct Look { var theme: DiagramTheme = .vaani; var fontID = "system-rounded"; var handDrawn = false }
    var look = Look()

    static let sample = """
    flowchart TD
      A["Speak your idea"] --> B{"Vaani style"}
      B -->|Auto| C["Picks the best form"]
      B -->|Diagram & chart| D["Flowchart, pie, timeline…"]
      C --> E["Typed into your app"]
      D --> E
    """

    static let mermaidURL = "https://cdn.jsdelivr.net/npm/mermaid@13.0.0/dist/mermaid.min.js"
    static let mermaidSRI = "sha384-TxQHtmX41zT7+Usuq2Lc2q3Scx8O5jnvSSzQp9Gc4i6ikEsihcZ8gi3eLehP3b5F"

    func show(_ mermaid: String) {
        code = mermaid
        if window == nil {
            let config = WKWebViewConfiguration()
            let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 760, height: 560), configuration: config)
            let w = NSWindow(contentRect: web.frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = "Vaani Diagram"
            w.contentView = web
            w.isReleasedWhenClosed = false
            let bar = NSTitlebarAccessoryViewController()
            let stack = NSStackView(views: [
                NSButton(title: "Copy Mermaid", target: self, action: #selector(copyCode)),
                NSButton(title: "Save SVG…", target: self, action: #selector(saveSVG)),
                NSButton(title: "Open in Mermaid Live", target: self, action: #selector(openLive)),
            ])
            stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 8)
            bar.view = stack
            bar.layoutAttribute = .trailing
            w.addTitlebarAccessoryViewController(bar)
            self.window = w
            self.web = web
        }
        window?.title = "Vaani · " + (AIPrompt.diagramKind(mermaid) ?? "Diagram")
        web?.loadHTMLString(Self.page(for: mermaid, look: look), baseURL: URL(string: "https://vaani.local/"))
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Mermaid settings for a look. The Vaani theme uses the app icon's
    /// saffron-to-violet palette.
    static func mermaidConfig(_ look: Look, dark: Bool) -> [String: Any] {
        var cfg: [String: Any] = ["startOnLoad": false, "securityLevel": "strict"]
        var vars: [String: Any] = ["fontFamily": Typography.cssStack(look.fontID), "fontSize": "15px"]
        switch look.theme {
        case .vaani:
            cfg["theme"] = "base"
            let ink = dark ? "#F4F1FF" : "#2B2140"
            vars.merge([
                "background": dark ? "#17121F" : "#FFFFFF",
                "primaryColor": dark ? "#3A2A52" : "#FFF1E6", "primaryBorderColor": "#F08A3C", "primaryTextColor": ink,
                "secondaryColor": dark ? "#2C2340" : "#F1ECFF", "tertiaryColor": dark ? "#241C33" : "#FFF8F1",
                "lineColor": "#8C6BFF", "textColor": ink, "titleColor": ink,
                "edgeLabelBackground": dark ? "#17121F" : "#FFFFFF",
                "pie1": "#FF9A3D", "pie2": "#F25C8A", "pie3": "#8C6BFF", "pie4": "#3FB6A8",
                "pie5": "#FFC857", "pie6": "#5B8DEF", "pie7": "#C774E8", "pieStrokeColor": dark ? "#17121F" : "#FFFFFF",
                "pieOuterStrokeColor": dark ? "#17121F" : "#FFFFFF", "pieOuterStrokeWidth": "3px",
                "taskBkgColor": "#FFC79A", "taskBorderColor": "#F08A3C", "taskTextColor": "#2B2140",
                "activeTaskBkgColor": "#C9B8FF", "activeTaskBorderColor": "#8C6BFF",
                "doneTaskBkgColor": "#BFE6DF", "doneTaskBorderColor": "#3FB6A8",
                "sectionBkgColor": dark ? "#2C2340" : "#FFF5EC", "sectionBkgColor2": dark ? "#241C33" : "#F6F2FF",
                "gridColor": dark ? "#3A2F4D" : "#E9E2F5", "todayLineColor": "#F25C8A",
                "cScale0": "#FF9A3D", "cScale1": "#F25C8A", "cScale2": "#8C6BFF", "cScale3": "#3FB6A8",
                "cScale4": "#FFC857", "cScale5": "#5B8DEF",
                "xyChart": ["plotColorPalette": "#FF9A3D, #F25C8A, #8C6BFF, #3FB6A8"],
            ]) { $1 }
        case .classic: cfg["theme"] = dark ? "dark" : "default"
        case .dark: cfg["theme"] = "dark"
        case .forest: cfg["theme"] = "forest"
        case .neutral: cfg["theme"] = "neutral"
        }
        cfg["themeVariables"] = vars
        if look.handDrawn { cfg["look"] = "handDrawn" }
        return cfg
    }

    static func page(for code: String, look: Look = Look()) -> String {
        let json = (try? String(data: JSONEncoder().encode(code), encoding: .utf8)) ?? "\"\""
        func js(_ o: Any) -> String {
            (try? JSONSerialization.data(withJSONObject: o)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        }
        let light = js(mermaidConfig(look, dark: false)), darkCfg = js(mermaidConfig(look, dark: true))
        let pageBg = look.theme == .dark ? "#1e1e24" : "transparent"
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline' https://cdn.jsdelivr.net; style-src 'unsafe-inline'; img-src data:;">
        <style>
          :root { color-scheme: \(look.theme == .dark ? "dark" : "light dark"); }
          body { margin: 0; background: \(pageBg); font: 13px -apple-system, sans-serif; display: flex; align-items: center; justify-content: center; min-height: 100vh; }
          #out { padding: 24px; max-width: 100%; }
          #out svg { max-width: 100%; height: auto; }
          pre { white-space: pre-wrap; color: #b00; padding: 24px; }
        </style>
        <script src="\(mermaidURL)" integrity="\(mermaidSRI)" crossorigin="anonymous"></script>
        </head><body><div id="out">Drawing…</div>
        <script>
          const code = \(json);
          (async () => {
            const out = document.getElementById('out');
            if (!window.mermaid) { out.innerHTML = '<pre>Couldn\\'t load the diagram renderer (offline?). Use “Copy Mermaid” and paste it into any Mermaid editor.</pre>'; return; }
            const dark = matchMedia('(prefers-color-scheme: dark)').matches;
            mermaid.initialize(dark ? \(darkCfg) : \(light));
            try {
              const r = await mermaid.render('vaani', code); out.innerHTML = r.svg;
              // Mermaid caps diagrams at their natural size; let them fill the window instead.
              const svg = out.querySelector('svg');
              const vb = svg.viewBox && svg.viewBox.baseVal;
              svg.removeAttribute('height'); svg.style.maxWidth = 'none';
              const ratio = vb && vb.width ? vb.height / vb.width : 0.75;
              const w = Math.min(window.innerWidth * 0.92, (window.innerHeight * 0.86) / ratio, vb && vb.width ? vb.width * 2.2 : 900);
              svg.style.width = Math.max(w, 320) + 'px'; svg.style.height = 'auto';
            }
            catch (e) { out.innerHTML = '<pre></pre>'; out.firstChild.textContent = 'This diagram has a syntax error:\\n' + e.message + '\\n\\n' + code; }
          })();
        </script></body></html>
        """
    }

    @objc private func copyCode() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
    }

    @objc private func saveSVG() {
        web?.evaluateJavaScript("document.querySelector('#out svg')?.outerHTML") { [weak self] result, _ in
            guard let svg = result as? String, let window = self?.window else { return }
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "diagram.svg"
            panel.allowedContentTypes = [.svg]
            panel.beginSheetModal(for: window) { r in
                if r == .OK, let url = panel.url { try? svg.write(to: url, atomically: true, encoding: .utf8) }
            }
        }
    }

    /// Opens the editor with the code in the URL fragment (never sent to the
    /// server by the browser). Only on the user's click.
    @objc private func openLive() {
        let state = ["code": code, "mermaid": "{\"theme\":\"default\"}"]
        guard let data = try? JSONSerialization.data(withJSONObject: state) else { return }
        let b64 = data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        if let url = URL(string: "https://mermaid.live/edit#base64:" + b64) { NSWorkspace.shared.open(url) }
    }
}
