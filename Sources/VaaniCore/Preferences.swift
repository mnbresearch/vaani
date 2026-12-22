import Foundation

/// The key you hold to talk. Modifier keys are used because they never type
/// a character on their own, so holding one cannot leak into the app you are
/// dictating into.
public enum TriggerKey: String, Codable, CaseIterable, Sendable {
    case rightOption, rightCommand, fn

    public var label: String {
        switch self {
        case .rightOption: return "Right Option (⌥)"
        case .rightCommand: return "Right Command (⌘)"
        case .fn: return "Fn / Globe"
        }
    }

    /// macOS virtual key codes for the key's flagsChanged events.
    public var keyCode: UInt16 {
        switch self {
        case .rightOption: return 61
        case .rightCommand: return 54
        case .fn: return 63
        }
    }
}

public enum TriggerMode: String, Codable, CaseIterable, Sendable {
    /// Hold the key while you speak; release to type.
    case hold
    /// Tap once to start, tap again to stop.
    case toggle
}

public struct Preferences: Codable, Equatable, Sendable {
    public var triggerKey: TriggerKey = .rightOption
    public var triggerMode: TriggerMode = .hold
    /// BCP-47 identifier, e.g. "en-IN", "en-US", "hi-IN".
    public var localeIdentifier: String = Locale.current.identifier.replacingOccurrences(of: "_", with: "-")
    public var processing = ProcessingOptions()
    /// Words the engine should expect (names, products). Passed to the
    /// recogniser as contextual hints; they bias, but do not force, recognition.
    public var vocabulary: [String] = []
    public var keepHistory = true
    public var restoreClipboard = true
    public var playSounds = true

    public init() {}

    public static func load(from url: URL) -> Preferences {
        guard let data = try? Data(contentsOf: url),
              let s = try? JSONDecoder().decode(Preferences.self, from: data) else { return Preferences() }
        return s
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(self).write(to: url, options: .atomic)
    }

    /// Tolerate settings files written by older versions: missing keys fall
    /// back to defaults instead of failing the whole decode.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Preferences()
        triggerKey = (try? c.decode(TriggerKey.self, forKey: .triggerKey)) ?? d.triggerKey
        triggerMode = (try? c.decode(TriggerMode.self, forKey: .triggerMode)) ?? d.triggerMode
        localeIdentifier = (try? c.decode(String.self, forKey: .localeIdentifier)) ?? d.localeIdentifier
        processing = (try? c.decode(ProcessingOptions.self, forKey: .processing)) ?? d.processing
        vocabulary = (try? c.decode([String].self, forKey: .vocabulary)) ?? d.vocabulary
        keepHistory = (try? c.decode(Bool.self, forKey: .keepHistory)) ?? d.keepHistory
        restoreClipboard = (try? c.decode(Bool.self, forKey: .restoreClipboard)) ?? d.restoreClipboard
        playSounds = (try? c.decode(Bool.self, forKey: .playSounds)) ?? d.playSounds
    }
}

/// The last few things you dictated, kept only on this Mac so you can copy
/// one again. Capped, and can be switched off.
public struct HistoryEntry: Codable, Equatable, Sendable {
    public var date: Date
    public var text: String
    public var appName: String?
    public init(date: Date = Date(), text: String, appName: String? = nil) {
        self.date = date
        self.text = text
        self.appName = appName
    }
}

public struct History: Codable, Equatable, Sendable {
    public static let limit = 50
    public private(set) var entries: [HistoryEntry] = []
    public init() {}

    public mutating func add(_ e: HistoryEntry) {
        guard !e.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        entries.insert(e, at: 0)
        if entries.count > Self.limit { entries.removeLast(entries.count - Self.limit) }
    }

    public mutating func clear() { entries.removeAll() }

    /// Simple usage numbers shown in the menu: words dictated and an
    /// estimate of typing time saved at 40 words per minute.
    public var wordCount: Int {
        entries.reduce(0) { $0 + $1.text.split(whereSeparator: { $0.isWhitespace }).count }
    }
}
