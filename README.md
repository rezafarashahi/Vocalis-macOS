# Vocalis

A polished, native macOS **menu-bar dictation app** built with **Swift + SwiftUI**.
Press a global shortcut (or hold the Right Option key), speak, and Vocalis records your voice, sends it to the
**Google Gemini** API for transcription + cleanup, and pastes the result straight into
whatever app you're using.

It uses **your own Gemini API key**, stored securely in the macOS Keychain.

---

## Features

- **Menu-bar-only app** (no Dock icon) built with `MenuBarExtra`.
- **Floating Equalizer HUD**: A beautiful, bottom-center non-activating overlay is shown while recording/transcribing. Features a live wave visualizer driven by your voice level—so you can see something is happening.
- **Push-To-Talk**: Hold the **Right Option (⌥) key** as long as you're speaking to record, and release it to transcribe. Built with safety locks to prevent accidental triggers while typing.
- **Global Hotkey Toggle**: Alternatively, press the global shortcut (default **⌃⌥D**) to start and stop recording. Fully customizable in Settings.
- **Transcription + correction** via Gemini (`gemini-2.5-flash` by default, configurable).
- **Auto-paste** into the active text field with manual ⌘V fallback. Restores your old clipboard context shortly after pasting if desired.
- **Six prompt modes**: Clean Dictation, Raw Transcript, Professional Email, Bullet Notes, Chat Prompt, Rewrite Clearly.
- **API key stored in Keychain** — never written to plain files or logs.
- **Optional local history** of past transcriptions.
- **Language preference** (Auto-detect option + presets).
- **Polished, non-crashing error handling** for every failure mode.

---

## Requirements

- macOS 14 (Sonoma) or newer
- Swift toolchain (Xcode **or** Command Line Tools — `xcode-select --install`)
- A Google Gemini API key — get one at <https://aistudio.google.com/apikey>

---

## Build & Run

This project builds with **Swift Package Manager** (no Xcode project required) and is
packaged into a proper `.app` bundle by a build script.

```bash
# From the project root, make the script executable and run it:
chmod +x Scripts/build_app.sh
./Scripts/build_app.sh release

# Launch it:
open dist/Vocalis.app
```

The script:
1. Runs `swift build -c release`
2. Assembles `dist/Vocalis.app` with `Info.plist` + entitlements
3. Ad-hoc code-signs the bundle so macOS permissions (microphone / accessibility / input monitoring) work.

For day-to-day development you can also just compile:

```bash
swift build          # debug build
swift run            # run the raw binary
```

---

## First-launch setup

On first launch, an onboarding window guides you through:

1. **Add your Gemini API key** (saved to the Keychain).
2. **Allow microphone access** (required to record).
3. **Allow accessibility access** (optional — only needed for auto-paste and global key holds).
4. Confirm your recording shortcut.

You can revisit all of this any time from **Settings** in the menu-bar dropdown.

If Accessibility is **not** granted, transcripts are still copied to the clipboard —
just press **⌘V** to paste. The HUD will display "Copied — press ⌘V" to let you know.

---

## Usage

### Option A: Push-to-Talk (Hold to Speak)
1. Select a text field in any app (Notes, Safari, Slack, etc.).
2. **Hold the Right Option (⌥) key**.
3. Speak.
4. **Release** the key. The HUD shows "Transcribing…" and immediately pastes the cleaned result.

### Option B: Toggle Shortcut
1. Select a text field.
2. Press **⌃⌥D** (Control-Option-D) to start.
3. Speak.
4. **Release** the shortcut to stop and paste.

Change the **mode** from the menu's *Mode* submenu at any time.

---

## Settings

| Setting | Description |
|---|---|
| **API key** | Your Gemini key (stored in Keychain). Includes a **Test Key** button. |
| **Model** | Gemini model id. Presets + custom field. Default `gemini-2.5-flash`. |
| **Default mode** | The prompt mode used for new transcriptions. |
| **Language** | `Auto` or a specific output language. |
| **Global shortcut** | Click the recorder and press a key combo (needs a modifier). |
| **Push-to-talk** | Toggle the hold-Right-Option recording style. |
| **Auto-paste** | Paste into the active app automatically. |
| **Restore clipboard** | Put your previous clipboard back after pasting. |
| **Play sounds** | Audio cues for start / stop / success / error. |
| **Save history** | Keep a local list of recent transcripts. |
| **Keep audio (debug)** | Don't delete temporary recordings after transcription. |

---

## Architecture

```
VocalisApp             App entry, scenes, AppDelegate (accessory activation)
AppState               Central coordinator: record → transcribe → paste flow + state machine
AudioRecorder          AVFoundation mic recording → temporary 16 kHz mono WAV; publishes live level
GeminiClient           URLSession request/response to Gemini generateContent + error / test mapping
PromptMode             The six transcription/cleanup modes and their instructions
ClipboardInserter      NSPasteboard copy + synthetic ⌘V paste (CGEvent)
HotkeyManager          Global toggle hotkey via Carbon RegisterEventHotKey
GlobalShortcut         Codable shortcut model + key/modifier helpers with a keyboard recorder view
PushToTalkMonitor      Global + local modifier flag listeners (nsevent) capturing hold-Right-Option
RecordingIndicatorView Non-activating floating panel HUD presenting a live timeline-based equalizer
SettingsStore          UserDefaults-backed preferences
KeychainService        Secure API-key storage (Security framework)
HistoryStore           Local JSON transcript history
PermissionsManager     Microphone + Accessibility + Input Monitoring status / requests
Views                  MenuBarView, SettingsView, HistoryView, OnboardingView, ShortcutRecorder
AppError               Typed, user-facing mapped errors
```

### Audio format

Recordings are captured as **16 kHz, mono, 16-bit WAV** (`audio/wav`) — one of Gemini's
directly supported audio formats — which keeps files small while guaranteeing
compatibility. Inline audio must stay under Gemini's 20 MB request limit.

### Gemini request

`POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent`
with the API key sent in the `x-goog-api-key` header (kept out of the URL/logs). The body
contains a text instruction part plus an inline base64 audio part.

---

## Privacy & Security

- Your **audio is sent to Google's Gemini API** for transcription, using your own key.
- The API key lives only in the **macOS Keychain**.
- Temporary recordings are deleted right after transcription (unless *Keep audio* is on).
- Transcript history is **opt-in** and stored locally; **Delete History** clears it.
- API keys, audio, and full transcripts are **never** written to production logs.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| "No API key" | Add your key in Settings (or onboarding). |
| "Bad API key" | Re-check the key; use **Test Key** in Settings. |
| Recording doesn't start | Grant Microphone access in System Settings → Privacy & Security → Microphone. |
| Text copies but doesn't paste | Grant Accessibility access, or press ⌘V manually. |
| "No internet" | Check your connection. |
| "Rate limited" / "Quota exceeded" | Wait, or check your Gemini quota. |
| Empty result | Speak longer/clearer; try a different mode. |

---

## App Sandbox note

This build is **not** sandboxed so that auto-paste (posting a synthetic ⌘V to other apps
via the Accessibility API) works reliably. The microphone entitlement is declared in
`Resources/Vocalis.entitlements`.
