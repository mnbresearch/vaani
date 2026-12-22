import AppKit
import SwiftUI
import VaaniCore

/// Holds settings for the SwiftUI window and saves on every change.
@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: Preferences { didSet { if settings != oldValue { save() } } }
    @Published var locales: [Locale] = []
    let url: URL
    var onChange: ((Preferences) -> Void)?
    var readKey: ((ProviderKind) -> String)?
    var writeKey: ((String, ProviderKind) -> Bool)?

    init(url: URL) {
        self.url = url
        settings = Preferences.load(from: url)
    }

    func save() {
        try? settings.save(to: url)
        onChange?(settings)
    }

    func hasKey(_ kind: ProviderKind) -> Bool { !(readKey?(kind) ?? "").isEmpty }

    func saveKey(_ key: String, for kind: ProviderKind) -> Bool {
        let ok = writeKey?(key.trimmingCharacters(in: .whitespacesAndNewlines), kind) ?? false
        onChange?(settings)          // re-wire cloud transcription with the new key
        objectWillChange.send()
        return ok
    }
}

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    init(store: SettingsStore) { self.store = store }
    @State private var newSpoken = ""
    @State private var newWritten = ""
    @State private var newTrigger = ""
    @State private var newSnippet = ""
    @State private var newWord = ""
    @State private var keyField = ""
    @State private var keyStatus = ""
    @State private var testing = false
    @State private var testResult = ""
    @State private var newAppStyle: WritingStyle = .professional
    @State private var newAppID = ""

    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            stylesTab.tabItem { Label("Styles", systemImage: "wand.and.stars") }
            ai.tabItem { Label("AI", systemImage: "sparkles") }
            lookTab.tabItem { Label("Look", systemImage: "textformat") }
            words.tabItem { Label("Words", systemImage: "character.book.closed") }
            snippets.tabItem { Label("Snippets", systemImage: "text.badge.plus") }
            help.tabItem { Label("Commands", systemImage: "mic") }
        }
        .padding(20)
        .frame(width: 620, height: 520)
    }

    private var general: some View {
        Form {
            Picker("Hold to talk", selection: $store.settings.triggerKey) {
                ForEach(TriggerKey.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            Picker("Mode", selection: $store.settings.triggerMode) {
                Text("Hold the key while speaking").tag(TriggerMode.hold)
                Text("Tap to start, tap to stop").tag(TriggerMode.toggle)
            }
            Picker("Language", selection: $store.settings.localeIdentifier) {
                ForEach(store.locales, id: \.identifier) { l in
                    Text(Locale.current.localizedString(forIdentifier: l.identifier) ?? l.identifier)
                        .tag(l.identifier.replacingOccurrences(of: "_", with: "-"))
                }
                if !store.locales.contains(where: { $0.identifier.replacingOccurrences(of: "_", with: "-") == store.settings.localeIdentifier }) {
                    Text(store.settings.localeIdentifier).tag(store.settings.localeIdentifier)
                }
            }
            Toggle("Remove “um”, “uh” and other fillers", isOn: $store.settings.processing.removeFillers)
            Toggle("Spoken commands (“new line”, “scratch that”)", isOn: $store.settings.processing.voiceCommands)
            Toggle("Add a space after each dictation", isOn: $store.settings.processing.trailingSpace)
            Toggle("Put my clipboard back after typing", isOn: $store.settings.restoreClipboard)
            Toggle("Keep the last 50 dictations on this Mac", isOn: $store.settings.keepHistory)
            Toggle("Play start and stop sounds", isOn: $store.settings.playSounds)
            Toggle("Double-tap the key to dictate hands-free", isOn: $store.settings.doubleTapLock)
            Text(store.settings.transcription == .onDevice
                 ? "Speech is turned into text by Apple's on-device model. Audio never leaves this Mac."
                 : "Speech is sent to your AI provider to be turned into text (Settings → AI).")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    // MARK: styles

    private var stylesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Default style", selection: $store.settings.style) {
                ForEach(WritingStyle.allCases) { st in Text("\(st.emoji)  \(st.label)").tag(st) }
            }
            Text(store.settings.style.blurb).font(.callout).foregroundStyle(.secondary)
            if store.settings.style.usesAI && !store.hasKey(store.settings.aiProvider) {
                Label("This style needs an API key (AI tab). Until then Vaani types your exact words.",
                      systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
            }
            Divider()
            Text("Per-app styles: Vaani switches style for the app you're typing in.").font(.callout)
            List {
                ForEach(store.settings.appStyles.sorted(by: { $0.key < $1.key }), id: \.key) { id, st in
                    HStack {
                        Text(appName(id)); Spacer(); Text("\(st.emoji) \(st.label)").foregroundStyle(.secondary)
                        Button { store.settings.appStyles[id] = nil } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                    }
                }
            }.frame(minHeight: 120)
            HStack {
                Picker("App", selection: $newAppID) {
                    Text("Choose a running app").tag("")
                    ForEach(runningApps(), id: \.0) { id, name in Text(name).tag(id) }
                }
                Picker("Style", selection: $newAppStyle) {
                    ForEach(WritingStyle.allCases) { st in Text("\(st.emoji) \(st.label)").tag(st) }
                }
                Button("Add") { store.settings.appStyles[newAppID] = newAppStyle; newAppID = "" }
                    .disabled(newAppID.isEmpty)
            }
            TextField("Your own preferences for every AI style (e.g. “British spelling, no exclamation marks”)",
                      text: $store.settings.customInstructions)
        }
    }

    private func runningApps() -> [(String, String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in app.bundleIdentifier.map { ($0, app.localizedName ?? $0) } }
            .sorted { $0.1.localizedCaseInsensitiveCompare($1.1) == .orderedAscending }
    }

    private func appName(_ id: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return id
    }

    // MARK: look

    private var lookTab: some View {
        Form {
            Section("Text Vaani types") {
                fontPicker("Font", selection: $store.settings.pasteFont, allowAppDefault: true)
                if !store.settings.pasteFont.isEmpty {
                    HStack {
                        Text("Size")
                        Slider(value: $store.settings.pasteFontSize, in: 10...32, step: 1)
                        Text("\(Int(store.settings.pasteFontSize)) pt").monospacedDigit().frame(width: 44)
                    }
                    Text("The quick brown fox jumps over the lazy dog. नमस्ते!")
                        .font(Font(Fonts.font(store.settings.pasteFont, size: CGFloat(store.settings.pasteFontSize))))
                        .lineLimit(2)
                    Text("Used where the app accepts styled text: Notes, Mail, Pages, TextEdit and web editors such as Google Docs. Plain fields like terminals and most chat boxes keep their own font.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Notch island") {
                fontPicker("Font", selection: $store.settings.islandFont, allowAppDefault: false)
                Button("Preview the island") { NotificationCenter.default.post(name: .vaaniPreviewIsland, object: nil) }
            }
            Section("Diagrams and charts") {
                fontPicker("Font", selection: $store.settings.diagramFont, allowAppDefault: false)
                Picker("Theme", selection: $store.settings.diagramTheme) {
                    ForEach(DiagramTheme.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Toggle("Hand-drawn look", isOn: $store.settings.diagramHandDrawn)
                Button("Preview a sample chart") { NotificationCenter.default.post(name: .vaaniPreviewDiagram, object: nil) }
            }
        }
    }

    /// Curated fonts first, each shown in its own face, then every installed family.
    private func fontPicker(_ title: String, selection: Binding<String>, allowAppDefault: Bool) -> some View {
        Picker(title, selection: selection) {
            if allowAppDefault { Text("Keep the app's own font").tag("") }
            ForEach(Typography.curated) { c in
                Text(c.label).font(Font(Fonts.font(c.id, size: 13))).tag(c.id)
            }
            Divider()
            ForEach(Fonts.installedFamilies.filter { f in !Typography.curated.contains { $0.id == f } }, id: \.self) { f in
                Text(f).tag(f)
            }
        }
    }

    // MARK: AI

    private var ai: some View {
        Form {
            Picker("Provider", selection: $store.settings.aiProvider) {
                ForEach(ProviderKind.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            HStack {
                SecureField(store.hasKey(store.settings.aiProvider) ? "Key saved in Keychain. Paste to replace" : "Paste your API key",
                            text: $keyField)
                Button("Save") {
                    keyStatus = store.saveKey(keyField, for: store.settings.aiProvider) ? "Saved to Keychain." : "Couldn't save to Keychain."
                    keyField = ""
                }.disabled(keyField.isEmpty)
                if store.hasKey(store.settings.aiProvider) {
                    Button("Remove") { _ = store.saveKey("", for: store.settings.aiProvider); keyStatus = "Key removed." }
                }
            }
            if !keyStatus.isEmpty { Text(keyStatus).font(.footnote).foregroundStyle(.secondary) }
            TextField("Model", text: $store.settings.aiModel, prompt: Text(store.settings.aiProvider.defaultModel))
            TextField("API base URL", text: $store.settings.aiBaseURL, prompt: Text(store.settings.aiProvider.defaultBaseURL))
            HStack {
                Button(testing ? "Testing…" : "Test connection") { test() }.disabled(testing || !store.hasKey(store.settings.aiProvider))
                Text(testResult).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
            Divider()
            Picker("Speech to text", selection: $store.settings.transcription) {
                ForEach(TranscriptionSource.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            TextField("Speech model", text: $store.settings.transcriptionModel,
                      prompt: Text(store.settings.aiProvider.defaultTranscriptionModel))
                .disabled(store.settings.transcription == .onDevice)
            Toggle("Edit Mode: select text, hold the key and say how to change it", isOn: $store.settings.editMode)
            Toggle("Use the text around the cursor for names and tone", isOn: $store.settings.useContext)
            Text("""
                With an AI style, only the transcript text goes to \(store.settings.aiProvider.label). With Edit Mode, the \
                selected text does too, and with context, up to 1,200 characters before the cursor. Cloud speech-to-text \
                sends your audio. Exact style with on-device speech sends nothing. Your key is stored in the macOS Keychain.
                """).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func test() {
        testing = true; testResult = ""
        let key = store.readKey?(store.settings.aiProvider) ?? ""
        let client = AIClient(config: store.settings.providerConfig(apiKey: key))
        Task {
            do {
                let out = try await client.complete(
                    system: AIPrompt.system(style: .genZ, vocabulary: [], customInstructions: ""),
                    user: AIPrompt.user(transcript: "The meeting has been moved to Friday at three.", context: nil))
                testResult = "Works ✓  “\(AIPrompt.sanitize(out, style: .genZ))”"
            } catch {
                testResult = error.localizedDescription
            }
            testing = false
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Replacements: when Vaani hears the phrase on the left, it writes the one on the right.")
                .font(.callout)
            List {
                ForEach(store.settings.processing.replacements) { r in
                    HStack { Text(r.spoken); Spacer(); Image(systemName: "arrow.right"); Spacer(); Text(r.written).bold() }
                }
                .onDelete { store.settings.processing.replacements.remove(atOffsets: $0) }
            }
            HStack {
                TextField("Heard as (e.g. nyaya ai)", text: $newSpoken)
                TextField("Write (e.g. NyayaAI)", text: $newWritten)
                Button("Add") {
                    store.settings.processing.replacements.append(Replacement(spoken: newSpoken, written: newWritten))
                    newSpoken = ""; newWritten = ""
                }.disabled(newSpoken.isEmpty || newWritten.isEmpty)
            }
            Divider()
            Text("Vocabulary: names and terms to listen out for. Takes effect on the next dictation.")
                .font(.callout)
            HStack {
                TextField("Add a word or name", text: $newWord).onSubmit(addWord)
                Button("Add", action: addWord).disabled(newWord.isEmpty)
            }
            ScrollView(.horizontal) {
                HStack {
                    ForEach(store.settings.vocabulary, id: \.self) { w in
                        Button { store.settings.vocabulary.removeAll { $0 == w } } label: {
                            Label(w, systemImage: "xmark.circle.fill")
                        }.buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private func addWord() {
        let w = newWord.trimmingCharacters(in: .whitespaces)
        if !w.isEmpty, !store.settings.vocabulary.contains(w) { store.settings.vocabulary.append(w) }
        newWord = ""
    }

    private var snippets: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Say “insert” and the name, for example “insert signature”, to type the saved text.")
                .font(.callout)
            List {
                ForEach(store.settings.processing.snippets) { s in
                    VStack(alignment: .leading) {
                        Text("insert \(s.trigger)").bold()
                        Text(s.text).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                .onDelete { store.settings.processing.snippets.remove(atOffsets: $0) }
            }
            TextField("Name (e.g. signature)", text: $newTrigger)
            TextEditor(text: $newSnippet).frame(height: 60).border(Color.secondary.opacity(0.3))
            Button("Add snippet") {
                store.settings.processing.snippets.append(Snippet(trigger: newTrigger.lowercased(), text: newSnippet))
                newTrigger = ""; newSnippet = ""
            }.disabled(newTrigger.isEmpty || newSnippet.isEmpty)
        }
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Say these while dictating").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                row("new line", "line break")
                row("new paragraph", "blank line")
                row("comma, full stop, colon, semicolon", ", . : ;")
                row("question mark, exclamation mark", "? !")
                row("open bracket, close bracket", "( )")
                row("scratch that", "deletes the sentence before it")
                row("insert <snippet name>", "types a saved snippet")
            }
            Text("Edit Mode").font(.headline).padding(.top, 8)
            Text("Select text in any app, hold the key and say what to do: “make this shorter”, “turn this into bullets”, “translate to Hindi”, “fix the grammar”. The selection is replaced.")
                .foregroundStyle(.secondary)
            Text("Hands-free").font(.headline).padding(.top, 8)
            Text("Double-tap the key to keep listening without holding it. Tap once more to stop.")
                .foregroundStyle(.secondary)
            Spacer()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ a: String, _ b: String) -> some View {
        GridRow { Text("“\(a)”").bold(); Text(b).foregroundStyle(.secondary) }
    }
}

extension Notification.Name {
    static let vaaniPreviewIsland = Notification.Name("vaani.preview.island")
    static let vaaniPreviewDiagram = Notification.Name("vaani.preview.diagram")
}
