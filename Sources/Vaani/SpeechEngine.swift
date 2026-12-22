import AVFoundation
import Foundation
import Speech
import VaaniCore

/// One dictation session: feed it microphone buffers, then ask for the text.
protocol DictationSession: AnyObject {
    func append(_ buffer: AVAudioPCMBuffer)
    func finish() async throws -> String
    func cancel()
}

enum EngineError: LocalizedError {
    case unsupportedLocale(String)
    case notAuthorized
    case noFormat
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedLocale(let l): return "On-device dictation does not support \(l) on this Mac."
        case .notAuthorized: return "Speech recognition is not allowed. Turn it on in System Settings → Privacy & Security → Speech Recognition."
        case .noFormat: return "No audio format is available for the speech model."
        case .unavailable(let why): return why
        }
    }
}

/// Builds sessions. Uses Apple's SpeechAnalyzer + DictationTranscriber on
/// macOS 26, which runs entirely on the Mac, and falls back to on-device
/// SFSpeechRecognizer on macOS 14 and 15.
@MainActor
final class SpeechEngine {
    var localeIdentifier: String
    var vocabulary: [String]
    /// Set when the user picked cloud transcription and added a key.
    var cloudClient: AIClient?
    private var prepared: DictationSession?

    init(localeIdentifier: String, vocabulary: [String]) {
        self.localeIdentifier = localeIdentifier
        self.vocabulary = vocabulary
    }

    var engineName: String {
        if let c = cloudClient { return "\(c.config.kind.label) speech-to-text (\(c.config.transcriptionModel))" }
        if #available(macOS 26, *) { return "Apple SpeechAnalyzer (on-device)" }
        return "Apple Speech (on-device)"
    }

    /// Languages the on-device engine can use on this Mac.
    static func supportedLocales() async -> [Locale] {
        if #available(macOS 26, *) {
            return await DictationTranscriber.supportedLocales.sorted { $0.identifier < $1.identifier }
        }
        return SFSpeechRecognizer.supportedLocales().filter {
            SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true
        }.sorted { $0.identifier < $1.identifier }
    }

    /// Get the speech model onto the Mac (first run only) and warm a session,
    /// so the first dictation starts instantly.
    func prepare(progress: ((Double) -> Void)? = nil) async throws {
        prepared?.cancel()
        prepared = nil
        let s = try await makeSession(progress: progress)
        if canPrewarm { prepared = s } else { s.cancel() }   // the check alone proves the setup works
    }

    /// SpeechAnalyzer sessions can wait idle; the older recogniser times out
    /// after about a minute of silence, so it gets a fresh session each time.
    private var canPrewarm: Bool { cloudClient == nil && Self.analyzerAvailable }

    private static var analyzerAvailable: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    /// A ready session. Always hands out the pre-warmed one and starts warming
    /// the next in the background.
    func takeSession() async throws -> DictationSession {
        let s: DictationSession
        if let p = prepared {
            s = p
            prepared = nil
        } else {
            s = try await makeSession(progress: nil)
        }
        if canPrewarm {
            Task { [weak self] in
                guard let self else { return }
                if self.prepared == nil { self.prepared = try? await self.makeSession(progress: nil) }
            }
        }
        return s
    }

    private func makeSession(progress: ((Double) -> Void)?) async throws -> DictationSession {
        if let c = cloudClient { return CloudSession(client: c, localeIdentifier: localeIdentifier) }
        let locale = Locale(identifier: localeIdentifier)
        if #available(macOS 26, *) {
            return try await AnalyzerSession.make(locale: locale, vocabulary: vocabulary, progress: progress)
        }
        return try await LegacySession.make(locale: locale, vocabulary: vocabulary)
    }
}

// MARK: - macOS 26: SpeechAnalyzer

@available(macOS 26, *)
final class AnalyzerSession: DictationSession, @unchecked Sendable {
    private let analyzer: SpeechAnalyzer
    private let format: AVAudioFormat
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private let collector: Task<String, Error>
    private var converter: AVAudioConverter?
    private var converterSource: AVAudioFormat?
    private let lock = NSLock()

    private init(analyzer: SpeechAnalyzer, format: AVAudioFormat,
                 input: AsyncStream<AnalyzerInput>.Continuation, collector: Task<String, Error>) {
        self.analyzer = analyzer
        self.format = format
        self.input = input
        self.collector = collector
    }

    static func make(locale requested: Locale, vocabulary: [String],
                     progress: ((Double) -> Void)?) async throws -> AnalyzerSession {
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: requested) else {
            throw EngineError.unsupportedLocale(requested.identifier)
        }
        let transcriber = DictationTranscriber(locale: locale, contentHints: [],
                                               transcriptionOptions: [.punctuation],
                                               reportingOptions: [], attributeOptions: [])
        return try await make(module: transcriber, results: transcriber.results.map { String($0.text.characters) },
                              vocabulary: vocabulary, progress: progress)
    }

    private static func make<R: AsyncSequence & Sendable>(module transcriber: any SpeechModule, results: R, vocabulary: [String],
                             progress: ((Double) -> Void)?) async throws -> AnalyzerSession where R.Element == String {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            let observation = request.progress.observe(\.fractionCompleted) { p, _ in progress?(p.fractionCompleted) }
            try await request.downloadAndInstall()
            observation.invalidate()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw EngineError.noFormat
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        if !vocabulary.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = vocabulary
            try await analyzer.setContext(context)
        }
        try await analyzer.prepareToAnalyze(in: format)
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        let collector = Task<String, Error> {
            var text = ""
            for try await piece in results {
                if !text.isEmpty, !piece.hasPrefix(" "), !text.hasSuffix(" ") { text += " " }
                text += piece
            }
            return text
        }
        try await analyzer.start(inputSequence: stream)
        return AnalyzerSession(analyzer: analyzer, format: format,
                               input: continuation, collector: collector)
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard let out = convert(buffer) else { return }
        input.yield(AnalyzerInput(buffer: out))
    }

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if buffer.format == format { return buffer }
        if converter == nil || converterSource != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converterSource = buffer.format
        }
        guard let converter else { return nil }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var supplied = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        return error == nil && out.frameLength > 0 ? out : nil
    }

    func finish() async throws -> String {
        input.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        return try await collector.value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func cancel() {
        input.finish()
        collector.cancel()
        let a = analyzer
        Task { await a.cancelAndFinishNow() }
    }
}

// MARK: - macOS 14/15: SFSpeechRecognizer, on-device only

final class LegacySession: DictationSession, @unchecked Sendable {
    private let task: SFSpeechRecognitionTask
    private let request: SFSpeechAudioBufferRecognitionRequest
    private var continuation: CheckedContinuation<String, Error>?
    private var latest = ""
    private var done: Result<String, Error>?
    private let lock = NSLock()

    static func make(locale: Locale, vocabulary: [String]) async throws -> LegacySession {
        let status = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard status == .authorized else { throw EngineError.notAuthorized }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition else {
            throw EngineError.unsupportedLocale(locale.identifier)
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true     // never send audio to a server
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        request.contextualStrings = vocabulary
        return LegacySession(recognizer: recognizer, request: request)
    }

    private init(recognizer: SFSpeechRecognizer, request: SFSpeechAudioBufferRecognitionRequest) {
        self.request = request
        weak var me: LegacySession?
        task = recognizer.recognitionTask(with: request) { result, error in me?.handle(result, error) }
        me = self
    }

    private func handle(_ result: SFSpeechRecognitionResult?, _ error: Error?) {
        lock.lock()
        if let result { latest = result.bestTranscription.formattedString }
        var outcome: Result<String, Error>?
        if let result, result.isFinal { outcome = .success(latest) }
        else if let error { outcome = latest.isEmpty ? .failure(error) : .success(latest) }
        let c = continuation
        if let outcome, done == nil {
            done = outcome
            continuation = nil
        }
        lock.unlock()
        if let outcome, let c { c.resume(with: outcome) }
    }

    func append(_ buffer: AVAudioPCMBuffer) { request.append(buffer) }

    func finish() async throws -> String {
        request.endAudio()
        return try await withCheckedThrowingContinuation { c in
            lock.lock()
            if let done { lock.unlock(); c.resume(with: done); return }
            continuation = c
            lock.unlock()
        }
    }

    func cancel() { task.cancel() }
}
