# Changelog

All notable changes to Köprü are documented in this file. Releases use
[Semantic Versioning](https://semver.org/).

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
