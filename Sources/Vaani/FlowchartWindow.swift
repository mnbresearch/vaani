import AppKit
import WebKit

/// Shows a Mermaid flowchart. Mermaid is loaded from jsDelivr pinned to one
/// version with a Subresource Integrity hash, so a changed file is refused.
/// The diagram itself is rendered in this window and isn't sent anywhere.
@MainActor
final class FlowchartWindow: NSObject {
    static let shared = FlowchartWindow()
    private var window: NSWindow?
    private var web: WKWebView?
    private var code = ""

    static let mermaidURL = "https://cdn.jsdelivr.net/npm/mermaid@13.0.0/dist/mermaid.min.js"
    static let mermaidSRI = "sha384-TxQHtmX41zT7+Usuq2Lc2q3Scx8O5jnvSSzQp9Gc4i6ikEsihcZ8gi3eLehP3b5F"

    func show(_ mermaid: String) {
        code = mermaid
        if window == nil {
            let config = WKWebViewConfiguration()
            let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 760, height: 560), configuration: config)
            let w = NSWindow(contentRect: web.frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = "Vaani Flowchart"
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
        web?.loadHTMLString(Self.page(for: mermaid), baseURL: URL(string: "https://vaani.local/"))
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    static func page(for code: String) -> String {
        let json = (try? String(data: JSONEncoder().encode(code), encoding: .utf8)) ?? "\"\""
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline' https://cdn.jsdelivr.net; style-src 'unsafe-inline'; img-src data:;">
        <style>
          :root { color-scheme: light dark; }
          body { margin: 0; font: 13px -apple-system, sans-serif; display: flex; align-items: center; justify-content: center; min-height: 100vh; }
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
            mermaid.initialize({ startOnLoad: false, securityLevel: 'strict', theme: dark ? 'dark' : 'default' });
            try { const r = await mermaid.render('vaani', code); out.innerHTML = r.svg; }
            catch (e) { out.innerHTML = '<pre></pre>'; out.firstChild.textContent = 'This flowchart has a syntax error:\\n' + e.message + '\\n\\n' + code; }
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
            panel.nameFieldStringValue = "flowchart.svg"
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
