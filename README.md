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
  printed on its keys. When exactly one of your input sources fits, it's used without asking;
  otherwise AutoKeySwitch asks which input source to use, and adds it to your input sources if needed.
- Keyboards seen before get their layout back as soon as they're connected.

To change a keyboard's layout, pick it from the app's menu (one entry per connected keyboard),
or switch layout by hand (🌐 / Fn or ⌃Space) while typing on it: AutoKeySwitch remembers it.

## PC-layout keyboards

Many external keyboards (mechanical ones especially) have the Windows order in the bottom-left corner:
**Ctrl, Win, Alt**, with Alt next to the space bar. On a Mac that puts ⌥ Option where your thumb
expects ⌘ Command. Turn on **Settings → Swap ⌥ Option and ⌘ Command on External Keyboards** in the app's menu
to get the Mac order (Control, Option, Command) back. Only the left-hand keys are swapped,
and the MacBook's built-in keyboard is never touched.

The swap lives in the HID system, not in a file: the app applies it whenever a keyboard is connected
and removes it when you turn the option off or quit the app.
If your keyboard has its own Mac mode (often Fn + A or a switch), use that instead and leave this off.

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
  told apart by vendor and product ID. Mice and game controllers that present a keyboard interface
  for their buttons (no keyboard LEDs, and also a mouse, pointer, joystick or gamepad) are ignored.
  Either way can be overridden in **Settings → Use as Keyboard**, or with **Not a Keyboard** in the
  new-keyboard dialog (a keyboard with a built-in touchpad and no Caps Lock LED, a game controller…).
  Only the source keyboard of a key press matters: characters are never stored or sent anywhere.
- `KeyboardSetup.swift` sets up new keyboards: it reads the HID country code or the keyboard type
  Keyboard Setup Assistant stored (`/Library/Preferences/com.apple.keyboardtype.plist`), keeps the
  enabled input sources that fit, and asks when there isn't exactly one.
- `ModifierSwap.swift` swaps left Option/Command on external keyboards (not on mice) with the same HID key remapping
  `hidutil` uses (`UserKeyMapping`), keeping any mapping set by other tools.
- `InputSources.swift` switches the layout with the Text Input Sources (TIS) API.
- The layout changes only when you move from one keyboard to the other.
- A layout you pick by hand while typing on a keyboard becomes that keyboard's layout (stored in the app's preferences).
- Two keyboards of the same make and model share a layout.

## Known limitations

- The switch happens on the first key pressed on the new keyboard, so that character may still come out in the previous layout.
  To avoid it, tap a modifier first (⇧ or ⌘): that's enough to switch the layout.
- Tools that create a virtual keyboard (Karabiner-Elements and similar) make every key press look external.

## Diagnostics

```bash
"/path/AutoKeySwitch.app/Contents/MacOS/AutoKeySwitch" --list      # detected keyboards and enabled layouts
"/path/AutoKeySwitch.app/Contents/MacOS/AutoKeySwitch" --verbose   # log every switch
```

## License

[MIT](LICENSE)
