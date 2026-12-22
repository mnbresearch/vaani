import AppKit
import VaaniCore

/// Turns a `Typography` id into a real font.
enum Fonts {
    static func font(_ id: String, size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        func design(_ d: NSFontDescriptor.SystemDesign) -> NSFont {
            base.fontDescriptor.withDesign(d).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        }
        switch id {
        case "", "system": return base
        case "system-rounded": return design(.rounded)
        case "system-serif": return design(.serif)
        case "system-mono": return NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        default:
            let traits: NSFontTraitMask = weight >= .semibold ? .boldFontMask : []
            return NSFontManager.shared.font(withFamily: id, traits: traits, weight: 5, size: size)
                ?? NSFont(name: id, size: size) ?? base
        }
    }

    /// Every font family installed on this Mac, for the "Other" list.
    static var installedFamilies: [String] {
        NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }.sorted()
    }
}
