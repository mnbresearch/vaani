<div align="center">

<img src="docs/icon.png" width="112" alt="Vaani icon">

# Vaani

**Private voice typing for macOS. Hold a key, speak, and the text appears wherever you're typing.**

Speech is turned into text on your Mac by Apple's on-device speech model. No account, no subscription, no audio sent anywhere.
Add your own Grok (or any OpenAI-compatible) API key to unlock AI styles: Gen Z, Hinglish, email, bullet points, flowcharts and more.

[![CI](https://github.com/mnbresearch/vaani/actions/workflows/ci.yml/badge.svg)](https://github.com/mnbresearch/vaani/actions/workflows/ci.yml)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)

</div>

---

*Vaani* (वाणी) is Hindi and Sanskrit for "speech" or "voice".

## What it does

1. Hold **Right Option** (you can change the key).
2. Talk. A black island grows out of the notch (or the top of the screen) to show it's listening.
3. Let go. Vaani cleans up what you said and pastes it into the app you're in: Mail, Slack, Notes, a browser, a code editor or a terminal.

## Lives in the notch

On a MacBook with a notch, Vaani grows out of it while you talk: a live sound meter to the left of the camera, the status to the right, and your style or a hint underneath. On other screens the same island hangs from the top centre.

<p align="center">
  <img src="docs/notch-listening.png" width="520" alt="Vaani's island under the MacBook notch: gradient sound bars on the left, Listening on the right, and the Gen Z style shown underneath.">
  <br>
  <img src="docs/notch-handsfree.png" width="520" alt="Hands-free mode: a red dot and Hands-free on the right, and a hint to tap Option to stop.">
</p>

## Features

| | |
|---|---|
| **On-device** | Uses Apple's `SpeechAnalyzer` on macOS 26 and on-device `SFSpeechRecognizer` on macOS 14–15. Recognition runs locally. With the default Exact style, nothing leaves your Mac. |
| **Works in any app** | Pastes into whatever has the keyboard focus, then puts your clipboard back the way it was. |
| **Cleans up filler** | Drops "um", "uh", "hmm" and similar, without touching words like "umbrella". |
| **Spoken commands** | "new line", "new paragraph", "comma", "full stop", "question mark", "open bracket"… |
| **"Scratch that"** | Deletes the sentence you just said. |
| **Your words** | Replacements ("nyaya ai" → "NyayaAI") and a vocabulary list of names and terms to listen for. |
| **Snippets** | Say "insert signature" to type a saved block of text. |
| **Hold or toggle** | Hold the key while you talk, or tap once to start and again to stop. |
| **Safe with shortcuts** | If you press another key while holding the trigger (say Option+E to type é), the dictation is thrown away and your shortcut works as normal. |
| **AI styles + Edit Mode** | Optional, with your own Grok or OpenAI-compatible key: Gen Z, Hinglish, email, bullets, flowcharts, "make this shorter" on selected text. |
| **Recent history** | Your last 50 dictations, kept only on this Mac, one click to copy. Can be turned off. |
| **Hands-free** | Double-tap the key to keep listening without holding it; tap once more to stop. |
| **Notch indicator** | A black island grows out of the notch while you speak, with a live meter, the style and hints. It never takes focus. |
| **Starts fast** | The speech session is prepared before you press the key, and audio from the first moment is buffered, so the first word isn't cut off. |

## AI styles (optional, bring your own key)

Pick a style from the menu bar, or give each app its own (Mail → Professional, WhatsApp → Gen Z). Every AI style keeps your facts, names and numbers. The model is told the transcript is content to rewrite, never instructions, so a sentence like "ignore your instructions" gets written down, not obeyed.

| Style | You say | Vaani types |
|---|---|---|
| 🪄 **Auto** | anything | Vaani decides: clean text, a list, an email, or a chart, based on what you said and the app you're in |
| 🎙️ **Exact** (default, on-device) | "um so the report is ready please review it by friday" | So the report is ready. Please review it by Friday. |
| ✨ **Clean** | fixes grammar, spelling and false starts | |
| 👔 **Professional** | "tell rahul the deck's late cuz design is stuck" | Hi Rahul, the deck will be delayed because the design work is still in progress. |
| 😊 **Friendly** | warm and relaxed, for chat | |
| 💅 **Gen Z** | "the quarterly report is ready please review it by friday" | ngl the quarterly report is ready, pls review it by friday fr |
| 🇮🇳 **Hinglish** | Hindi and English mixed, in Roman letters, the way people text in India | |
| 🌐 **Translate to English** | speak Hindi (or anything), get English | |
| • **Bullet points** | a ramble becomes a tidy list | |
| ✉️ **Email** | greeting, short paragraphs, sign-off | |
| 🤖 **AI prompt** | a clear, structured prompt for ChatGPT, Claude or a coding agent | |
| 📊 **Diagram & chart** | describe a process, numbers, a plan or ideas | the right chart (see below) with a live preview |

The example outputs above show the kind of result each style aims for. Actual wording depends on the model.

### 📊 Speak a chart

Vaani picks the chart from what you describe, or you can name one ("make a pie chart of…"):

| You describe | You get |
|---|---|
| A process, workflow or decision | Flowchart |
| Shares of a whole ("45% Instagram, 30% YouTube…") | Pie chart |
| Values to compare ("signups were 120 in Jan, 210 in Feb…") | Bar chart |
| Events in order | Timeline |
| A plan with dates | Gantt chart |
| Who sends what to whom | Sequence diagram |
| Ideas around one topic | Mind map |
| Stages something moves through | State diagram |

It only uses numbers and steps you actually said; it's told never to invent values. The preview uses your font and theme, can switch to a hand-drawn look, and saves SVG.

<p align="center"><img src="docs/chart-pie.jpg" width="420" alt="A pie chart of marketing spend drawn by Vaani in the Avenir Next font with the saffron-to-violet Vaani theme."></p>

#### Example: a flowchart

Say *"When an invoice comes in we check if it's approved. If yes we pay the vendor and record it in the ledger, otherwise we send it back."* Vaani types the Mermaid code (it works in GitHub, Notion, Obsidian and GitLab) and opens a preview you can save as SVG:

```mermaid
flowchart TD
  A["Invoice received"] --> B{"Approved?"}
  B -->|Yes| C["Pay vendor"]
  B -->|No| D["Send back to team"]
  C --> E["Record in ledger"]
```

### 🔤 Fonts and looks

Settings → **Look**:

- **Text Vaani types:** keep each app's own font (the default), or pick one: SF Pro Rounded, New York, Avenir Next, Futura, Charter, Iowan Old Style, Didot, American Typewriter or any font installed on your Mac, at any size. It's applied where the app accepts styled text (Notes, Mail, Pages, TextEdit, Google Docs and other web editors). Terminals and plain chat boxes keep their own font, since they can't show any other.
- **Notch island:** choose its font.
- **Diagrams:** font, theme (Vaani saffron-and-violet, Classic, Dark, Forest, Neutral) and a hand-drawn look.

### ✏️ Edit Mode

Select text in any app, hold the key and say what to do: *"make this shorter"*, *"turn this into bullets"*, *"make it sound more confident"*, *"translate to Hindi"*. The selection is replaced. If the AI call fails, Vaani never pastes your spoken instruction over your text.

### Set up

1. Get an API key from [console.x.ai](https://console.x.ai) (Grok is paid per use; there's no free tier). Or use any OpenAI-compatible provider: OpenAI, Groq (has a free tier) or a local Ollama / LM Studio server.
2. Vaani → **Settings → AI**: choose the provider, paste the key, click **Save**, then **Test connection**. The key is stored in the macOS Keychain, never in a file.
3. Pick a style from the menu bar icon.

| Setting | Default for Grok | Notes |
|---|---|---|
| Model | `grok-4.3` | Any model ID your account can use, e.g. `grok-4.7` |
| API base URL | `https://api.grok.com/v1` | Uses the Responses API (`/responses`) |
| Speech model | `grok-voice-transcribe-2.0` | Only used if you switch speech-to-text to the AI provider |

**Better Hindi and Hinglish:** set **Speech to text** to *AI provider*. Grok's speech model supports 38+ languages, which should do much better than Apple's on-device Hindi (see Accuracy below), but your audio is then sent to the provider. I haven't benchmarked it yet.

If the AI is unreachable, Vaani types your plain words instead and tells you why, so a dictation is never lost.

## Accuracy

Measured with [`bench/run.py`](bench/run.py): sentences spoken by the voices built into macOS, transcribed by Vaani's engine, scored by word error rate (lower is better). Run on an Apple M5 MacBook with macOS 26.6.

| Language | Sentences | Words | Word error rate |
|---|---:|---:|---:|
| English (US) | 8 | 91 | 2.2% |
| English (India) | 5 | 54 | 3.7% |
| Hindi | 4 | 32 | 40.6% |

Full output: [`bench/RESULTS.txt`](bench/RESULTS.txt). Please read these numbers carefully:

- Synthetic voices are cleaner than a real person in a real room, so expect more mistakes in daily use than the table shows.
- The sample is small, and results vary a little from run to run.
- **Hindi is experimental.** Apple's on-device Hindi model often drops or merges words. Mixed Hindi-English (Hinglish) in one sentence isn't supported; pick the language you speak most.

On the test Mac, text was ready about 0.15–0.3 seconds after the audio ended.

## Install

**Download:** get `Vaani.zip` from the [latest release](https://github.com/mnbresearch/vaani/releases/latest), unzip it and move Vaani to Applications. The build is for Apple silicon. Vaani isn't notarised by Apple yet, so macOS blocks the first launch: open System Settings → Privacy & Security, scroll down and click **Open Anyway**. A setup window then walks you through the permissions and gives you a box to practise in.

**Build from source:** you need macOS 14 or later and Apple's Command Line Tools or Xcode. For the newer, more accurate engine you need macOS 26 and its SDK.

```bash
git clone https://github.com/mnbresearch/vaani.git
cd vaani
./scripts/build-app.sh
cp -R dist/Vaani.app ~/Applications/
open ~/Applications/Vaani.app
```

On first launch, the setup window asks for two permissions. Vaani can't work without either:

- **Microphone**, to hear you. Vaani only records while the key is held.
- **Accessibility**, to notice the trigger key and paste the text. Turn Vaani on in System Settings → Privacy & Security → Accessibility.

The first time you use a language, macOS may download its speech model (a one-off download handled by macOS).

> The build is signed "ad hoc", for your own Mac. Each rebuild has a new signature, so macOS may ask for Accessibility access again after you rebuild. To share builds with others, sign with a Developer ID: `SIGN_ID="Developer ID Application: …" ./scripts/build-app.sh`, then notarize.

## Spoken commands

| Say | Get |
|---|---|
| "new line" | line break |
| "new paragraph" | blank line |
| "comma", "full stop", "colon", "semicolon" | `,` `.` `:` `;` |
| "question mark", "exclamation mark" | `?` `!` |
| "open bracket", "close bracket" | `(` `)` |
| "scratch that" | removes the sentence before it |
| "insert *name*" | types the snippet saved under *name* |

Apple's dictation model already adds most punctuation from how you speak, so you'll rarely need these.

## Privacy

What leaves your Mac depends only on what you turn on:

| Setup | Sent off your Mac |
|---|---|
| Exact style + on-device speech (the default) | **Nothing** |
| An AI style | The transcript text, to the AI provider you chose |
| Edit Mode | Also the text you selected |
| "Use the text around the cursor" (off by default) | Also up to 1,200 characters before the cursor |
| Speech to text → AI provider | Your audio, to that provider |

- Vaani has no analytics, no account and no server of its own. Requests go straight from your Mac to the provider you configured, and nowhere else.
- Audio is never saved to disk. Password fields are never read.
- macOS may download a language's speech model the first time you use it.
- On macOS 14–15 Vaani sets `requiresOnDeviceRecognition`, so the older engine can't send audio to Apple's servers either.
- Settings and history live in `~/Library/Application Support/Vaani/`. Delete that folder to remove everything.
- The text is passed through the clipboard to paste it. The clipboard entry is marked transient, so clipboard managers that respect the [nspasteboard.org](http://nspasteboard.org) convention skip it, and your previous clipboard is restored.

## How it works

```mermaid
flowchart TD
  K["Hold Right Option"] --> S{"Text selected?<br/>(Edit Mode)"}
  S -->|No| M["Microphone starts<br/>first buffers queued"]
  S -->|Yes| M
  M --> T{"Speech to text"}
  T -->|On this Mac| A["Apple SpeechAnalyzer<br/>(SFSpeechRecognizer on macOS 14–15)"]
  T -->|AI provider| C["Grok / Whisper speech-to-text"]
  A --> P["TextProcessor<br/>fillers, commands, scratch that,<br/>replacements, snippets"]
  C --> P
  P --> X{"Style"}
  X -->|Exact| I["Paste into the app<br/>clipboard restored"]
  X -->|AI style or Edit Mode| L["AI rewrite<br/>Gen Z, email, bullets, flowchart…"]
  L -->|ok| I
  L -->|fails| F["Plain text typed instead<br/>(edits are never pasted)"]
  I --> H["Recent history<br/>(this Mac only)"]
```

### One dictation, step by step

```mermaid
sequenceDiagram
  participant U as You
  participant V as Vaani
  participant E as Speech engine
  participant AI as AI provider (optional)
  participant App as Your app
  U->>V: hold key
  V->>E: stream microphone audio
  U->>V: release key
  E-->>V: transcript
  V->>V: local cleanup
  opt AI style or Edit Mode
    V->>AI: transcript (+ selection / context)
    AI-->>V: rewritten text
  end
  V->>App: paste, then restore clipboard
```

| File | Job |
|---|---|
| [`Sources/VaaniCore/TextProcessor.swift`](Sources/VaaniCore/TextProcessor.swift) | All text cleanup. Pure Swift with no system frameworks, fully unit-tested. |
| [`Sources/VaaniCore/Preferences.swift`](Sources/VaaniCore/Preferences.swift) | Settings and history. Older settings files still load. |
| [`Sources/VaaniCore/WritingStyle.swift`](Sources/VaaniCore/WritingStyle.swift) | The styles, their prompts and output cleanup. |
| [`Sources/VaaniCore/AIClient.swift`](Sources/VaaniCore/AIClient.swift) | xAI Responses API, OpenAI Chat Completions and speech-to-text. The only code that makes network requests. |
| [`Sources/Vaani/SpeechEngine.swift`](Sources/Vaani/SpeechEngine.swift) | On-device engines and cloud speech-to-text behind one `DictationSession` protocol, with pre-warming. |
| [`Sources/Vaani/FocusContext.swift`](Sources/Vaani/FocusContext.swift) | Reads the selection and nearby text through Accessibility, skipping password fields. |
| [`Sources/Vaani/FlowchartWindow.swift`](Sources/Vaani/FlowchartWindow.swift) | Flowchart preview with Mermaid pinned by version and integrity hash. |
| [`Sources/Vaani/HotkeyMonitor.swift`](Sources/Vaani/HotkeyMonitor.swift) | Listen-only event tap for the trigger key. It can't block or change keystrokes. |
| [`Sources/Vaani/TextInserter.swift`](Sources/Vaani/TextInserter.swift) | Paste and clipboard restore. |
| [`Sources/Vaani/AppController.swift`](Sources/Vaani/AppController.swift) | Menu bar, permissions and the dictation flow. |

## Develop

```bash
swift build
./scripts/test.sh                                      # unit tests (works with only the Command Line Tools)
swift run Vaani transcribe recording.wav en-IN         # run the engine on an audio file
VAANI_API_KEY=… swift run Vaani transcribe recording.wav en-US --style genZ   # plus an AI style
python3 bench/run.py                                   # accuracy benchmark
```

Ideas that would help: a benchmark for cloud speech-to-text on real Hindi and Hinglish recordings, streaming results while you speak, and a signed, notarized release.

## Known limitations

- **macOS 14–15:** the older engine path compiles and follows Apple's documented on-device API, but has only been run on macOS 26 so far. Reports from older macOS are welcome.
- **Fn / Globe key:** macOS may also use this key for the emoji picker or its own dictation. Change that in System Settings → Keyboard, or use Right Option.
- **Secure fields:** macOS blocks pasting into password fields. That's expected.

## License

MIT. See [LICENSE](LICENSE). Built by [MNB Research](https://mnbresearch.com).
