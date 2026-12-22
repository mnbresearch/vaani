import Foundation

/// A user-defined replacement: whenever `spoken` is heard as a whole phrase,
/// write `written` instead. Used for names, jargon and acronyms the speech
/// engine spells differently ("m n b research" -> "MNB Research").
public struct Replacement: Codable, Equatable, Sendable, Identifiable {
    public var id = UUID()
    public var spoken: String
    public var written: String
    public init(spoken: String, written: String) {
        self.spoken = spoken
        self.written = written
    }
    enum CodingKeys: String, CodingKey { case spoken, written }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        spoken = try c.decode(String.self, forKey: .spoken)
        written = try c.decode(String.self, forKey: .written)
    }
}

/// A snippet: saying "insert <trigger>" types `text`.
public struct Snippet: Codable, Equatable, Sendable, Identifiable {
    public var id = UUID()
    public var trigger: String
    public var text: String
    public init(trigger: String, text: String) {
        self.trigger = trigger
        self.text = text
    }
    enum CodingKeys: String, CodingKey { case trigger, text }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        trigger = try c.decode(String.self, forKey: .trigger)
        text = try c.decode(String.self, forKey: .text)
    }
}

public struct ProcessingOptions: Codable, Equatable, Sendable {
    public var removeFillers = true
    public var voiceCommands = true
    public var trailingSpace = true
    public var replacements: [Replacement] = []
    public var snippets: [Snippet] = []
    public init() {}

    enum CodingKeys: String, CodingKey { case removeFillers, voiceCommands, trailingSpace, replacements, snippets }

    /// Missing keys fall back to defaults, so older settings files still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        removeFillers = (try? c.decode(Bool.self, forKey: .removeFillers)) ?? true
        voiceCommands = (try? c.decode(Bool.self, forKey: .voiceCommands)) ?? true
        trailingSpace = (try? c.decode(Bool.self, forKey: .trailingSpace)) ?? true
        replacements = (try? c.decode([Replacement].self, forKey: .replacements)) ?? []
        snippets = (try? c.decode([Snippet].self, forKey: .snippets)) ?? []
    }
}

/// Turns a raw transcript into the text that gets typed.
///
/// Order matters and is fixed:
/// 1. "scratch that" deletes the sentence before it,
/// 2. snippets expand,
/// 3. replacements apply,
/// 4. fillers go,
/// 5. spoken commands ("new line", "comma") become characters,
/// 6. spacing and capitalisation are tidied.
public enum TextProcessor {
    static let fillers = ["um", "umm", "uh", "uhh", "uh-huh", "erm", "er", "hmm", "mm"]

    /// Spoken command -> what it becomes. Longest phrases first so
    /// "new paragraph" wins over "new".
    static let commands: [(String, String)] = [
        ("new paragraph", "\n\n"), ("next paragraph", "\n\n"),
        ("new line", "\n"), ("next line", "\n"),
        ("open bracket", "("), ("close bracket", ")"),
        ("question mark", "?"), ("exclamation mark", "!"), ("exclamation point", "!"),
        ("full stop", "."), ("comma", ","), ("colon", ":"), ("semicolon", ";"),
    ]

    public static func process(_ raw: String, options: ProcessingOptions = .init()) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        if options.voiceCommands { s = scratchThat(s) }
        for snip in options.snippets where !snip.trigger.isEmpty {
            s = replacePhrase("insert " + snip.trigger, with: snip.text, in: s)
        }
        for r in options.replacements where !r.spoken.isEmpty {
            s = replacePhrase(r.spoken, with: r.written, in: s)
        }
        if options.removeFillers { s = removeFillers(s) }
        if options.voiceCommands {
            for (spoken, written) in commands {
                s = replacePhrase(spoken, with: written, in: s, absorbPunctuation: true)
            }
        }
        s = tidy(s)
        if options.trailingSpace && !s.isEmpty && !s.hasSuffix("\n") { s += " " }
        return s
    }

    // MARK: steps

    /// "Send it Monday. Scratch that. Send it Friday." -> "Send it Friday."
    static func scratchThat(_ s: String) -> String {
        var text = s
        let pattern = try! NSRegularExpression(pattern: "[,.!?]?\\s*\\bscratch that\\b[,.!?]?", options: [.caseInsensitive])
        while let m = pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) {
            let r = Range(m.range, in: text)!
            let before = String(text[..<r.lowerBound])
            let after = String(text[r.upperBound...])
            // drop the last sentence of `before`
            let trimmed = before.trimmingCharacters(in: .whitespaces)
            var cut = trimmed.startIndex
            if let idx = trimmed.dropLast().lastIndex(where: { ".!?\n".contains($0) }) {
                cut = trimmed.index(after: idx)
            }
            text = String(trimmed[..<cut]) + " " + after
        }
        return text
    }

    static func removeFillers(_ s: String) -> String {
        let alt = fillers.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        // a filler and the comma or space that hangs off it
        let re = try! NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}'-])(?:\(alt))(?![\\p{L}\\p{N}'-])[,.]?\\s*", options: [.caseInsensitive])
        return re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
    }

    /// Whole-phrase, case-insensitive replacement that ignores the
    /// punctuation the engine may have put inside the phrase.
    static func replacePhrase(_ phrase: String, with replacement: String, in s: String,
                              absorbPunctuation: Bool = false) -> String {
        let words = phrase.split(whereSeparator: { $0 == " " }).map { NSRegularExpression.escapedPattern(for: String($0)) }
        guard !words.isEmpty else { return s }
        let body = words.joined(separator: "[\\s,]+")
        let lead = absorbPunctuation ? "\\s*" : ""
        let tail = absorbPunctuation ? "[,.]?" : ""
        let re = try! NSRegularExpression(pattern: "\(lead)(?<![\\p{L}\\p{N}])\(body)(?![\\p{L}\\p{N}])\(tail)", options: [.caseInsensitive])
        let template = NSRegularExpression.escapedTemplate(for: replacement)
        return re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: template)
    }

    /// Spaces, punctuation and capitals.
    static func tidy(_ s: String) -> String {
        var t = s
        let rules: [(String, String)] = [
            ("[ \\t]+", " "),                         // runs of spaces
            (" +([,.;:!?)])", "$1"),                  // no space before punctuation
            ("([(]) +", "$1"),                        // no space after an opening bracket
            (" *\\n *", "\n"),                        // no spaces around line breaks
            ("([,;:])(?=[\\p{L}\\p{N}])", "$1 "),     // a space after commas etc.
            ("([.!?])(?=\\p{Lu})", "$1 "),            // and after sentence ends before a capital
            ("([,.;:])[,.;:]+", "$1"),                // doubled punctuation left by removals
            ("^[,.;: ]+", ""),                        // leading punctuation
        ]
        for (p, r) in rules {
            t = t.replacingOccurrences(of: p, with: r, options: .regularExpression)
        }
        return capitalise(t.trimmingCharacters(in: .whitespaces))
    }

    /// Capital letter at the start and after . ! ? or a line break.
    static func capitalise(_ s: String) -> String {
        var out = ""
        var upNext = true
        for ch in s {
            if upNext, ch.isLetter {
                out += ch.uppercased()
                upNext = false
                continue
            }
            out.append(ch)
            if ".!?\n".contains(ch) { upNext = true }
            else if !ch.isWhitespace { upNext = false }
        }
        return out
    }
}
