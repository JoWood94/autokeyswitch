# AutoKeySwitch

A macOS menu bar app that switches the input layout based on the keyboard you're typing on.
Each keyboard keeps its own layout, and AutoKeySwitch changes layout the moment you start typing
on another keyboard. For example:

- a German QWERTZ MacBook with an external US keyboard: built-in → **German**, external → **U.S.**
- a US MacBook with an external French AZERTY keyboard: built-in → **U.S.**, external → **French**
- an Italian MacBook with an external keyboard used for coding: built-in → **Italian – Pro**, external → **U.S. International – PC**

Any layout enabled in *System Settings → Keyboard → Input Sources* works.

The menu bar icon shows two keys: the one in front is the active layout (US, DE, IT…), and the keys swap places when it changes.
With only one keyboard connected it shows a single key.

## Setup

There's nothing to configure up front.

- **Built-in keyboard:** it keeps the layout in use the first time you type on it.
- **A keyboard AutoKeySwitch hasn't seen before:** it is set up as soon as you connect it.
  If macOS opens Keyboard Setup Assistant to identify it, AutoKeySwitch waits for it to finish.
  macOS only knows the keyboard's shape (ANSI, ISO, JIS) or, for some keyboards, the language
  printed on its keys, never the exact input source (U.S. or U.S. International?). So:
  - when exactly one of your enabled input sources fits, it's used without asking
    (an ANSI keyboard on a Mac with Italian and U.S. International enabled gets U.S. International);
  - otherwise a **New keyboard** dialog asks for the language and input source, the way System Settings
    does, with your enabled ones first. A layout you haven't enabled yet is added to your input sources.
    **Later** leaves it unset (pick it from the menu when you like); **Not a Keyboard** tells
    AutoKeySwitch to ignore that device.
- Keyboards seen before get their layout back as soon as they're connected.
- Each keyboard is recognized by make and model, so two identical keyboards share a layout.

To change a keyboard's layout, pick it from the app's menu, or switch layout by hand
(🌐 / Fn or ⌃Space) while typing on it: AutoKeySwitch remembers it for that keyboard.

### Mice and game controllers

Many mice (Logitech's MX series, for one) and game controllers (Xbox) tell macOS they are also a
keyboard, to send shortcuts from their extra buttons. AutoKeySwitch ignores them: their buttons don't
switch layout, and they don't appear in the menu. If it gets a device wrong either way (say, a keyboard
with a built-in touchpad), fix it in **Settings → Use as Keyboard**.

## Menu

```
Last keyboard: EPOMAKER TH80 X
Enabled
───────────────────────────────────
Built-in keyboard: Italian                 ▸
EPOMAKER TH80 X: U.S. International – PC   ▸   one row per connected keyboard
    ✓ U.S. International – PC                  its layout, from your input sources
      Italian
    ─────────────────────────────
    ✓ Swap ⌥ Option and ⌘ Command              per keyboard (external ones only)
───────────────────────────────────
Settings                                   ▸
    Use as Keyboard                            every connected device that claims to be a keyboard
      ✓ EPOMAKER TH80 X
        MX Master 3
    Open at Login
Quit AutoKeySwitch
```

**Enabled** pauses switching without quitting the app.

## PC-layout keyboards

Many external keyboards (mechanical ones especially) have the Windows order in the bottom-left corner:
**Ctrl, Win, Alt**, with Alt next to the space bar. On a Mac that puts ⌥ Option where your thumb
expects ⌘ Command. Turn on **Swap ⌥ Option and ⌘ Command** in that keyboard's submenu (or in the
**New keyboard** dialog) to get the Mac order (Control, Option, Command) back. It's set per keyboard:
only the left-hand keys of the keyboards you choose are swapped, and the MacBook's built-in keyboard
is never touched.

The swap lives in the HID system, not in a file: the app applies it whenever the keyboard is connected
(reconnects and wake from sleep included) and removes it when you turn the option off or quit the app.
If your keyboard has its own Mac mode (often Fn + A or a switch, or automatic OS detection as on many Logitech
keyboards), use that instead and leave this off for it.

## Installation

There is no ready-made download: you build the app on your own Mac. You need **Xcode** (free); you **don't** need an Apple developer account.

```bash
git clone https://github.com/JoWood94/autokeyswitch.git
```

```bash
cd autokeyswitch && ./scripts/install.sh
```

The script builds the app, installs it in Applications and launches it. On first launch grant the
**Input Monitoring** permission, then turn on **Settings → Open at Login** from the app's menu.

👉 Full guide (requirements, building from Xcode, updating, signing, troubleshooting): **[BUILD.md](BUILD.md)**

## Development

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen).
If you change `project.yml`, regenerate it with `xcodegen generate`.

## Icons

- `Design/AppIcon.svg` is the source of the app icon. After editing it, regenerate the PNGs with
  `swift tools/render-app-icon.swift` (from the project folder).
- The menu bar icon is drawn in code (`Sources/MenuBarIcon.swift`): two keys with sync arrows.
  The front key shows the active layout (US, IT…); when the layout changes, the two keys swap places.
  With a single keyboard connected, only the front key is drawn.
  "!" = the Input Monitoring permission is missing.

## How it works

- `KeyboardMonitor.swift` listens to key presses with IOHIDManager and reads which device they come from.
  The MacBook keyboard has the `Built-In` property; every other keyboard counts as external and is
  told apart by vendor and product ID. A device counts as a keyboard if it declares keyboard LEDs
  (Caps Lock: only devices you type on need to know its state) or has an interface that is nothing
  but a keyboard. Mice and game controllers also declare a mouse, pointer, joystick or gamepad, and
  no LEDs. The user's choice in **Settings → Use as Keyboard** wins over this.
  Only the source keyboard of a key press matters: characters are never stored or sent anywhere.
- `KeyboardSetup.swift` sets up new keyboards: it reads the HID country code or the keyboard type
  Keyboard Setup Assistant stored (`/Library/Preferences/com.apple.keyboardtype.plist`), keeps the
  enabled input sources that fit, and asks when there isn't exactly one.
- `ModifierSwap.swift` swaps left Option/Command on the external keyboards that have it on, with the
  same HID key remapping `hidutil` uses (`UserKeyMapping`), keeping any mapping set by other tools.
  A reconnected keyboard gets a new HID service, possibly a moment after it appears: the app keeps
  trying for up to 10 seconds. The swap is removed on quit, `pkill` included.
- `InputSources.swift` switches the layout with the Text Input Sources (TIS) API.
- The layout changes only when you move from one keyboard to the other.
- A layout you pick by hand while typing on a keyboard becomes that keyboard's layout (stored in the app's preferences).

## Known limitations

- The switch happens on the first key pressed on the new keyboard, so that character may still come out in the previous layout.
  To avoid it, tap a modifier first (⇧ or ⌘): that's enough to switch the layout.
- Tools that create a virtual keyboard (Karabiner-Elements and similar) make every key press look external.
- Two keyboards of the same make and model share a layout.

## Diagnostics

```bash
"/path/AutoKeySwitch.app/Contents/MacOS/AutoKeySwitch" --list      # devices, whether each is a keyboard, what macOS knows of it, its layout
"/path/AutoKeySwitch.app/Contents/MacOS/AutoKeySwitch" --verbose   # log every switch
```

## License

[MIT](LICENSE)
