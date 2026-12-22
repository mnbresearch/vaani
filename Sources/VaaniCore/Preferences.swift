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

    public var shortLabel: String {
        switch self {
        case .rightOption: return "⌥"
        case .rightCommand: return "⌘"
        case .fn: return "Fn"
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

public enum TranscriptionSource: String, Codable, CaseIterable, Sendable {
    /// Apple's model on this Mac. Audio never leaves it.
    case onDevice
    /// The AI provider's speech-to-text (Grok or Whisper). Better for Hindi
    /// and Hinglish; audio is sent to the provider.
    case cloud

    public var label: String {
        switch self {
        case .onDevice: return "On this Mac (private)"
        case .cloud: return "AI provider (better for Hindi and Hinglish)"
        }
    }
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

    // AI (all optional; off until the user adds a key and picks a style)
    public var style: WritingStyle = .exact
    /// Bundle id -> style, e.g. "com.apple.mail": .professional
    public var appStyles: [String: WritingStyle] = [:]
    public var aiProvider: ProviderKind = .xai
    public var aiBaseURL = ""
    public var aiModel = ""
    public var customInstructions = ""
    /// Send the text around the cursor to the AI for spelling and tone.
    public var useContext = false
    /// Select text, hold the key and say "make this shorter".
    public var editMode = true
    /// Double-tap the key to keep recording hands-free; tap again to stop.
    public var doubleTapLock = true
    /// Where speech becomes text.
    public var transcription: TranscriptionSource = .onDevice
    public var transcriptionModel = ""

    // Fonts and looks
    /// Font for the text Vaani types. "" keeps the app's own font (plain paste).
    public var pasteFont = ""
    public var pasteFontSize: Double = 15
    /// Font for the notch island.
    public var islandFont = "system-rounded"
    /// Font, theme and look for diagram previews.
    public var diagramFont = "system-rounded"
    public var diagramTheme: DiagramTheme = .vaani
    public var diagramHandDrawn = false
    /// Whether the first-run setup window has been shown.
    public var setupShown = false

    public init() {}

    /// The style for the app the user is typing in.
    public func style(forApp bundleID: String?) -> WritingStyle {
        if let id = bundleID, let s = appStyles[id] { return s }
        return style
    }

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
        style = (try? c.decode(WritingStyle.self, forKey: .style)) ?? d.style
        appStyles = (try? c.decode([String: WritingStyle].self, forKey: .appStyles)) ?? d.appStyles
        aiProvider = (try? c.decode(ProviderKind.self, forKey: .aiProvider)) ?? d.aiProvider
        aiBaseURL = (try? c.decode(String.self, forKey: .aiBaseURL)) ?? d.aiBaseURL
        aiModel = (try? c.decode(String.self, forKey: .aiModel)) ?? d.aiModel
        customInstructions = (try? c.decode(String.self, forKey: .customInstructions)) ?? d.customInstructions
        useContext = (try? c.decode(Bool.self, forKey: .useContext)) ?? d.useContext
        editMode = (try? c.decode(Bool.self, forKey: .editMode)) ?? d.editMode
        doubleTapLock = (try? c.decode(Bool.self, forKey: .doubleTapLock)) ?? d.doubleTapLock
        transcription = (try? c.decode(TranscriptionSource.self, forKey: .transcription)) ?? d.transcription
        transcriptionModel = (try? c.decode(String.self, forKey: .transcriptionModel)) ?? d.transcriptionModel
        pasteFont = (try? c.decode(String.self, forKey: .pasteFont)) ?? d.pasteFont
        pasteFontSize = (try? c.decode(Double.self, forKey: .pasteFontSize)) ?? d.pasteFontSize
        islandFont = (try? c.decode(String.self, forKey: .islandFont)) ?? d.islandFont
        diagramFont = (try? c.decode(String.self, forKey: .diagramFont)) ?? d.diagramFont
        diagramTheme = (try? c.decode(DiagramTheme.self, forKey: .diagramTheme)) ?? d.diagramTheme
        diagramHandDrawn = (try? c.decode(Bool.self, forKey: .diagramHandDrawn)) ?? d.diagramHandDrawn
        setupShown = (try? c.decode(Bool.self, forKey: .setupShown)) ?? d.setupShown
    }

    public func providerConfig(apiKey: String) -> ProviderConfig {
        ProviderConfig(kind: aiProvider, baseURL: aiBaseURL, model: aiModel,
                       transcriptionModel: transcriptionModel, apiKey: apiKey)
    }
}

/// The last few things you dictated, kept only on this Mac so you can copy
/// one again. Capped, and can be switched off.
public struct HistoryEntry: Codable, Equatable, Sendable {
    public var date: Date
    public var text: String
    public var appName: String?
    public var style: WritingStyle?
    public init(date: Date = Date(), text: String, appName: String? = nil, style: WritingStyle? = nil) {
        self.date = date
        self.text = text
        self.appName = appName
        self.style = style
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
