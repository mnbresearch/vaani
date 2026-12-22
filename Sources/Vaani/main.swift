import AppKit
import AVFoundation
import VaaniCore

// Command-line modes, for testing without the microphone:
//   Vaani transcribe <audio file> [locale] [--style genZ] [--provider xai|openAICompatible]
//                    [--base URL] [--model ID] [--cloud-stt]
//   Vaani flowchart-page < mermaid.txt      (prints the preview page's HTML)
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

if args.count >= 2, args[1] == "flowchart-page" {
    let code = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
    print(MainActor.assumeIsolated { FlowchartWindow.page(for: code) })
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
    app.run()
}
