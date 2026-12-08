# Per-keyboard layouts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remember a layout per physical keyboard and set up new keyboards on connection.

**Architecture:** `KeyboardMonitor` reports connections/removals with a stable keyboard id.
A new `KeyboardSetup` resolves a layout from hardware info (HID country code, macOS keyboard type)
and the enabled input sources, or asks with a dialog. `Settings` stores layouts per keyboard id.

**Tech Stack:** Swift 5, AppKit, IOKit HID, Carbon Text Input Sources. No test target: pure logic is
checked with a throwaway script, the rest by building and running the app.

**Spec:** `docs/superpowers/specs/2026-12-07-per-keyboard-layouts-design.md`

## Global Constraints

- macOS 13+, no new dependencies; new files must be added to `AutoKeySwitch.xcodeproj` and `project.yml` sources (`Sources/` is globbed).
- All UI text, comments and docs in English.
- Keep the Option/Command swap from 3f1d6be working.

## Review Focus

- One device exposing several HID keyboard interfaces → one dialog, one menu row.
- Keyboard Setup Assistant opens after the connection event → setup waits for it to quit.
- Dialog dismissed with "Later" → no switching for that keyboard, row shows "Not set", no re-prompt until reconnected.
- Keyboards already connected at launch → same flow; legacy `source.external` consumed first.
- Input Monitoring not granted → no callbacks; nothing breaks, icon shows "!".

---

### Task 1: Keyboard identity and per-keyboard settings

**Files:** Modify `Sources/KeyboardMonitor.swift`, `Sources/Settings.swift`

**Produces:**
- `KeyboardInfo.id: String` — `"builtin"` for built-in, else `"%04x:%04x"` (vendor:product), name if both 0.
- `KeyboardInfo.countryCode: Int`
- `KeyboardMonitor.onKeyboardRemoved: ((KeyboardInfo) -> Void)?`
- `KeyboardMonitor.connectedKeyboards()` deduplicated by `id`.
- `Settings.sourceID(for id: String) -> String?`, `Settings.setSourceID(_:for id: String)`
  (key `source.<id>`; `"builtin"` maps to the existing `source.builtIn` key).
- `Settings.takeLegacyExternalSourceID() -> String?` (reads and removes `source.external`).

### Task 2: Layout resolution

**Files:** Create `Sources/KeyboardSetup.swift`; modify `Sources/InputSources.swift`

**Produces:**
- `InputSources.layouts() -> [InputSource]` (installed, keyboard-layout type, enable-capable),
  `InputSources.enable(id:) -> Bool`, `InputSource.isEnabled`.
- `enum KeyboardHardware { case countryCode(Int), shape(PhysicalShape), unknown }`,
  `enum PhysicalShape { ansi, iso, jis }`; `KeyboardHardware.read(for: KeyboardInfo)`.
- `KeyboardSetup.compatible(_ sources: [InputSource], with: KeyboardHardware) -> [InputSource]`
  (rules in spec §3).
- Check with a script: ANSI + [Italian-Pro, USInternational-PC] → [USInternational-PC];
  ISO + same → [Italian-Pro]; ANSI + [US, USInternational-PC] → both; country 14 → Italian ones.

### Task 3: New-keyboard flow and dialog

**Files:** `Sources/KeyboardSetup.swift`, `Sources/AppDelegate.swift`

- Queue per keyboard id; 3 s delay; wait for `com.apple.KeyboardSetupAssistant` termination.
- Silent assign when exactly one compatible enabled source; else `NSAlert` with pop-up
  ("Use Layout" disabled until a choice when nothing is pre-selected, "Later").
- Switching and learning keyed by keyboard id; built-in learns current layout on first use.

### Task 4: Icon and menu

**Files:** `Sources/MenuBarIcon.swift`, `Sources/AppDelegate.swift`

- `MenuBarIcon.image(label:single:)`: single key when only the built-in keyboard is connected.
- Menu: built-in row + one row per connected external keyboard; refresh icon on connect/remove.

### Task 5: Docs, build, verify

- README/BUILD setup text; `./scripts/install.sh --build-only`; run with `--list` and `--verbose`.
