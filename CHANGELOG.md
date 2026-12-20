# Changelog

All notable changes to Köprü are documented in this file. Releases use
[Semantic Versioning](https://semver.org/).

## [1.2.0] — 2026-12-20

### Added

- Optional **Skip repeated lines** setting in Settings (off by default). When enabled, a
  recognized line that repeats the last message or its translation is skipped instead of being
  added and translated back — useful when you read or play the translation aloud for the other
  person and the microphone hears it again.
  - Repeats tolerate punctuation, casing, Turkish characters/apostrophes and small recognition
    differences; substantial fragments and cut-off tails of a played translation are ignored too.
  - A repeated line followed by new content is still translated, and short common phrases are not
    treated as echoes on their own.
  - While an echo is being spoken, the live card and preview translation are suppressed.
- Developer flag `--test-skip-repeats`: force the repeat filter on for one run without changing
  the saved setting.

## [1.1.0] — 2026-12-20

### Added

- Play button on every translated card: speaks only the translation aloud (never the original
  line) with the system voice for the translation's language. While a line is playing the button
  turns into a tinted *Playing* stop control; playing another line or clearing the feed stops
  the current playback. Also available from the card's context menu (*Play Translation* /
  *Stop Playing*).
- Developer flag `--test-play`: with `--test-audio`, automatically plays each final translation as
  soon as it arrives (used to smoke-test playback in both directions).

### Changed

- The settings popover now shows the running app version from the bundle instead of a hardcoded
  label.

## [1.0.0] — 2026-12-20

First public release.

### Added

- Continuous, hands-free English ⇄ Türkçe call translation with automatic per-utterance
  language detection — no language switcher or API keys.
- On-device speech recognition via `SpeechAnalyzer` with English (US) and Turkish (Türkiye)
  dictation models, including confidence-scored arbitration between the two languages and
  cleanup of Turkish dictation casing quirks.
- Energy-based voice activity detection: ~380 ms pause cuts, 280 ms minimum speech, and 10 s
  forced cuts for long monologues, with a tail guard against rolled-over hallucinations.
- Live cards with a growing transcript and dimmed streaming translation previews, which settle
  into conversation cards with final translations.
- Dark 480×780 interface: always-on-top pin, copy buttons, microphone picker, clear feed,
  settings popover with translation engine status, and a denied-permission banner.
- Homebrew distribution: ad-hoc signed DMG releases and a Homebrew tap
  (`brew install --cask irfanwani/kopru/kopru`).
- Developer test harness flags (`--test-audio`, `--test-mic`, `--test-exit-after`,
  `--debug-log`, `--debug-verbose`) and unit tests for language arbitration and the VAD.
