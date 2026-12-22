import AppKit
import AVFoundation
import VaaniCore

// `Vaani transcribe <audio file> [locale]` runs the same engine and cleanup on
// a file and prints the result. Used for testing without a microphone.
let args = CommandLine.arguments
if args.count >= 3, args[1] == "transcribe" {
    let url = URL(fileURLWithPath: args[2])
    let locale = args.count >= 4 ? args[3] : "en-US"
    Task { @MainActor in
        do {
            let engine = SpeechEngine(localeIdentifier: locale, vocabulary: [])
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
            print("engine: \(engine.engineName)")
            print("raw: \(raw)")
            print("text: \(TextProcessor.process(raw))")
            print(String(format: "timing: model ready %.2fs, audio %.2fs, transcribed in %.2fs after feeding", t1.timeIntervalSince(t0), audioSeconds, t2.timeIntervalSince(t1)))
            exit(0)
        } catch {
            FileHandle.standardError.write("error: \(error.localizedDescription)\n".data(using: .utf8)!)
            exit(1)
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
