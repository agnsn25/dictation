<p align="center">
  <img src="Dictation/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" alt="Dictation app icon">
</p>

<h1 align="center">Dictation</h1>

<p align="center">
  System-wide push-to-talk dictation for macOS.<br>
  Hold <b>Fn</b> in any app, speak, release. The transcript is cleaned up by Claude Haiku and pasted at your cursor.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black.svg" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5.10-orange.svg" alt="Swift 5.10">
</p>

---

## Pipeline

```
Hold Fn / Right-Option
    → AVAudioEngine captures 16 kHz mono PCM
    → Groq Whisper (whisper-large-v3-turbo) transcribes
    → Claude Haiku (claude-haiku-4-5) cleans punctuation, capitalization, fillers
    → Cmd+V into the frontmost app
```

A floating HUD pill shows what's happening at each step, with a live waveform during recording. Esc cancels at any point. The original clipboard is restored after the paste.

## Setup

### 1. Build

```sh
xcodegen generate
xcodebuild -project Dictation.xcodeproj -scheme Dictation -configuration Debug build CODE_SIGNING_ALLOWED=NO
```

Or open `Dictation.xcodeproj` in Xcode and ⌘R.

The compiled app lands in `~/Library/Developer/Xcode/DerivedData/Dictation-*/Build/Products/Debug/Dictation.app`. Double-click it to launch.

### 2. First-run setup wizard

On first launch, Dictation opens a setup window walking you through three permissions:

- **Microphone** — so it can hear you.
- **Accessibility** — so it can paste into other apps via ⌘V.
- **Input Monitoring** — so it can detect Fn / Right-Option globally.

After toggling Accessibility or Input Monitoring in System Settings, **quit and relaunch** Dictation so the event tap re-installs.

### 3. API keys

Open the menu bar mic icon → **Settings… → API Keys** and paste both keys. They're stored in the macOS Keychain under service `com.adharsh.Dictation`.

- **Groq** (required) — [console.groq.com/keys](https://console.groq.com/keys). Free tier is plenty; whisper-large-v3-turbo is currently $0.04/hour of audio.
- **Anthropic** (optional) — [console.anthropic.com](https://console.anthropic.com). If unset, cleanup is skipped silently and raw transcripts are pasted.

You can also set them from a terminal:

```sh
security add-generic-password -U -s com.adharsh.Dictation -a groq.apiKey -w 'gsk_…'
security add-generic-password -U -s com.adharsh.Dictation -a anthropic.apiKey -w 'sk-ant-…'
```

## Usage

1. Click into any text field.
2. Hold **Fn** (or **Right-Option**), speak, release.
3. Watch the HUD: *Listening* → *Transcribing* → *Cleaning up* → text appears at your cursor.
4. Press **Esc** at any time to abort. Pressing the hotkey during transcription cancels the in-flight pipeline and starts a new recording.

## Settings

Menu bar → **Settings…** has three tabs:

- **General** — toggle Claude cleanup, set a language hint (BCP-47), tune the global paste-restore delay (default 150 ms; raise it to ~250 ms if Slack/Notion/VS Code clobber your clipboard), turn off clipboard restoration if you'd rather keep the dictation in your clipboard.
- **API Keys** — Groq and Anthropic keys, stored in Keychain.
- **Permissions** — live status of mic / accessibility / input monitoring with deeplinks to System Settings.

## Architecture

```
Dictation/
├── DictationApp.swift              @main entry, hands off to AppDelegate
├── AppDelegate.swift               menu bar, pipeline wiring, window controllers
├── Logging.swift
├── Hotkey/
│   ├── HotkeyMonitor.swift         single CGEventTap, dispatches to strategies
│   ├── FnKeyStrategy.swift         primary: Fn modifier flag
│   └── FallbackHotkeyStrategy.swift fallback: Right-Option (keycode 61)
├── State/
│   ├── DictationStateMachine.swift actor — idle/recording/transcribing/cleaning/injecting/error
│   └── AppStateModel.swift         ObservableObject for HUD + audio level
├── Audio/
│   └── AudioRecorder.swift         AVAudioEngine → 16 kHz mono PCM → WAV; emits RMS levels
├── Transcription/
│   ├── GroqClient.swift            multipart POST + retry-once on transient failures
│   └── ClaudeCleanupClient.swift   cached system prompt, graceful degradation
├── Injection/
│   ├── TextInjector.swift          Cmd+V synthesis, per-app restore delays
│   └── PasteboardManager.swift     full-fidelity snapshot/restore (every type, every item)
├── Permissions/
│   └── PermissionsManager.swift    mic, accessibility, input monitoring; live polling
├── Storage/
│   ├── KeychainStore.swift         API key storage
│   └── SettingsStore.swift         UserDefaults wrapper for prefs
└── UI/
    ├── HUDWindow.swift             floating NSPanel, bottom-center, all spaces
    ├── HUDView.swift               SwiftUI pill: listening waveform, spinners, errors
    ├── OnboardingView.swift        first-run permissions walkthrough
    ├── OnboardingWindow.swift
    ├── SettingsView.swift          General / Keys / Permissions tabs
    └── SettingsWindow.swift
```

## Testing checklist

- [ ] Held Fn dictates correctly in Notes
- [ ] Held Right-Option dictates correctly in Notes
- [ ] Works in Slack / Mail / browser / Xcode / Terminal
- [ ] HUD pill shows Listening → Transcribing → Cleaning → Done
- [ ] Cleanup removes "um", "uh", "like" and adds punctuation/capitalization
- [ ] Cleanup is silently skipped when Anthropic key is missing
- [ ] Tap shorter than 250 ms is silently ignored
- [ ] Pressing the hotkey *during* transcription cancels and restarts
- [ ] Esc during any state aborts cleanly
- [ ] Original clipboard contents are preserved after dictation pastes
- [ ] Network drop mid-recording surfaces an error in the HUD without crashing

## What's deferred (see plan file for full list)

- Local STT fallback (parakeet-mlx, whisper.cpp)
- Streaming transcription with live display
- Voice commands ("new line", "delete that")
- Multi-language autodetect / per-app language overrides
- Custom vocabularies / personal dictionary
- App-aware formatting (Slack vs email vs code)
- Code signing + notarization for distribution
