# Changelog

## 0.4.1

- Fix: paste (⌘V), copy, cut, select all and undo did nothing in Settings text boxes, including the API key box. A menu-bar app has no main menu, and macOS routes those shortcuts through one; Vaani now installs a hidden Edit menu.
- Builds are signed with a fixed certificate when one is available, so macOS keeps Microphone and Accessibility permissions across updates.

## 0.4.0 (2026-12-22)

- Setup window on first launch: checks for the microphone, Accessibility and the speech model, with buttons to fix each, and a box to practise a dictation in. Reopen it from the menu with Setup & practice.
- Downloadable build: `Vaani.zip` is attached to each GitHub release (Apple silicon, not notarised yet; see Install).
- `Vaani setup-demo` command-line mode for screenshots.

## 0.3.0 (2026-12-22)

- Auto style: Vaani decides between clean text, a list, an email or a chart from what you said and the app you're in.
- Diagram & chart style now makes pie, bar, timeline, Gantt, sequence, mind map and state diagrams, not just flowcharts; diagrams fill the preview window.
- Fonts: type in a chosen font (rich text and HTML on the clipboard) in apps that accept styled text; choose the notch island's font.
- Diagram looks: Vaani, Classic, Dark, Forest and Neutral themes, your font, optional hand-drawn style.

## 0.2.0 (2026-12-22)

- Notch indicator: a black island grows out of the MacBook notch with a gradient sound meter, status, and style or hint underneath; it hangs from the top centre on screens without a notch.
- AI styles with your own key: Clean, Professional, Friendly, Gen Z, Hinglish, Translate to English, Bullet points, Email, AI prompt, Flowchart.
- xAI Grok support (Responses API, `grok-4.3` by default) and any OpenAI-compatible provider (OpenAI, Groq, Ollama, LM Studio).
- Optional cloud speech-to-text (Grok `grok-voice-transcribe-2.0` or Whisper) for better Hindi and Hinglish.
- Edit Mode: select text, hold the key, say how to change it.
- Per-app styles, custom preferences for every AI style, optional context from the text around the cursor.
- Double-tap to dictate hands-free.
- Flowchart preview window (Mermaid pinned with an integrity hash), Save SVG, Open in Mermaid Live.
- API keys stored in the macOS Keychain. If the AI fails, plain text is typed instead.

## 0.1.0 (2026-12-22)

First release.

- Hold-to-talk or tap-to-toggle dictation on Right Option, Right Command or Fn.
- On-device recognition: SpeechAnalyzer on macOS 26, SFSpeechRecognizer (on-device only) on macOS 14–15.
- Filler removal, spoken commands, "scratch that", replacements, vocabulary hints and snippets.
- Pastes into any app and restores the clipboard.
- Recent history (last 50, local only), listening overlay with level meter, settings window.
- `Vaani transcribe <file>` command and a word-error-rate benchmark.
