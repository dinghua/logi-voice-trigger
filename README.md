English | [简体中文](README.zh-CN.md)

# logi-voice-trigger

Trigger **Right Option** (or any modifier key) single/double-tap voice shortcuts from a Logitech mouse button in **Logi Options+** on macOS — **without disabling Logi Options+**, **without breaking Logi Flow or Actions Ring**, and **with zero background daemons**.

Built primarily for **Gemini Mac App (Talk to Window)**, and works out of the box with **Superwhisper**, **Wispr Flow**, or any app triggered by a standalone modifier tap/double-tap.

---

## Why this exists

On macOS with an MX Master (or any Logi Options+ mouse):

1. **Logi Options+ cannot bind standalone modifier keys properly**: Its *Keyboard shortcut* recorder rejects standalone modifiers, *Modifier keys* does not distinguish Left vs. Right `Option`, and it cannot emit a true macOS `Globe / Fn` key or a clean double-tap of `Right Option`.
2. **Replacing Logi Options+ breaks Logi Flow & Actions Ring**: Open-source HID++ drivers, BetterTouchTool, and SteerMouse require quitting or uninstalling Logi Options+, which kills Logi Flow cross-computer switching, Actions Ring, and custom wheel gestures.
3. **Background remappers are extra moving parts**: Running Karabiner-Elements or Hammerspoon permanently in the background adds launch/crash maintenance — and Karabiner cannot cleanly intercept synthetic software events emitted by Logi Options+.

### How `logi-voice-trigger` solves it

Instead of running a daemon, you compile a tiny native `.app` once (`LSBackgroundOnly = true`) and bind your mouse thumb button in Logi Options+ to **Open application**:

```text
Thumb Button
   │
   ▼
Logi Options+ ("Open application")
   │  (keeps Flow, Actions Ring & all other buttons intact)
   ▼
LogiVoiceTrigger.app
   ├─ LSBackgroundOnly = true (no Dock bounce, never steals window focus)
   ├─ Detects frontmost app & Gemini Talk to Window overlay (no Screen Recording needed)
   └─ Posts pure CGEvent via CGEventSource(.privateState)
      ├─ Gemini Mac App is frontmost         ──▶ Sends Cmd + D directly
      ├─ Other app + Talk to Window closed   ──▶ Double-tap Right Option (starts voice input)
      └─ Other app + Talk to Window open     ──▶ Single-tap Right Option (stops & transcribes)
   └─ Exits in ~150 ms (zero resident background process)
```

### Two subtle macOS pitfalls handled for you

- **Isolated `.privateState` event source**: When Gemini Talk to Window activates, it briefly captures target-window context via a synthetic `⌘C`, which can leave the `Command` flag (`0x100000`) lingering in `.hidSystemState`. Inheriting `.hidSystemState` turns a synthetic `Right Option` tap into `⌘ + Right Option`, causing Gemini to ignore the stop signal. `logi-voice-trigger` creates a `.privateState` source and writes explicit `flagsChanged` bitmasks (`0x80140` / `0x100`), so no stale modifier ever leaks in.
- **State-aware `gemini` mode (Desktop App + Talk to Window)**: Inside the **Gemini Mac App** (`com.google.GeminiMacOS`), double-tapping a modifier doesn't trigger voice input — Gemini expects `⌘ + D`. In all other apps, Talk to Window starts hands-free mode on a **double-tap** and finishes/submits on a **single-tap**. Checking the frontmost bundle ID and window `owner` + `layer` handles all three states automatically with a single global Logi Options+ profile (no per-app Logi profile needed).

---

## Requirements

- macOS (Apple Silicon & Intel supported)
- **Logi Options+** installed and configured for your mouse
- One-time **Accessibility** permission for `LogiVoiceTrigger.app` (for `CGEvent.post`; **no** Screen Recording or Input Monitoring permission required)
- *(Only if building from source)* Xcode Command Line Tools (`swiftc` — install via `xcode-select --install` if needed)

---

## Quick Start (1 minute)

### Option A — Download Prebuilt Release (Fastest)

Best if you want the default setup (**Right Option** + **Gemini Talk to Window** smart toggle) without compiling:

1. Download `LogiVoiceTrigger-v*-macos-universal.zip` from the [Latest Release](https://github.com/dinghua/logi-voice-trigger/releases/latest), unzip it, and move `LogiVoiceTrigger.app` to `~/Applications/`.
2. Because the prebuilt release uses an ad-hoc signature (no paid Apple Developer ID), clear the macOS browser quarantine flag once:
   ```bash
   xattr -cr ~/Applications/LogiVoiceTrigger.app
   ```

### Option B — Build from Source (Custom keys/modes or full local audit)

Source compilation takes ~2 seconds and lets you inspect all ~150 lines of Swift or customize `--key` / `--mode`:

```bash
git clone https://github.com/dinghua/logi-voice-trigger.git
cd logi-voice-trigger
./build.sh
```

This compiles `src/main.swift`, generates `~/Applications/LogiVoiceTrigger.app`, applies an ad-hoc signature, and registers it with LaunchServices.

### 2. Grant Accessibility permission (one-time)

1. Open **System Settings → Privacy & Security → Accessibility**.
2. Click **`+`**, select `~/Applications/LogiVoiceTrigger.app`, and enable its toggle.

### 3. Bind to your mouse button in Logi Options+

1. Open **Logi Options+** and select your mouse.
2. Click **Thumb button** (or any button you want to remap).
3. Under **Other actions**, choose **Open application** and select `LogiVoiceTrigger.app`.

Done! Click once to start Gemini Talk to Window without stealing focus from your current window; click once again after speaking to finish and transcribe.

---

## Customization

`build.sh` embeds `--key` and `--mode` into `Info.plist` (`LVTKey` / `LVTMode`), so you can build triggers for other apps or multiple buttons:

```bash
# Default: Right Option + Gemini smart toggle (double-tap open, single-tap close)
./build.sh

# Build a Universal binary (arm64 + x86_64)
./build.sh --universal

# Always double-tap Right Option (e.g. Superwhisper / Wispr Flow toggle)
./build.sh --key right-option --mode double-tap --name VoiceDoubleTap

# Always single-tap Right Command into a custom folder
./build.sh --key right-command --mode single-tap --name RCommandTap --install-dir "$HOME/Applications"
```

### Supported `--key` values

`right-option`, `left-option`, `right-command`, `left-command`, `right-shift`, `left-shift`, `right-control`, `left-control`

### Supported `--mode` values

- `gemini` *(default)*: Sends `⌘ + D` when the Gemini Mac App (`com.google.GeminiMacOS`) is frontmost; in other apps, double-taps if Talk to Window overlay is inactive and single-taps if active.
- `double-tap`: Always posts a double-tap.
- `single-tap`: Always posts a single-tap.

### Dry-run & CLI inspection

You can test argument/plist resolution without posting any keyboard events or needing Accessibility permission:

```bash
~/Applications/LogiVoiceTrigger.app/Contents/MacOS/LogiVoiceTrigger --dry-run
```

---

## Troubleshooting

- **Nothing happens after rebuilding the app**:
  Ad-hoc code signing changes the binary's CDHash on every rebuild, which invalidates the existing Accessibility entry even if the toggle still looks "On". Open **System Settings → Privacy & Security → Accessibility**, select `LogiVoiceTrigger`, click **`-`** to remove it, then click **`+`** to add `~/Applications/LogiVoiceTrigger.app` again.
- **Gemini window detection stops matching after a Gemini app update**:
  Run `--dry-run` while Gemini Talk to Window is open. If `geminiActive=false`, inspect the overlay's `kCGWindowLayer` and update `layer == 2 || layer == 3` in `isGeminiTalkActive()` inside `src/main.swift`, then rerun `./build.sh`.
- **Want hold-to-talk (push-to-talk) on the mouse button?**
  Because Logi Options+ `Open application` only fires on button press (not hold duration), this tool provides click-to-toggle rather than hold-to-talk. Your physical keyboard modifier key still supports hold-to-talk as usual.

## Uninstall

1. Reset the button in **Logi Options+**.
2. Remove `LogiVoiceTrigger` from **System Settings → Privacy & Security → Accessibility**.
3. Delete `~/Applications/LogiVoiceTrigger.app`.

## License

[MIT](LICENSE)
