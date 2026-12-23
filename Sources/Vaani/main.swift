import AppKit
import AVFoundation
import SwiftUI
import VaaniCore

// Command-line modes, for testing without the microphone:
//   Vaani transcribe <audio file> [locale] [--style genZ] [--provider xai|openAICompatible]
//                    [--base URL] [--model ID] [--cloud-stt]
//   Vaani setup-demo [all-set]
//   Vaani flowchart-page [--theme vaani|classic|dark|forest|neutral] [--font ID] [--hand-drawn] < code.txt
// The API key comes from the VAANI_API_KEY environment variable, never an argument.
let args = CommandLine.arguments

func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("error: \(message)\n".data(using: .utf8)!)
    exit(1)
}

// `Vaani island-demo`: cycles the notch indicator through its states.
if args.count >= 2, args[1] == "island-demo" {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let o = Overlay()
        let steps: [(Double, () -> Void)] = [
            (0.0, { o.show(.listening("Listening · 💅 Gen Z")) }),
            (4.0, { o.show(.listening("Locked · tap ⌥ to stop")) }),
            (8.0, { o.show(.working("Writing with AI…")) }),
            (12.0, { o.show(.message("AI unavailable, typed plain text. The API key was rejected (401).")) }),
            (16.5, { exit(0) }),
        ]
        for (t, f) in steps { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
        var k = 0.0
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in k += 0.05; o.setLevel(Float(0.5 + 0.45 * sin(k * 7))) }
        app.run()
    }
}

// `Vaani setup-demo [all-set]`: shows the first-run window with the real
// permission state (or every check ticked) and prints its frame for screenshots.
if args.count >= 2, args[1] == "setup-demo" {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let status = SetupStatus()
        let all = args.contains("all-set")
        status.microphone = all || AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        status.accessibility = all || AXIsProcessTrusted()
        status.modelReady = all
        status.modelNote = all ? "Ready · SpeechAnalyzer, on this Mac" : "Getting the speech model ready…"
        let w = NSWindow(contentViewController: NSHostingController(rootView: WelcomeView(
            status: status, openMicrophone: {}, openAccessibility: {}, openSettings: {}, done: { exit(0) })))
        w.title = "Set up Vaani"
        w.styleMask = [.titled, .closable]
        w.center()
        if let x = option("--x").flatMap(Double.init) { w.setFrameOrigin(NSPoint(x: x, y: w.frame.minY)) }
        w.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            let f = w.frame, h = NSScreen.main?.frame.height ?? 0
            print("frame \(Int(f.minX)),\(Int(h - f.maxY)),\(Int(f.width)),\(Int(f.height))")
            fflush(stdout)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { exit(0) }
        app.run()
    }
}

if args.count >= 2, args[1] == "flowchart-page" {
    let code = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
    let look = FlowchartWindow.Look(theme: DiagramTheme(rawValue: option("--theme") ?? "vaani") ?? .vaani,
                                    fontID: option("--font") ?? "system-rounded", handDrawn: args.contains("--hand-drawn"))
    print(MainActor.assumeIsolated { FlowchartWindow.page(for: code, look: look) })
    exit(0)
}

if args.count >= 3, args[1] == "transcribe" {
    let url = URL(fileURLWithPath: args[2])
    let locale = args.count >= 4 && !args[3].hasPrefix("--") ? args[3] : "en-US"
    let styleName = option("--style") ?? "exact"
    guard let style = WritingStyle(rawValue: styleName) else {
        fail("unknown style \(styleName). Styles: \(WritingStyle.allCases.map(\.rawValue).joined(separator: ", "))")
    }
    let kind = ProviderKind(rawValue: option("--provider") ?? "xai") ?? .xai
    let key = ProcessInfo.processInfo.environment["VAANI_API_KEY"] ?? ""
    let client = AIClient(config: ProviderConfig(kind: kind, baseURL: option("--base"), model: option("--model"), apiKey: key))
    Task { @MainActor in
        do {
            let engine = SpeechEngine(localeIdentifier: locale, vocabulary: [])
            if args.contains("--cloud-stt") { engine.cloudClient = client }
            let t0 = Date()
            try await engine.prepare()
            let session = try await engine.takeSession()
            let file = try AVAudioFile(forReading: url)
            let audioSeconds = Double(file.length) / file.processingFormat.sampleRate
            let t1 = Date()
            while file.framePosition < file.length {
                guard let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096) else { break }
                try file.read(into: buf)
                if buf.frameLength == 0 { break }
                session.append(buf)
            }
            let raw = try await session.finish()
            let t2 = Date()
            let local = TextProcessor.process(raw)
            print("engine: \(engine.engineName)")
            print("raw: \(raw)")
            print("text: \(local)")
            var t3 = t2
            if style.usesAI {
                let out = try await client.complete(
                    system: AIPrompt.system(style: style, vocabulary: [], customInstructions: ""),
                    user: AIPrompt.user(transcript: local.trimmingCharacters(in: .whitespaces), context: nil))
                t3 = Date()
                print("\(style.rawValue): \(AIPrompt.sanitize(out, style: style))")
            }
            print(String(format: "timing: ready %.2fs, audio %.2fs, speech-to-text %.2fs after audio, AI %.2fs",
                         t1.timeIntervalSince(t0), audioSeconds, t2.timeIntervalSince(t1), t3.timeIntervalSince(t2)))
            exit(0)
        } catch {
            fail(error.localizedDescription)
        }
    }
    RunLoop.main.run()
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let controller = AppController()
    app.delegate = controller
    app.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
    app.mainMenu = editMenu()
    app.run()
}

/// A menu-bar app shows no main menu, but macOS still routes ⌘X/⌘C/⌘V/⌘A/⌘Z
/// through one. Without it, paste does nothing in Settings (the API key box).
@MainActor func editMenu() -> NSMenu {
    let main = NSMenu()
    let editItem = NSMenuItem()
    let edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
    let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
    redo.keyEquivalentModifierMask = [.command, .shift]
    edit.addItem(.separator())
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editItem.submenu = edit
    main.addItem(editItem)
    let windowItem = NSMenuItem()
    let window = NSMenu(title: "Window")
    window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windowItem.submenu = window
    main.addItem(windowItem)
    return main
}
