import AVFoundation

/// Hands microphone buffers to the dictation session. The microphone starts
/// the instant the key goes down, before a session may be ready, so early
/// buffers wait here and are replayed in order: the first word is never cut.
final class BufferRouter: @unchecked Sendable {
    private let lock = NSLock()
    private var pending: [AVAudioPCMBuffer] = []
    private var target: DictationSession?

    var session: DictationSession? {
        lock.lock(); defer { lock.unlock() }
        return target
    }

    func reset() {
        lock.lock(); pending.removeAll(); target = nil; lock.unlock()
    }

    /// Called on the audio thread.
    func push(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        if let t = target { lock.unlock(); t.append(buffer); return }
        pending.append(buffer)
        lock.unlock()
    }

    func attach(_ session: DictationSession) {
        lock.lock()
        let queued = pending
        pending.removeAll()
        // Replay while holding the lock so a new buffer can't jump the queue.
        queued.forEach { session.append($0) }
        target = session
        lock.unlock()
    }
}
