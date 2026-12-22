<div align="center">

<img src="docs/icon.png" width="112" alt="Vaani icon">

# Vaani

**Private voice typing for macOS. Hold a key, speak, and the text appears wherever you're typing.**

Speech is turned into text on your Mac by Apple's on-device speech model. No account, no subscription, no audio sent anywhere.

[![CI](https://github.com/mnbresearch/vaani/actions/workflows/ci.yml/badge.svg)](https://github.com/mnbresearch/vaani/actions/workflows/ci.yml)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)

</div>

---

*Vaani* (वाणी) is Hindi and Sanskrit for "speech" or "voice".

## What it does

1. Hold **Right Option** (you can change the key).
2. Talk. A small pill at the bottom of the screen shows it's listening.
3. Let go. Vaani cleans up what you said and pastes it into the app you're in: Mail, Slack, Notes, a browser, a code editor or a terminal.

## Features

| | |
|---|---|
| **On-device** | Uses Apple's `SpeechAnalyzer` on macOS 26 and on-device `SFSpeechRecognizer` on macOS 14–15. Recognition runs locally; Vaani makes no network calls of its own. |
| **Works in any app** | Pastes into whatever has the keyboard focus, then puts your clipboard back the way it was. |
| **Cleans up filler** | Drops "um", "uh", "hmm" and similar, without touching words like "umbrella". |
| **Spoken commands** | "new line", "new paragraph", "comma", "full stop", "question mark", "open bracket"… |
| **"Scratch that"** | Deletes the sentence you just said. |
| **Your words** | Replacements ("nyaya ai" → "NyayaAI") and a vocabulary list of names and terms to listen for. |
| **Snippets** | Say "insert signature" to type a saved block of text. |
| **Hold or toggle** | Hold the key while you talk, or tap once to start and again to stop. |
| **Safe with shortcuts** | If you press another key while holding the trigger (say Option+E to type é), the dictation is thrown away and your shortcut works as normal. |
| **Recent history** | Your last 50 dictations, kept only on this Mac, one click to copy. Can be turned off. |
| **Starts fast** | The speech session is prepared before you press the key, and audio from the first moment is buffered, so the first word isn't cut off. |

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

Vaani is built from source for now. You need macOS 14 or later and Apple's Command Line Tools or Xcode. For the newer, more accurate engine you need macOS 26 and its SDK.

```bash
git clone https://github.com/mnbresearch/vaani.git
cd vaani
./scripts/build-app.sh
cp -R dist/Vaani.app ~/Applications/
open ~/Applications/Vaani.app
```

On first launch, macOS asks for two permissions. Vaani can't work without either:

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

- Audio goes from the microphone to Apple's speech framework on your Mac and is never saved to disk.
- Vaani has no analytics, no account and no server. Its own code makes no network requests. macOS may download a language's speech model the first time you use it.
- On macOS 14–15 Vaani sets `requiresOnDeviceRecognition`, so the older engine can't send audio to Apple's servers either.
- Settings and history live in `~/Library/Application Support/Vaani/`. Delete that folder to remove everything.
- The text is passed through the clipboard to paste it. The clipboard entry is marked transient, so clipboard managers that respect the [nspasteboard.org](http://nspasteboard.org) convention skip it, and your previous clipboard is restored.

## How it works

```
Right Option held ─► AudioRecorder (AVAudioEngine tap)
                         │  buffers, from the very first one
                         ▼
                     BufferRouter ──► DictationSession
                                        ├─ macOS 26:   SpeechAnalyzer + DictationTranscriber
                                        └─ macOS 14/15: SFSpeechRecognizer (on-device only)
Right Option released ─► finish() ─► TextProcessor (fillers, commands, replacements, snippets)
                                        ▼
                                   TextInserter (clipboard + ⌘V, then restore)
```

| File | Job |
|---|---|
| [`Sources/VaaniCore/TextProcessor.swift`](Sources/VaaniCore/TextProcessor.swift) | All text cleanup. Pure Swift with no system frameworks, fully unit-tested. |
| [`Sources/VaaniCore/Preferences.swift`](Sources/VaaniCore/Preferences.swift) | Settings and history. Older settings files still load. |
| [`Sources/Vaani/SpeechEngine.swift`](Sources/Vaani/SpeechEngine.swift) | Both speech engines behind one `DictationSession` protocol, with pre-warming and model download. |
| [`Sources/Vaani/HotkeyMonitor.swift`](Sources/Vaani/HotkeyMonitor.swift) | Listen-only event tap for the trigger key. It can't block or change keystrokes. |
| [`Sources/Vaani/TextInserter.swift`](Sources/Vaani/TextInserter.swift) | Paste and clipboard restore. |
| [`Sources/Vaani/AppController.swift`](Sources/Vaani/AppController.swift) | Menu bar, permissions and the dictation flow. |

## Develop

```bash
swift build
./scripts/test.sh                                      # unit tests (works with only the Command Line Tools)
swift run Vaani transcribe recording.wav en-IN         # run the engine on an audio file
python3 bench/run.py                                   # accuracy benchmark
```

Ideas that would help: a choice of Whisper-family models for better Hindi and Hinglish, per-app tone ("formal in Mail, casual in Slack"), and a signed, notarized release.

## Known limitations

- **macOS 14–15:** the older engine path compiles and follows Apple's documented on-device API, but has only been run on macOS 26 so far. Reports from older macOS are welcome.
- **Fn / Globe key:** macOS may also use this key for the emoji picker or its own dictation. Change that in System Settings → Keyboard, or use Right Option.
- **Secure fields:** macOS blocks pasting into password fields. That's expected.

## License

MIT. See [LICENSE](LICENSE). Built by [MNB Research](https://mnbresearch.com).
