import AppKit
import AVFoundation
import SwiftUI
import VaaniCore

/// Ties the pieces together: key -> microphone -> speech model -> cleanup -> paste.
@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Vaani", isDirectory: true)
    private lazy var store = SettingsStore(url: support.appendingPathComponent("settings.json"))
    private var settings: Preferences { store.settings }
    private var history = History()
    private var historyURL: URL { support.appendingPathComponent("history.json") }

    private var statusItem: NSStatusItem!
    private let overlay = Overlay()
    private let recorder = AudioRecorder()
    private var hotkey: HotkeyMonitor!
    private var engine: SpeechEngine!
    private var settingsWindow: NSWindow?

    private enum Phase { case starting, ready, recording, working, failed(String) }
    private var phase: Phase = .starting { didSet { refreshIcon() } }

    private let router = BufferRouter()
    private var startedAt = Date()
    private var targetApp: NSRunningApplication?
    private var hotkeyActive = false
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ note: Notification) {
        if let data = try? Data(contentsOf: historyURL), let h = try? JSONDecoder().decode(History.self, from: data) {
            history = h
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        refreshIcon()

        engine = SpeechEngine(localeIdentifier: settings.localeIdentifier, vocabulary: settings.vocabulary)
        hotkey = HotkeyMonitor(key: settings.triggerKey)
        hotkey.onPress = { [weak self] in self?.keyDown() }
        hotkey.onRelease = { [weak self] in self?.keyUp() }
        hotkey.onChord = { [weak self] in self?.chord() }
        store.onChange = { [weak self] s in self?.apply(s) }

        Task { await startUp() }
    }

    // MARK: start-up and permissions

    private func startUp() async {
        store.locales = await SpeechEngine.supportedLocales()
        guard await AudioRecorder.requestPermission() else {
            phase = .failed("Microphone access is off. Allow Vaani in System Settings → Privacy & Security → Microphone.")
            return
        }
        startHotkey()
        await prepareEngine()
    }

    private func startHotkey() {
        hotkeyActive = TextInserter.hasAccessibility && hotkey.start()
        if hotkeyActive { permissionTimer?.invalidate(); permissionTimer = nil; return }
        TextInserter.askForAccessibility()
        // Check again every two seconds until the user flips the switch.
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, TextInserter.hasAccessibility else { return }
                self.startHotkey()
                self.refreshIcon()
            }
        }
        refreshIcon()
    }

    private func prepareEngine() async {
        phase = .starting
        do {
            try await engine.prepare { [weak self] p in
                Task { @MainActor in self?.statusItem.button?.toolTip = "Downloading speech model… \(Int(p * 100))%" }
            }
            phase = .ready
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func apply(_ s: Preferences) {
        if hotkey.key != s.triggerKey {
            hotkey.key = s.triggerKey
            if hotkeyActive { hotkeyActive = hotkey.start() }
        }
        if engine.localeIdentifier != s.localeIdentifier || engine.vocabulary != s.vocabulary {
            engine.localeIdentifier = s.localeIdentifier
            engine.vocabulary = s.vocabulary
            Task { await prepareEngine() }
        }
        if !s.keepHistory { history.clear(); saveHistory() }
        refreshIcon()
    }

    // MARK: key handling

    private var isRecording: Bool { if case .recording = phase { return true }; return false }

    private func keyDown() {
        switch settings.triggerMode {
        case .hold: begin()
        case .toggle: isRecording ? end() : begin()
        }
    }

    private func keyUp() {
        if settings.triggerMode == .hold { end() }
    }

    /// The trigger key was used as part of a shortcut: throw the recording away.
    private func chord() {
        guard isRecording, settings.triggerMode == .hold else { return }
        abandon()
    }

    // MARK: dictation

    private func begin() {
        guard case .ready = phase else {
            if case .failed(let why) = phase { overlay.show(.message(why)) }
            return
        }
        targetApp = NSWorkspace.shared.frontmostApplication
        startedAt = Date()
        router.reset()
        let router = self.router
        recorder.onBuffer = { buffer in router.push(buffer) }
        recorder.onLevel = { [weak self] level in DispatchQueue.main.async { self?.overlay.setLevel(level) } }
        do { try recorder.start() } catch {
            overlay.show(.message("Could not start the microphone."))
            return
        }
        phase = .recording
        if settings.playSounds { NSSound(named: "Tink")?.play() }
        overlay.show(.listening)
        Task {
            do {
                let s = try await engine.takeSession()
                guard isRecording || { if case .working = phase { return true }; return false }() else {
                    s.cancel(); return          // dictation was abandoned meanwhile
                }
                router.attach(s)
            } catch {
                abandon()
                phase = .failed(error.localizedDescription)
                overlay.show(.message(error.localizedDescription))
            }
        }
    }

    private func end() {
        guard isRecording else { return }
        recorder.stop()
        if Date().timeIntervalSince(startedAt) < 0.3 { abandon(); return }   // a tap, not speech
        phase = .working
        overlay.show(.working)
        if settings.playSounds { NSSound(named: "Pop")?.play() }
        Task {
            // The session may still be warming up if the dictation was very short.
            var waited = 0
            while router.session == nil && waited < 50 { try? await Task.sleep(nanoseconds: 100_000_000); waited += 1 }
            guard let s = router.session else { finishWith(nil); return }
            do {
                let raw = try await s.finish()
                finishWith(raw)
            } catch {
                overlay.show(.message("Could not transcribe: \(error.localizedDescription)"))
                phase = .ready
            }
        }
    }

    private func finishWith(_ raw: String?) {
        phase = .ready
        router.reset()
        let text = TextProcessor.process(raw ?? "", options: settings.processing)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            overlay.show(.message("Didn't catch that"))
            return
        }
        overlay.hide()
        // Make sure the paste lands where the user was typing.
        if let app = targetApp, app != NSWorkspace.shared.frontmostApplication { app.activate() }
        TextInserter.insert(text, restoreClipboard: settings.restoreClipboard)
        if settings.keepHistory {
            history.add(HistoryEntry(text: text.trimmingCharacters(in: .whitespacesAndNewlines), appName: targetApp?.localizedName))
            saveHistory()
        }
    }

    private func abandon() {
        recorder.stop()
        router.session?.cancel()
        router.reset()
        overlay.hide()
        if isRecording { phase = .ready }
    }

    private func saveHistory() {
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(history).write(to: historyURL, options: .atomic)
    }

    // MARK: menu

    private func refreshIcon() {
        guard let button = statusItem?.button else { return }
        let name: String
        switch phase {
        case .recording: name = "waveform.circle.fill"
        case .working: name = "ellipsis.circle"
        case .failed: name = "exclamationmark.triangle"
        case .starting: name = "waveform.badge.ellipsis"
        case .ready: name = hotkeyActive ? "waveform" : "exclamationmark.triangle"
        }
        button.image = NSImage(systemSymbolName: name, accessibilityDescription: "Vaani")
        button.image?.isTemplate = true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(disabled(statusLine()))
        if !hotkeyActive {
            menu.addItem(item("Allow Accessibility access…", #selector(openAccessibility)))
        }
        menu.addItem(.separator())

        let recent = NSMenuItem(title: "Recent dictations", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        if history.entries.isEmpty { sub.addItem(disabled("Nothing yet")) }
        for (i, e) in history.entries.prefix(10).enumerated() {
            let title = e.text.count > 60 ? String(e.text.prefix(57)) + "…" : e.text
            let it = item(title.replacingOccurrences(of: "\n", with: " ⏎ "), #selector(copyEntry(_:)))
            it.tag = i
            it.toolTip = "Click to copy" + (e.appName.map { " · typed into \($0)" } ?? "")
            sub.addItem(it)
        }
        if !history.entries.isEmpty {
            sub.addItem(.separator())
            sub.addItem(item("Clear history", #selector(clearHistory)))
        }
        recent.submenu = sub
        menu.addItem(recent)
        if history.wordCount > 0 {
            let minutes = Double(history.wordCount) / 40
            menu.addItem(disabled("\(history.wordCount) words in recent history · about \(Int(minutes.rounded())) min of typing at 40 wpm"))
        }
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(item("About Vaani", #selector(about)))
        menu.addItem(item("Quit Vaani", #selector(quit), key: "q"))
    }

    private func statusLine() -> String {
        switch phase {
        case .starting: return "Getting the speech model ready…"
        case .recording: return "Listening…"
        case .working: return "Writing…"
        case .failed(let why): return why
        case .ready:
            let how = settings.triggerMode == .hold ? "Hold" : "Tap"
            return hotkeyActive ? "\(how) \(settings.triggerKey.label) to dictate" : "Needs Accessibility access to hear the key"
        }
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        return it
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        it.isEnabled = false
        return it
    }

    @objc private func copyEntry(_ sender: NSMenuItem) {
        guard history.entries.indices.contains(sender.tag) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(history.entries[sender.tag].text, forType: .string)
    }

    @objc private func clearHistory() { history.clear(); saveHistory() }

    @objc private func openAccessibility() {
        TextInserter.askForAccessibility()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store)))
            w.title = "Vaani Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(string: "Private voice typing for macOS. Speech is recognised on this Mac by \(engine.engineName). Open source under the MIT license. By MNB Research."),
        ])
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
