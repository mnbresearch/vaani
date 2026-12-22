import Foundation

/// 16-bit PCM WAV, the format every speech API accepts.
public enum WAV {
    public static func encode(samples: [Int16], sampleRate: Int, channels: Int = 1) -> Data {
        let dataBytes = samples.count * 2
        var d = Data(capacity: 44 + dataBytes)
        func u32(_ v: Int) { var x = UInt32(v).littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: Int) { var x = UInt16(v).littleEndian; d.append(Data(bytes: &x, count: 2)) }
        d.append("RIFF".data(using: .ascii)!); u32(36 + dataBytes); d.append("WAVE".data(using: .ascii)!)
        d.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(channels); u32(sampleRate)
        u32(sampleRate * channels * 2); u16(channels * 2); u16(16)
        d.append("data".data(using: .ascii)!); u32(dataBytes)
        samples.withUnsafeBufferPointer { p in
            p.forEach { var s = $0.littleEndian; d.append(Data(bytes: &s, count: 2)) }
        }
        return d
    }

    /// Float samples in -1...1 to Int16, clipping.
    public static func pcm16(_ floats: [Float]) -> [Int16] {
        floats.map { Int16(max(-1, min(1, $0)) * Float(Int16.max)) }
    }
}

/// Recognises a double tap on the trigger key (to lock recording on) from
/// press/release timestamps. Pure logic so it can be tested.
public struct DoubleTapDetector: Sendable {
    public var window: TimeInterval
    private var lastTapEnd: Date?
    private var pressedAt: Date?

    public init(window: TimeInterval = 0.35) { self.window = window }

    /// Returns true when this press completes a double tap.
    public mutating func press(at t: Date) -> Bool {
        defer { pressedAt = t }
        if let last = lastTapEnd, t.timeIntervalSince(last) <= window { lastTapEnd = nil; return true }
        return false
    }

    /// Call on release. A short press counts as a tap.
    public mutating func release(at t: Date) {
        if let p = pressedAt, t.timeIntervalSince(p) <= window { lastTapEnd = t } else { lastTapEnd = nil }
        pressedAt = nil
    }
}
