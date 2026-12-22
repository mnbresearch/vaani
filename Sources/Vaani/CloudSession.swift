import AVFoundation
import VaaniCore

/// Records 16 kHz mono audio and sends it to the provider's speech-to-text
/// when the key is released. Used only when the user picks cloud
/// transcription in settings.
final class CloudSession: DictationSession, @unchecked Sendable {
    private let client: AIClient
    private let language: String?
    private let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
    private var converter: AVAudioConverter?
    private var source: AVAudioFormat?
    private var samples: [Float] = []
    private let lock = NSLock()
    private var cancelled = false
    /// About 10 minutes; longer recordings are cut, not sent unbounded.
    private let maxSamples = 16000 * 600

    init(client: AIClient, localeIdentifier: String) {
        self.client = client
        // The API wants a language code like "en" or "hi".
        language = localeIdentifier.split(separator: "-").first.map(String.init)
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard !cancelled, samples.count < maxSamples else { return }
        if converter == nil || source != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: target)
            source = buffer.format
        }
        guard let converter else { return }
        let cap = AVAudioFrameCount(Double(buffer.frameLength) * 16000 / buffer.format.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: cap) else { return }
        var fed = false
        var err: NSError?
        converter.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true; status.pointee = .haveData; return buffer
        }
        guard err == nil, let ch = out.floatChannelData?[0] else { return }
        samples.append(contentsOf: UnsafeBufferPointer(start: ch, count: Int(out.frameLength)))
    }

    func finish() async throws -> String {
        let (audio, stop) = lock.withLock { (samples, cancelled) }
        if stop || audio.count < 16000 / 4 { return "" }
        let wav = WAV.encode(samples: WAV.pcm16(audio), sampleRate: 16000)
        return try await client.transcribe(wav: wav, language: language)
    }

    func cancel() {
        lock.lock(); cancelled = true; samples.removeAll(); lock.unlock()
    }
}
