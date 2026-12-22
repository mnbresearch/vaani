import SwiftUI
import VaaniCore

/// Holds settings for the SwiftUI window and saves on every change.
@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: Preferences { didSet { if settings != oldValue { save() } } }
    @Published var locales: [Locale] = []
    let url: URL
    var onChange: ((Preferences) -> Void)?

    init(url: URL) {
        self.url = url
        settings = Preferences.load(from: url)
    }

    func save() {
        try? settings.save(to: url)
        onChange?(settings)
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

    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            words.tabItem { Label("Words", systemImage: "character.book.closed") }
            snippets.tabItem { Label("Snippets", systemImage: "text.badge.plus") }
            help.tabItem { Label("Commands", systemImage: "mic") }
        }
        .padding(20)
        .frame(width: 560, height: 460)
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
            Text("Speech is turned into text by Apple's on-device model. Audio never leaves this Mac.")
                .font(.footnote).foregroundStyle(.secondary)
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
            Spacer()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ a: String, _ b: String) -> some View {
        GridRow { Text("“\(a)”").bold(); Text(b).foregroundStyle(.secondary) }
    }
}
