# Köprü — live English ⇄ Türkçe / Bahasa Indonesia call translator for Mac

Köprü (“bridge” in Turkish) is a small native macOS app that sits beside your phone during a call.
It continuously listens to the speaker audio, works out which language each utterance is in —
**English** plus **Türkçe** or **Bahasa Indonesia** — and translates every line in both directions in
real time, with no buttons to press mid-call, no accounts and no API keys. Everything runs on-device
with Apple’s Speech and Translation frameworks.

By default you pick the partner language manually (Türkçe is the default, Bahasa Indonesia is one
click away). If your callers mix Turkish and Indonesian, turn on the optional **Auto-detect
language** setting and Köprü detects both per utterance.

```
┌──────────────────────────────────────────────┐
│  köprü  ● LIVE                     📌  🗑  ⚙ │
│                                              │
│  ┌ EN → TR ─────────────────────── 00:09 ─┐  │
│  │ Hello, it is so nice to finally …      │  │
│  │ Merhaba, sonunda seninle tanışmak …    │  │
│  └────────────────────────────────────────┘  │
│  ┌ ID → EN  Live ─────────────────────────┐  │
│  │ Halo, senang sekali bertemu denganmu…  │  │
│  │ Hello, nice to meet you.               │  │
│  └────────────────────────────────────────┘  │
│  ▁▃▅▇▅▃▁  Hearing Bahasa Indonesia  00:15   │
│  [ MacBook Air Microphone ▾ ] [ TR ▾ ] [■]  │
└──────────────────────────────────────────────┘
```

## Highlights

- **Continuous, hands-free session.** Press *Start listening* once (⌘↩). Köprü keeps listening
  until you stop it, across as many turns and speaker changes as the call needs.
- **English ⇄ Türkçe or English ⇄ Bahasa Indonesia.** Pick your partner language with the language
  chip in the dock (or *Partner language* in Settings). The choice is saved across launches, and
  only the selected language pair is prepared and used.
- **Optional auto-detect for mixed calls.** *Auto-detect language* in Settings (or the language
  chip) is off by default. When on, on-device dictation recognizers for English, Turkish and
  Indonesian all listen to the same audio; the app arbitrates per utterance using transcription
  confidence and language evidence. Turkish and Indonesian lines translate to English, and English
  lines translate into the last non-English language heard (using your manual partner choice until
  one is heard).
- **Live previews + settled cards.** While someone is still talking, a live card shows the growing
  transcript and a streaming translation preview. When they pause, the line settles into a
  conversation card with the original and its translation.
- **Built for a call on speaker.** Voice-activity detection cuts at natural pauses (~380 ms) and
  forces a cut every ~10 s during long monologues so translation never stalls behind a monologue.
- **Hear the translation.** Every translated card has a play button that speaks just the
  translation aloud in its language (English, Turkish or Indonesian system voice) — never the
  original line. Click again to stop, or play a different card to switch.
- **Optional echo guard.** Turn on *Skip repeated lines* in Settings to ignore lines that repeat
  the last message or its translation — handy when you read or play the translation aloud and the
  microphone hears it again. Off by default.
- **Stays out of the way.** Compact fixed-size 480×780 window, always-on-top pin, copy buttons on
  every card, microphone picker, and a one-click *Clear conversation*.
- **Private by design.** No network code, no analytics, no accounts. Audio is processed in memory
  on this Mac and never stored.

## Requirements

- A Mac with Apple silicon running **macOS 26 or later** (developed and tested on macOS 27).
- On-device dictation assets for English (US) and your partner language — Turkish (Türkiye) or
  Indonesian (Indonesia), and both when auto-detect is on. Köprü checks for them at launch and
  downloads only what the current mode needs through the system if they are missing.
- Apple’s on-device translation models for English ⇄ Turkish and/or English ⇄ Indonesian. If a
  language pair isn’t installed yet, macOS downloads it automatically (a system prompt may appear
  on first run).
- A microphone the Mac can hear the phone through (built-in mic, Continuity microphone, or a USB /
  interface input).

## Install

### Homebrew (recommended)

```sh
brew install --cask irfanwani/kopru/kopru
```

This installs **Köprü.app** into `/Applications`. Köprü requires macOS 26 or later on Apple
silicon.

### Manual download

1. Download the latest `Kopru-<version>.dmg` from
   [Releases](https://github.com/Irfanwani/kopru/releases/latest).
2. Open the DMG and drag **Köprü.app** into *Applications*.
3. Launch Köprü. The build is ad-hoc signed and not notarized, so if macOS warns about an app
   from the internet, right-click the app → *Open* the first time (or allow it under
   *System Settings › Privacy & Security*).
4. When you start your first session, allow **Microphone** access. If you previously denied it,
   the app shows an *Open Settings* button that jumps straight to the right pane.

## Using Köprü

1. Put your phone on **speaker** close to the Mac.
2. Pick your microphone in the bottom-left chip (the system default is used unless you choose one).
   Pick **Türkçe** or **Bahasa Indonesia** in the language chip next to it — or leave it on **Auto**
   if *Auto-detect language* is enabled. Language controls are locked while a session is running.
3. Press **Start listening** (or ⌘↩).
4. Talk normally. Each finished utterance appears as a card:
   - **EN → TR** or **EN → ID** (teal) for English speech, with the Turkish or Indonesian
     translation underneath.
   - **TR → EN** (coral) for Turkish speech, with the English translation underneath.
   - **ID → EN** (purple) for Indonesian speech, with the English translation underneath.
   - In auto-detect mode, English lines go to the last non-English language heard (or your manual
     partner choice before one is heard).
   - The dot next to *Listening* / *Hearing English* / *Hearing Türkçe* / *Hearing Bahasa
     Indonesia* shows what is being heard right now, and the equalizer responds to the microphone
     level.
5. Press **Stop** (⌘↩) when the call is over. Whatever was being said is flushed and translated
   before the session ends; the conversation stays on screen for reference.

Other controls:

| Control | What it does |
| --- | --- |
| 🌐 language chip (`TR`, `ID` or `Auto`) | Pick the call language: Türkçe, Bahasa Indonesia or Auto-detect (auto-detect turns on when chosen) |
| 📌 pin (or ⌘⇧T) | Keep the Köprü window floating above other windows |
| 🗑 trash (or ⌘⇧⌫) | Clear the conversation feed |
| ⚙ gear | Settings: always-on-top, microphone access shortcut, skip repeated lines, partner language, auto-detect, translation engine status & retry |
| Settings → Partner language | Manual partner language (Türkçe by default, or Bahasa Indonesia). Saved across launches; disabled while auto-detect is on or a session is running |
| Settings → Auto-detect language | Off by default. When on, detect Turkish vs. Indonesian per utterance and translate English into the last non-English language heard; shows all four translation lanes |
| Settings → Skip repeated lines | Off by default. When on, ignore a line that repeats the last message or its translation (including fragments) instead of translating it back |
| Play button on a card | Speak the translation aloud (not the original line) in the system voice for the translation’s language; click again to stop |
| Copy button on a card | Copy the translation (right-click for *Copy Translation* / *Copy Original* / *Play Translation*) |
| Retry on a failed card | Re-run translation for that one line |

## How it works

```
Microphone ─► AVAudioEngine tap ─► AVAudioConverter ─► 16 kHz mono Int16
                                                          │
                          ┌───────────────────────────────┤
                          ▼                               ▼
                 VoiceActivityTracker            SpeechAnalyzer
          (10 ms frames, noise floor,       ┌───────────┴────────────┐
           pause cuts, 10 s forced cuts)    │ DictationTranscriber   │ DictationTranscriber …
                                            │ en_US                  │ tr_TR, id_ID
                                            └───────────┬────────────┘
                                                        ▼
                                       Language arbitration (per utterance)
                                  confidence + stop-word / suffix evidence + hysteresis
                                                        │
                         ┌──────────────────────────────┼──────────────────────────────┐
                         ▼                                                             ▼
         Final translation (EN ⇄ TR, EN ⇄ ID)                     Live preview translations
         Apple Translation framework                              (separate sessions, lagging prefix)
```

**Speech recognition.** `SpeechAnalyzer` runs one `DictationTranscriber` module per language:
`en_US` plus `tr_TR` in Turkish mode, `en_US` plus `id_ID` in Indonesian mode, or all three when
auto-detect is on. Each is configured for punctuation, volatile results, transcription confidence
and audio time ranges. Turkish dictation casing quirks (e.g. `tANIştIğıMıZa`) are repaired, stray
spaces before punctuation removed, and the first letter capitalized.

**Finding utterance boundaries.** A small energy-based VAD learns the room’s noise floor during the
first 250 ms, ignores blips shorter than 280 ms, ends an utterance after ~380 ms of quiet (cutting
at the end of the last speech frame so trailing silence is skipped), and forces a cut every 10 s of
continuous speech. Each cut calls `analyzer.finalize(through:)`. A guard drops hallucinated finals
produced by sub-0.55 s slivers left over when a forced cut lands mid-word.

**Deciding who was speaking.** Each active recognizer finalizes every segment, so a segment
produces one hypothesis per language. Finals that end within 0.45 s of each other are batched and
scored: the higher mean transcription confidence wins, nudged by language evidence — English
function words, Turkish stop-words (suffix-aware, so `İstanbul'u` counts via its stem `istanbul`)
and Turkish-specific letters (`ğ ı ş ö ç ü`), and Indonesian function/content words with common
affixes (`-nya`, `-kan`, `-mu`, …). A solo final needs stronger confidence, and if a final arrives
without confidence attributes at all, text evidence stands in for the score. Stale and duplicate
finals (e.g. “And.” → “Ve.” fragments) are filtered.

**Live partials.** Volatile results from all active recognizers compete with hysteresis: the
language already on screen and the last finalized speaker get a bonus, so a noisy volatile from the
wrong recognizer cannot flip the card. Two-word blips with zero recognizable words (the wrong
recognizer warming up, like “Hari Ka” for “harika”) are held back until there is real evidence.

**Translation.** Direct `TranslationSession(installedSource:target:)` lanes are created for the
active mode: four lanes (EN→TR/TR→EN finals and previews) in manual mode, eight lanes (adding
EN⇄ID finals and previews) with auto-detect. Final utterances never wait behind a live preview, and
each direction translates in parallel. A hidden `.translationTask` fallback host per lane is armed
automatically if a language pair isn’t installed yet or a session drops, so `prepareTranslation()`
can trigger the system download. Live previews are throttled to one request per 0.55 s and the
newest result is shown even if the transcript has grown a few words past the translated prefix
(dimmed until a fresher preview arrives). In auto-detect mode an English line is translated into
the last non-English language heard (falling back to the manual partner language until one is).

## Building from source

Requirements: Xcode 26+ (27 tested), [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

```bash
cd kopru
xcodegen generate                     # regenerate Kopru.xcodeproj from project.yml
open Kopru.xcodeproj                  # or build from the command line:

xcodebuild -project Kopru.xcodeproj -scheme Kopru -configuration Debug \
  -derivedDataPath build/DerivedData build

# Run the unit tests (language arbitration, live-choice rules, VAD):
xcodebuild test -project Kopru.xcodeproj -scheme Kopru -derivedDataPath build/DerivedData \
  -destination 'platform=macOS'

# Release build -> build/Kopru.app (signed and verified):
./scripts/build.sh

# Release build + dist/Kopru-<version>.dmg and Kopru-<version>.dmg.sha256:
./scripts/package.sh
```

The app has no third-party dependencies, no sandbox, and is signed ad-hoc (`CODE_SIGN_IDENTITY=-`).
For distribution to other Macs, set a Developer ID team in `project.yml` and enable hardened
runtime + notarization.

Releases are automated: pushing a version bump to `main` runs **Test**, then **Auto release**
tags the matching version, and **Release** publishes `Kopru-<version>.dmg` plus its `.sha256`
on GitHub. The [Homebrew tap](https://github.com/Irfanwani/homebrew-kopru) mirrors each release
automatically. See [RELEASING.md](RELEASING.md) for the release checklist and optional
`TAP_TOKEN` setup for immediate tap updates.

### Developer / test flags

Köprü accepts a few launch arguments used by the smoke tests. Pass them to the executable, for
example `open -n build/Kopru.app --args --debug-log /tmp/kopru.log --test-audio /tmp/convo.wav --test-exit-after 4`:

| Flag | Purpose |
| --- | --- |
| `--debug-log <path>` | Write timestamped diagnostics to a file |
| `--debug-verbose` | Also log every raw live/final recognizer result with its audio range |
| `--test-audio <wav>` | Feed a WAV file in real time instead of the microphone, auto-starting once ready |
| `--test-mic <seconds>` | Use the real microphone, auto-starting and stopping after `<seconds>` |
| `--test-language <tr\|id>` | Use the given partner language for this run without changing the saved choice |
| `--test-auto-detect` | Turn on auto-detect mode for this run without changing the saved choice |
| `--test-play` | With `--test-audio`, play each final translation aloud as soon as it arrives |
| `--test-skip-repeats` | Force the opt-in *Skip repeated lines* filter on for this run only |
| `--test-exit-after <seconds>` | With a test flag, quit that long after the session stops |

## Project layout

```
kopru/
├─ project.yml                     XcodeGen project spec (app + unit tests)
├─ Kopru/
│  ├─ App/
│  │  ├─ KopruApp.swift            Window scene, menu commands, app delegate
│  │  └─ AppModel.swift            State, permissions, session lifecycle, translation glue
│  ├─ Models/
│  │  ├─ CallLanguage.swift        English / Türkçe / Bahasa Indonesia metadata and locales
│  │  ├─ TranslationDirection.swift  EN⇄TR / EN⇄ID direction pairs and labels
│  │  ├─ ConversationEntry.swift   Feed cards and the live partial model
│  │  └─ AudioInputDevice.swift    Microphone descriptor
│  ├─ Services/
│  │  ├─ AudioCapture.swift        AVAudioEngine tap + conversion to 16 kHz mono
│  │  ├─ AudioDevices.swift        CoreAudio input device enumeration
│  │  ├─ VoiceActivityTracker.swift  VAD, cut rules, level helpers
│  │  ├─ SpeechRecognizer.swift    SpeechAnalyzer + multi-language DictationTranscriber pipeline
│  │  ├─ LanguageHeuristics.swift  Stop-word evidence, confidence arbitration, cleanup
│  │  ├─ TranslationCoordinator.swift  Direct + hosted translation sessions and queues
│  │  ├─ SpeechPlayer.swift         Speaks translated lines aloud with system voices
│  │  ├─ RepeatFilter.swift         Echo/repeat matching for the optional skip-repeats setting
│  │  └─ DebugLog.swift            Optional file logging for tests
│  ├─ Views/                       SwiftUI interface (dark, fixed 480×780 window)
│  └─ Resources/                   Info.plist, asset catalog, app icon
├─ KopruTests/                     XCTest unit tests
├─ scripts/
│  ├─ build.sh                     Release build -> build/Kopru.app
│  ├─ package.sh                   Release build + dist/Kopru-<version>.dmg & .sha256
│  └─ make_icon.swift              Generates the app icon PNGs
├─ .github/workflows/              Test, Auto release and Release workflows
├─ RELEASING.md                    Release checklist and tap setup
├─ CHANGELOG.md
├─ LICENSE                         MIT
├─ dist/                           Packaged dmg and checksum (not committed)
└─ build/                          DerivedData and build logs (not committed)
```

## License

MIT — see [LICENSE](LICENSE).

## Privacy

- Microphone audio is converted in memory, fed to Apple’s on-device speech models and discarded.
- Recognized text is translated with Apple’s Translation framework on the Mac.
- Köprü itself makes no network requests and stores no conversation history; only your
  microphone choice and the always-on-top preference are saved in `UserDefaults`.
- First-run model downloads, if macOS needs them, are handled by the system frameworks.

## Troubleshooting

- **“Köprü needs microphone access…”** — allow microphone access in *System Settings › Privacy &
  Security › Microphone*, then press *Start listening* again.
- **Stuck on “Preparing models” or “Warming up translation”** — check the internet connection for
  the one-time on-device model download; open Settings (⚙) to see translation engine status and
  retry a direction.
- **Nothing appears while on a call** — make sure the phone is on speaker near the selected
  microphone; pick a different input in the microphone chip if needed. The equalizer next to the
  status label moves when Köprü hears sound.
- **Phone call audio is quiet** — raise the call volume a little; classic phone-call routing on
  speaker is usually loud enough for the built-in mic at arm’s length.
