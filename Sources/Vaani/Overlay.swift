import AppKit

/// The listening indicator: a black "island" that grows out of the MacBook
/// notch. A live meter sits to the left of the camera, the status to the
/// right, and a caption strip (style, hints, messages) underneath. On screens
/// without a notch the same island hangs from the top centre of the screen.
/// It never takes focus or clicks, so typing keeps landing in your app.
final class Overlay {
    enum State { case listening(String), working(String), message(String) }

    private let panel: IslandPanel
    private let island = IslandView()
    private var hideWork: DispatchWorkItem?
    private var visible = false

    init() {
        panel = IslandPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 32),
                            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        // Above the menu bar, so the island sits in the notch area itself.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = island
        panel.alphaValue = 0
    }

    func show(_ state: State) {
        hideWork?.cancel()
        let g = Geometry(screen: Self.activeScreen())
        let caption: String
        switch state {
        case .listening(let t):
            island.mode = t.hasPrefix("Locked") ? .locked : (t.hasPrefix("Say how") ? .editing : .listening)
            caption = Self.captionText(t)
        case .working(let t):
            island.mode = .working
            caption = t
        case .message(let m):
            island.mode = .message
            caption = m
        }
        island.caption = caption
        island.notchWidth = g.notchWidth
        island.topHeight = g.topHeight

        let captionWidth = island.captionWidth() + 40
        let compact = g.notchWidth + 2 * Geometry.wing
        let width = min(g.screen.width - 40, max(compact, captionWidth))
        let height = g.topHeight + (caption.isEmpty ? 0 : Geometry.strip)
        let target = NSRect(x: g.screen.midX - width / 2, y: g.screen.maxY - height, width: width, height: height)

        if !visible {
            // Start as a sliver the size of the notch, then grow.
            panel.setFrame(NSRect(x: g.screen.midX - g.notchWidth / 2, y: g.screen.maxY - g.topHeight,
                                  width: max(g.notchWidth, 60), height: g.topHeight), display: false)
            panel.orderFrontRegardless()
            visible = true
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.32
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1.06)   // a little spring
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }
        island.start()
        if case .message = state { hide(after: 3.2) }
    }

    func setLevel(_ level: Float) { island.level = CGFloat(level) }

    /// The island's font, a `Typography` id.
    var fontID: String = "system-rounded" { didSet { island.fontID = fontID } }

    func hide(after seconds: Double = 0) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.collapse() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func collapse() {
        guard visible else { return }
        let g = Geometry(screen: panel.screen ?? Self.activeScreen())
        let sliver = NSRect(x: g.screen.midX - max(g.notchWidth, 60) / 2, y: g.screen.maxY - g.topHeight,
                            width: max(g.notchWidth, 60), height: g.topHeight)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(sliver, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.panel.alphaValue == 0 else { return }
            self.panel.orderOut(nil)
            self.island.stop()
            self.visible = false
        })
    }

    /// "Listening · 💅 Gen Z" -> "💅 Gen Z": the wing already says Listening.
    private static func captionText(_ t: String) -> String {
        if t.hasPrefix("Listening · ") { return String(t.dropFirst("Listening · ".count)) }
        return t
    }

    private static func activeScreen() -> NSScreen {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
}

/// Where the notch is on a screen, or a stand-in where there is none.
private struct Geometry {
    static let wing: CGFloat = 112
    static let strip: CGFloat = 30
    let screen: NSRect
    let notchWidth: CGFloat
    let topHeight: CGFloat

    init(screen s: NSScreen) {
        screen = s.frame
        let inset = s.safeAreaInsets.top
        if inset > 0, let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea {
            notchWidth = max(0, s.frame.width - left.width - right.width)
            topHeight = inset
        } else {
            notchWidth = 120                                   // a pill of similar size
            topHeight = max(24, s.frame.maxY - s.visibleFrame.maxY)
        }
    }
}

/// Lets the panel sit over the menu bar instead of being pushed below it.
private final class IslandPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
}

/// Draws the island and its contents.
private final class IslandView: NSView {
    enum Mode { case listening, working, locked, editing, message }
    var mode: Mode = .listening { didSet { needsDisplay = true } }
    var caption = "" { didSet { needsDisplay = true } }
    var notchWidth: CGFloat = 180
    var topHeight: CGFloat = 32
    var level: CGFloat = 0 { didSet { smoothed = smoothed * 0.55 + level * 0.45 } }

    private var smoothed: CGFloat = 0
    private var phase: CGFloat = 0
    private var timer: Timer?

    private static let saffron = NSColor(red: 1.00, green: 0.60, blue: 0.22, alpha: 1)
    private static let pink = NSColor(red: 0.98, green: 0.36, blue: 0.55, alpha: 1)
    private static let violet = NSColor(red: 0.55, green: 0.42, blue: 1.00, alpha: 1)

    var fontID = "system-rounded" { didSet { needsDisplay = true } }
    private var captionFont: NSFont { Fonts.font(fontID, size: 12.5, weight: .medium) }
    private var wingFont: NSFont { Fonts.font(fontID, size: 12, weight: .semibold) }

    override var isFlipped: Bool { true }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.phase += 0.22
            self.needsDisplay = true
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() { timer?.invalidate(); timer = nil }

    func captionWidth() -> CGFloat {
        (caption as NSString).size(withAttributes: [.font: captionFont]).width
    }

    override func draw(_ dirty: NSRect) {
        let b = bounds
        // Shape: flush with the top edge, small concave "ears" that melt into
        // the bezel, and soft rounded bottom corners.
        let ear: CGFloat = 7, r: CGFloat = min(16, b.height / 2)
        let p = NSBezierPath()
        p.move(to: NSPoint(x: b.minX, y: b.minY))
        p.curve(to: NSPoint(x: b.minX + ear, y: b.minY + ear),
                controlPoint1: NSPoint(x: b.minX + ear * 0.7, y: b.minY), controlPoint2: NSPoint(x: b.minX + ear, y: b.minY + ear * 0.3))
        p.line(to: NSPoint(x: b.minX + ear, y: b.maxY - r))
        p.curve(to: NSPoint(x: b.minX + ear + r, y: b.maxY),
                controlPoint1: NSPoint(x: b.minX + ear, y: b.maxY - r * 0.45), controlPoint2: NSPoint(x: b.minX + ear + r * 0.45, y: b.maxY))
        p.line(to: NSPoint(x: b.maxX - ear - r, y: b.maxY))
        p.curve(to: NSPoint(x: b.maxX - ear, y: b.maxY - r),
                controlPoint1: NSPoint(x: b.maxX - ear - r * 0.45, y: b.maxY), controlPoint2: NSPoint(x: b.maxX - ear, y: b.maxY - r * 0.45))
        p.line(to: NSPoint(x: b.maxX - ear, y: b.minY + ear))
        p.curve(to: NSPoint(x: b.maxX, y: b.minY),
                controlPoint1: NSPoint(x: b.maxX - ear, y: b.minY + ear * 0.3), controlPoint2: NSPoint(x: b.maxX - ear * 0.7, y: b.minY))
        p.close()
        NSColor.black.setFill()
        p.fill()

        let wingY = topHeight / 2
        let leftWing = NSRect(x: ear + 14, y: 0, width: max(0, (b.width - notchWidth) / 2 - ear - 20), height: topHeight)
        let rightWing = NSRect(x: (b.width + notchWidth) / 2 + 6, y: 0,
                               width: max(0, (b.width - notchWidth) / 2 - ear - 20), height: topHeight)

        // Left of the camera: the meter, or a status dot for messages.
        switch mode {
        case .message:
            drawDot(at: NSPoint(x: leftWing.minX + 6, y: wingY), color: Self.saffron, pulse: false)
        default:
            drawBars(in: NSRect(x: leftWing.minX, y: wingY - 9, width: min(46, leftWing.width), height: 18))
        }

        // Right of the camera: what's happening.
        let (word, color): (String, NSColor) = {
            switch mode {
            case .listening: return ("Listening", .white)
            case .working: return ("Writing", .white)
            case .locked: return ("Hands-free", .white)
            case .editing: return ("Editing", .white)
            case .message: return ("Vaani", NSColor.white.withAlphaComponent(0.75))
            }
        }()
        var x = rightWing.minX
        if mode == .locked {
            drawDot(at: NSPoint(x: x + 4, y: wingY), color: NSColor.systemRed, pulse: true)
            x += 14
        }
        let attrs: [NSAttributedString.Key: Any] = [.font: wingFont, .foregroundColor: color]
        let size = (word as NSString).size(withAttributes: attrs)
        if x + size.width <= b.width - ear - 8 {
            (word as NSString).draw(at: NSPoint(x: x, y: wingY - size.height / 2), withAttributes: attrs)
        }

        // Underneath: the caption.
        if !caption.isEmpty {
            let cAttrs: [NSAttributedString.Key: Any] = [
                .font: captionFont,
                .foregroundColor: NSColor.white.withAlphaComponent(mode == .message ? 0.95 : 0.78),
            ]
            let s = caption as NSString
            let cs = s.size(withAttributes: cAttrs)
            let maxW = b.width - 2 * ear - 24
            let rect = NSRect(x: (b.width - min(cs.width, maxW)) / 2, y: topHeight + (Geometry.strip - cs.height) / 2 - 2,
                              width: min(cs.width, maxW), height: cs.height)
            s.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: cAttrs)
        }
    }

    /// Five gradient bars. They follow the voice while listening and roll in
    /// a gentle wave while the text is being written.
    private func drawBars(in r: NSRect) {
        let shape: [CGFloat] = [0.5, 0.8, 1.0, 0.8, 0.5]
        let colors = [Self.saffron, Self.saffron.blended(withFraction: 0.5, of: Self.pink)!, Self.pink,
                      Self.pink.blended(withFraction: 0.5, of: Self.violet)!, Self.violet]
        let barW: CGFloat = 4, gap = (r.width - barW * 5) / 4
        for i in 0..<5 {
            let amount: CGFloat
            switch mode {
            case .working: amount = 0.35 + 0.35 * (1 + sin(phase - CGFloat(i) * 0.9)) / 2
            default: amount = min(1, 0.18 + smoothed * shape[i] * 1.15 + 0.04 * sin(phase + CGFloat(i)))
            }
            let h = max(4, r.height * amount)
            let bar = NSRect(x: r.minX + CGFloat(i) * (barW + gap), y: r.midY - h / 2, width: barW, height: h)
            colors[i].setFill()
            NSBezierPath(roundedRect: bar, xRadius: barW / 2, yRadius: barW / 2).fill()
        }
    }

    private func drawDot(at c: NSPoint, color: NSColor, pulse: Bool) {
        let a = pulse ? 0.55 + 0.45 * (1 + sin(phase * 0.8)) / 2 : 1
        color.withAlphaComponent(a).setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)).fill()
    }
}
