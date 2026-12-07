# AutoKeySwitch

A macOS menu bar app that switches the input layout based on the keyboard you're typing on.
Give the MacBook's built-in keyboard one layout and external keyboards another, and AutoKeySwitch
changes layout the moment you start typing on the other keyboard. For example:

- a German QWERTZ MacBook with an external US keyboard: built-in → **German**, external → **U.S.**
- a US MacBook with an external French AZERTY keyboard: built-in → **U.S.**, external → **French**
- an Italian MacBook with an external keyboard used for coding: built-in → **Italian – Pro**, external → **U.S. International – PC**

Any layout enabled in *System Settings → Keyboard → Input Sources* works.

The menu bar icon shows two keys: the one in front is the active layout (US, DE, IT…), and the keys swap places when it changes.

## Setup

There's nothing to configure up front. The first time, switch layout by hand (🌐 / Fn or ⌃Space)
while typing on each keyboard: AutoKeySwitch remembers it for that keyboard and applies it from then on.
You can also pick each layout from the app's menu (**Built-in keyboard** / **External keyboard**).

## PC-layout keyboards

Many external keyboards (mechanical ones especially) have the Windows order in the bottom-left corner:
**Ctrl, Win, Alt**, with Alt next to the space bar. On a Mac that puts ⌥ Option where your thumb
expects ⌘ Command. Turn on **Swap ⌥ Option and ⌘ Command on External Keyboard** in the app's menu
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
**Input Monitoring** permission, then turn on **Open at Login** from the app's menu.

👉 Full guide (requirements, building from Xcode, updating, signing, troubleshooting): **[BUILD.md](BUILD.md)**

## Development

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen).
If you change `project.yml`, regenerate it with `xcodegen generate`.

## Icons

- `Design/AppIcon.svg` is the source of the app icon. After editing it, regenerate the PNGs with
  `swift tools/render-app-icon.swift` (from the project folder).
- The menu bar icon is drawn in code (`Sources/MenuBarIcon.swift`): two keys with sync arrows.
  The front key shows the active layout (US, IT…); when the layout changes, the two keys swap places.
  "!" = the Input Monitoring permission is missing.

## How it works

- `KeyboardMonitor.swift` listens to key presses with IOHIDManager and reads which device they come from.
  The MacBook keyboard has the `Built-In` property; every other keyboard counts as external.
  Only the source keyboard of a key press matters: characters are never stored or sent anywhere.
- `ModifierSwap.swift` swaps left Option/Command on external keyboards with the same HID key remapping
  `hidutil` uses (`UserKeyMapping`), keeping any mapping set by other tools.
- `InputSources.swift` switches the layout with the Text Input Sources (TIS) API.
- The layout changes only when you move from one keyboard to the other.
- A layout you pick by hand while typing on a keyboard becomes that keyboard's layout (stored in the app's preferences).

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
