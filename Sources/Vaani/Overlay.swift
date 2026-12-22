import AppKit

/// A small pill at the bottom of the screen that shows Vaani is listening,
/// with a live level meter. It never takes focus, so typing goes on landing
/// in the app you were using.
final class Overlay {
    enum State { case listening(String), working(String), message(String) }

    private let panel: NSPanel
    private let label = NSTextField(labelWithString: "")
    private let meter = LevelMeter()
    private var hideWork: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 220, height: 40),
                        styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let bg = NSVisualEffectView(frame: panel.contentView!.bounds)
        bg.material = .hudWindow
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 20
        bg.layer?.masksToBounds = true
        bg.autoresizingMask = [.width, .height]
        panel.contentView = bg

        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        meter.frame = NSRect(x: 16, y: 12, width: 44, height: 16)
        label.frame = NSRect(x: 70, y: 11, width: 140, height: 18)
        bg.addSubview(meter)
        bg.addSubview(label)
    }

    func show(_ state: State) {
        hideWork?.cancel()
        switch state {
        case .listening(let t): label.stringValue = t; meter.isHidden = false; meter.level = 0
        case .working(let t): label.stringValue = t; meter.isHidden = false; meter.level = 0
        case .message(let m): label.stringValue = m; meter.isHidden = true
        }
        let textW = label.intrinsicContentSize.width
        let width: CGFloat = meter.isHidden ? min(460, max(180, textW + 40)) : min(460, max(220, textW + 86))
        label.frame.origin.x = meter.isHidden ? 20 : 70
        label.frame.size.width = width - label.frame.origin.x - 12
        position(width: width)
        panel.orderFrontRegardless()
        if case .message = state { hide(after: 3) }
    }

    func setLevel(_ level: Float) { meter.level = CGFloat(level) }

    func hide(after seconds: Double = 0) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil) }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func position(width: CGFloat) {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let f = screen?.visibleFrame else { return }
        panel.setFrame(NSRect(x: f.midX - width / 2, y: f.minY + 60, width: width, height: 40), display: true)
    }
}

/// Five bars that rise with the microphone level.
final class LevelMeter: NSView {
    var level: CGFloat = 0 { didSet { smoothed = smoothed * 0.6 + level * 0.4; needsDisplay = true } }
    private var smoothed: CGFloat = 0
    private let shape: [CGFloat] = [0.45, 0.75, 1.0, 0.75, 0.45]

    override func draw(_ dirty: NSRect) {
        let barW: CGFloat = 5, gap = (bounds.width - barW * 5) / 4
        NSColor.controlAccentColor.setFill()
        for (i, s) in shape.enumerated() {
            let h = max(3, bounds.height * min(1, 0.15 + smoothed * s))
            let r = NSRect(x: CGFloat(i) * (barW + gap), y: (bounds.height - h) / 2, width: barW, height: h)
            NSBezierPath(roundedRect: r, xRadius: 2.5, yRadius: 2.5).fill()
        }
    }
}
