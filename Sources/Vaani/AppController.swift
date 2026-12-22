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
    private var welcomeWindow: NSWindow?
    private let setup = SetupStatus()
    private var setupTimer: Timer?
    private var engineReady = false

    private enum Phase { case starting, ready, recording, working, failed(String) }
    private var phase: Phase = .starting { didSet { refreshIcon() } }

    private let router = BufferRouter()
    private var startedAt = Date()
    private var targetApp: NSRunningApplication?
    private var hotkeyActive = false
    private var permissionTimer: Timer?

    // Per-dictation state, fixed when the key goes down.
    private var activeStyle: WritingStyle = .exact
    private var editSelection: String?
    private var fieldContext: String?
    private var aiNote: String?
    private var locked = false
    private var taps = DoubleTapDetector()
    private var lastFlowchart: String?

    private var apiKey: String { Keychain.read(account: settings.aiProvider.rawValue) }
    private var aiClient: AIClient? {
        let key = apiKey
        return key.isEmpty ? nil : AIClient(config: settings.providerConfig(apiKey: key))
    }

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
        store.readKey = { Keychain.read(account: $0.rawValue) }
        store.writeKey = { key, kind in Keychain.write(key, account: kind.rawValue) }
        engine.cloudClient = settings.transcription == .cloud ? aiClient : nil
        applyLook(settings)

        NotificationCenter.default.addObserver(forName: .vaaniPreviewIsland, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.overlay.show(.listening("Listening · \(self?.settings.style.emoji ?? "") \(self?.settings.style.label ?? "")"))
                self?.overlay.hide(after: 3)
            }
        }
        NotificationCenter.default.addObserver(forName: .vaaniPreviewDiagram, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { FlowchartWindow.shared.show(FlowchartWindow.sample) }
        }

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
        if !settings.setupShown || !hotkeyActive { openWelcome() }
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
                Task { @MainActor in
                    self?.statusItem.button?.toolTip = "Downloading speech model… \(Int(p * 100))%"
                    self?.setup.modelNote = "Downloading the speech model… \(Int(p * 100))%"
                }
            }
            engineReady = true
            phase = .ready
        } catch {
            setup.modelNote = error.localizedDescription
            phase = .failed(error.localizedDescription)
        }
    }

    private func apply(_ s: Preferences) {
        if hotkey.key != s.triggerKey {
            hotkey.key = s.triggerKey
            if hotkeyActive { hotkeyActive = hotkey.start() }
        }
        let cloud = s.transcription == .cloud ? aiClient : nil
        if engine.localeIdentifier != s.localeIdentifier || engine.vocabulary != s.vocabulary
            || engine.cloudClient?.config != cloud?.config {
            engine.localeIdentifier = s.localeIdentifier
            engine.vocabulary = s.vocabulary
            engine.cloudClient = cloud
            Task { await prepareEngine() }
        }
        if !s.keepHistory { history.clear(); saveHistory() }
        applyLook(s)
        refreshIcon()
    }

    private func applyLook(_ s: Preferences) {
        overlay.fontID = s.islandFont
        FlowchartWindow.shared.look = .init(theme: s.diagramTheme, fontID: s.diagramFont, handDrawn: s.diagramHandDrawn)
    }

    // MARK: key handling

    private var isRecording: Bool { if case .recording = phase { return true }; return false }

    private func keyDown() {
        switch settings.triggerMode {
        case .toggle:
            isRecording ? end() : begin()
        case .hold:
            if locked { locked = false; end(); return }       // tap to stop a locked dictation
            let double = settings.doubleTapLock && taps.press(at: Date())
            begin()
            if double, isRecording {
                locked = true
                overlay.show(.listening("Locked · tap \(settings.triggerKey.shortLabel) to stop"))
            }
        }
    }

    private func keyUp() {
        guard settings.triggerMode == .hold else { return }
        taps.release(at: Date())
        if locked { return }
        end()
    }

    /// The trigger key was used as part of a shortcut: throw the recording away.
    private func chord() {
        guard isRecording, settings.triggerMode == .hold, !locked else { return }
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
        // Decide style, Edit Mode and context now, while the user's field still has focus.
        let hasKey = !apiKey.isEmpty
        let wanted = settings.style(forApp: targetApp?.bundleIdentifier)
        activeStyle = wanted.usesAI && !hasKey ? .exact : wanted
        aiNote = wanted.usesAI && !hasKey ? "Add an API key in Settings → AI to use \(wanted.label)" : nil
        editSelection = settings.editMode && hasKey ? FocusContext.selectedText() : nil
        fieldContext = settings.useContext && activeStyle.usesAI && editSelection == nil ? FocusContext.textBeforeCursor() : nil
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
        overlay.show(.listening(editSelection != nil ? "Say how to change the selection…"
                                : "Listening · \(activeStyle.emoji) \(activeStyle == .exact ? "Exact" : activeStyle.label)"))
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
        locked = false
        phase = .working
        overlay.show(.working(editSelection != nil || activeStyle.usesAI ? "Writing with AI…" : "Writing…"))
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
        router.reset()
        let local = TextProcessor.process(raw ?? "", options: settings.processing)
        let spoken = local.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spoken.isEmpty else {
            phase = .ready
            overlay.show(.message("Didn't catch that"))
            return
        }
        let style = activeStyle
        let selection = editSelection
        let context = fieldContext
        guard selection != nil || style.usesAI, let client = aiClient else {
            phase = .ready
            deliver(local, style: .exact)
            return
        }
        Task {
            do {
                let out: String
                if let selection {
                    out = try await client.complete(system: AIPrompt.editSystem,
                                                    user: AIPrompt.editUser(instruction: spoken, selection: selection))
                } else {
                    out = try await client.complete(
                        system: AIPrompt.system(style: style, vocabulary: settings.vocabulary,
                                                customInstructions: settings.customInstructions),
                        user: AIPrompt.user(transcript: spoken, context: context, appName: targetApp?.localizedName))
                }
                phase = .ready
                let clean = AIPrompt.sanitize(out, style: style)
                guard !clean.isEmpty else { overlay.show(.message("Didn't catch that")); return }
                deliver(selection != nil ? clean : withSpacing(clean, style: style), style: style)
            } catch {
                phase = .ready
                if selection != nil {
                    // Never paste the spoken instruction over the user's selection.
                    overlay.show(.message("Edit failed: \(error.localizedDescription)"))
                } else {
                    deliver(local, style: .exact)
                    overlay.show(.message("AI unavailable, typed plain text. \(error.localizedDescription)"))
                }
            }
        }
    }

    /// Short styles flow into a sentence, so they get a trailing space;
    /// block styles (lists, emails, diagrams) don't.
    private func withSpacing(_ text: String, style: WritingStyle) -> String {
        let block: Set<WritingStyle> = [.bullets, .email, .prompt, .flowchart]
        let multiline = text.contains("\n")
        return block.contains(style) || multiline || !settings.processing.trailingSpace ? text : text + " "
    }

    private func deliver(_ text: String, style: WritingStyle) {
        if let note = aiNote { overlay.show(.message(note)) } else { overlay.hide() }
        // Make sure the paste lands where the user was typing.
        if let app = targetApp, app != NSWorkspace.shared.frontmostApplication { app.activate() }
        let diagram = AIPrompt.isMermaid(text)
        // Diagram code is pasted plain; everything else in the chosen font, if any.
        TextInserter.insert(text, restoreClipboard: settings.restoreClipboard,
                            fontID: diagram ? "" : settings.pasteFont, size: settings.pasteFontSize)
        if diagram, style == .flowchart || style == .auto {
            lastFlowchart = text
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { FlowchartWindow.shared.show(text) }
        }
        if settings.keepHistory {
            history.add(HistoryEntry(text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                                     appName: targetApp?.localizedName, style: style))
            saveHistory()
        }
    }

    private func abandon() {
        recorder.stop()
        router.session?.cancel()
        router.reset()
        overlay.hide()
        locked = false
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

        let styleItem = NSMenuItem(title: "Style: \(settings.style.emoji) \(settings.style.label)", action: nil, keyEquivalent: "")
        let styles = NSMenu()
        let hasKey = !apiKey.isEmpty
        for st in WritingStyle.allCases {
            let it = item("\(st.emoji)  \(st.label)", #selector(pickStyle(_:)))
            it.representedObject = st.rawValue
            it.state = st == settings.style ? .on : .off
            it.toolTip = st.blurb
            if st.usesAI && !hasKey { it.isEnabled = false }
            styles.addItem(it)
        }
        if !hasKey {
            styles.addItem(.separator())
            styles.addItem(item("Add an API key to unlock AI styles…", #selector(openSettings)))
        }
        styleItem.submenu = styles
        menu.addItem(styleItem)
        if let fc = lastFlowchart, !fc.isEmpty {
            menu.addItem(item("Show last \((AIPrompt.diagramKind(fc) ?? "diagram").lowercased())", #selector(showFlowchart)))
        }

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
        menu.addItem(item("Setup & practice…", #selector(openWelcome)))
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
            let how = settings.triggerMode == .hold ? (settings.doubleTapLock ? "Hold (or double-tap)" : "Hold") : "Tap"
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

    @objc private func pickStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let st = WritingStyle(rawValue: raw) else { return }
        store.settings.style = st
    }

    @objc private func showFlowchart() {
        if let fc = lastFlowchart { FlowchartWindow.shared.show(fc) }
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

    // MARK: first-run setup

    private func refreshSetup() {
        setup.microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        setup.accessibility = TextInserter.hasAccessibility
        setup.modelReady = engineReady
        if engineReady { setup.modelNote = "Ready · \(engine.engineName), on this Mac" }
        setup.keyLabel = settings.triggerKey.label
        setup.holdToTalk = settings.triggerMode == .hold
        setup.hasAIKey = !apiKey.isEmpty
    }

    @objc private func openWelcome() {
        refreshSetup()
        if welcomeWindow == nil {
            let view = WelcomeView(
                status: setup,
                openMicrophone: {
                    Task { @MainActor in
                        if !(await AudioRecorder.requestPermission()) {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                        }
                    }
                },
                openAccessibility: { [weak self] in self?.openAccessibility() },
                openSettings: { [weak self] in self?.openSettings() },
                done: { [weak self] in self?.closeWelcome() })
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.title = "Set up Vaani"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            welcomeWindow = w
        }
        setupTimer?.invalidate()
        setupTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshSetup() }
        }
        NSApp.activate(ignoringOtherApps: true)
        welcomeWindow?.center()
        welcomeWindow?.makeKeyAndOrderFront(nil)
    }

    private func closeWelcome() {
        setupTimer?.invalidate(); setupTimer = nil
        welcomeWindow?.close()
        if !store.settings.setupShown { store.settings.setupShown = true }
    }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(string: "Private voice typing for macOS. Speech is recognised on this Mac by \(engine.engineName). Open source under the MIT license. By MNB Research."),
        ])
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
