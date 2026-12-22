import Foundation

/// A font Vaani can use. The `system…` ids are Apple's built-in designs
/// (SF Pro, SF Pro Rounded, New York, SF Mono); anything else is a font
/// family name installed on the Mac.
public enum Typography {
    public struct Choice: Sendable, Hashable, Identifiable {
        public let id: String
        public let label: String
        public init(_ id: String, _ label: String) { self.id = id; self.label = label }
    }

    /// Hand-picked fonts that ship with every Mac and read well.
    public static let curated: [Choice] = [
        Choice("system-rounded", "SF Pro Rounded"),
        Choice("system", "SF Pro"),
        Choice("system-serif", "New York"),
        Choice("system-mono", "SF Mono"),
        Choice("Avenir Next", "Avenir Next"),
        Choice("Futura", "Futura"),
        Choice("Gill Sans", "Gill Sans"),
        Choice("Optima", "Optima"),
        Choice("Charter", "Charter"),
        Choice("Iowan Old Style", "Iowan Old Style"),
        Choice("Baskerville", "Baskerville"),
        Choice("Didot", "Didot"),
        Choice("Georgia", "Georgia"),
        Choice("American Typewriter", "American Typewriter"),
        Choice("Menlo", "Menlo"),
    ]

    public static func label(for id: String) -> String {
        curated.first { $0.id == id }?.label ?? id
    }

    /// A CSS font-family list for web views (diagram preview, HTML paste).
    /// WebKit understands the ui-* generic families, so Apple's designs work there too.
    public static func cssStack(_ id: String) -> String {
        switch id {
        case "", "system": return "-apple-system, BlinkMacSystemFont, 'Helvetica Neue', sans-serif"
        case "system-rounded": return "ui-rounded, 'SF Pro Rounded', -apple-system, sans-serif"
        case "system-serif": return "ui-serif, 'New York', Georgia, serif"
        case "system-mono": return "ui-monospace, 'SF Mono', Menlo, monospace"
        default:
            let safe = id.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\\", with: "")
                .replacingOccurrences(of: ";", with: "").replacingOccurrences(of: "<", with: "")
            return "'\(safe)', -apple-system, sans-serif"
        }
    }

    /// Plain text as HTML in a given font, for pasting into browsers and web apps.
    public static func html(_ text: String, fontID: String, size: Double) -> String {
        let escaped = text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "\n", with: "<br>")
        let stack = cssStack(fontID).replacingOccurrences(of: "\"", with: "")
        return "<meta charset=\"utf-8\"><span style=\"font-family: \(stack); font-size: \(Int(size))px\">\(escaped)</span>"
    }
}

/// How diagrams are drawn in the preview.
public enum DiagramTheme: String, Codable, CaseIterable, Sendable {
    case vaani, classic, dark, forest, neutral

    public var label: String {
        switch self {
        case .vaani: return "Vaani (saffron and violet)"
        case .classic: return "Classic"
        case .dark: return "Dark"
        case .forest: return "Forest"
        case .neutral: return "Neutral"
        }
    }
}
