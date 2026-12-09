# Building and installing AutoKeySwitch

There is no ready-made download: you build the app on your own Mac, which takes a few minutes.

> **Why no download?** To distribute an app downloaded from the internet, Apple requires a paid
> Developer ID certificate and notarization. Without them macOS blocks the app, especially one that,
> like this, reads the keyboard. An app you build yourself on your own Mac doesn't have this problem.

## Requirements

| | |
|---|---|
| **macOS 13** or later | |
| **Xcode** | Free, from the [Mac App Store](https://apps.apple.com/app/xcode/id497799835). Downloading it needs an Apple ID, like any App Store app. |
| **Apple developer account** | **Not needed.** The app is signed with "Sign to Run Locally". |

The Command Line Tools alone are not enough: you need the full Xcode.

After installing it, open Xcode once and accept the license.
If Terminal says it can't find Xcode, select it with:

```bash
sudo xcode-select -s /Applications/Xcode.app
```

## 1. Get the code

```bash
git clone https://github.com/JoWood94/autokeyswitch.git
```

```bash
cd autokeyswitch
```

Alternatively, on GitHub choose **Code → Download ZIP** and unzip it.

## 2. Build and install

### Option A: from Terminal (recommended)

```bash
./scripts/install.sh
```

The script builds the app, copies it to **Applications** and launches it.
If Applications isn't writable, it uses `~/Applications`.
Build files stay in the project's `build/` folder.

### Option B: from Xcode

1. Open `AutoKeySwitch.xcodeproj`.
2. Choose **Product → Archive**.
3. In the window that opens, choose **Distribute App → Custom → Copy App** and save it.
4. Drag `AutoKeySwitch.app` into **Applications** and open it.

## 3. First launch

1. **Input Monitoring permission.** macOS asks for it on first launch: grant it in
   *System Settings → Privacy & Security → Input Monitoring*.
   Until then, the menu bar icon shows a key with "!". As soon as you grant it, the app starts on its own.
2. **Keyboard layouts.** Nothing to set up by hand:
   - the built-in keyboard keeps the layout in use the first time you type on it;
   - each external keyboard is set up when you connect it. If macOS opens **Keyboard Setup Assistant**
     ("press the key to the right of the left Shift…"), complete it: AutoKeySwitch waits for it and uses
     what it finds out. When exactly one of your enabled layouts fits, it's picked without asking;
     otherwise a **New keyboard** dialog asks, and a layout you haven't enabled yet in
     *System Settings → Keyboard → Input Sources* is added for you;
   - keyboards that are already connected when the app starts are set up the same way.

   To change one later, pick it from the app's menu or switch layout by hand while typing on that keyboard.
3. **Open at login.** In the app's menu, turn on **Settings → Open at Login**.
   If an external keyboard has the PC order (Ctrl, Win, Alt), also turn on
   **Swap ⌥ Option and ⌘ Command** in its submenu (the **New keyboard** dialog offers it too).
4. Optional: the AutoKeySwitch icon already shows the active layout, so you can hide the system one in
   *System Settings → Keyboard → Text Input → Edit… → Show Input menu in menu bar*.

## Updating

```bash
git pull
```

```bash
./scripts/install.sh
```

The script quits the running copy first (removing the Option/Command swap, which the new copy
applies again). Your settings (each keyboard's layout, devices marked in **Use as Keyboard**,
which keyboards have the swap) are kept: they live in the app's preferences, not inside the app.
Versions before the swap was per keyboard had a single switch: if it was on, it is turned on for
each keyboard set up so far. Turn it off in the submenu of any keyboard that doesn't need it.

With "Sign to Run Locally", macOS treats every new build as a different app.
After an update you need to grant Input Monitoring again:
remove the old AutoKeySwitch entry from the list and turn on the new one.

### Keeping the permission across updates

If you have an Apple certificate (even the free "Apple Development" one Xcode creates for your Apple ID),
sign the app with it and the permission survives updates.

1. Copy `Config/Signing.local.xcconfig.example` to `Config/Signing.local.xcconfig`.
2. Fill in your certificate and Team ID. List them with:

```bash
security find-identity -v -p codesigning
```

`Signing.local.xcconfig` is ignored by git, so your details never end up in the repository.

## Troubleshooting

| Problem | Fix |
|---|---|
| `xcodebuild: error: … requires Xcode` | Only the Command Line Tools are installed: install Xcode and select it with `xcode-select` (see above). |
| Terminal asks you to accept the Xcode license | Open Xcode once, or run `sudo xcodebuild -license accept`. |
| The icon shows "!" | Input Monitoring hasn't been granted (see *First launch*). |
| The layout doesn't change | Check that the layout picked in the menu is enabled in Input Sources, and that **Enabled** is on. |
| A new keyboard got the wrong layout | macOS only knows its shape (ANSI/ISO/JIS), and one of your layouts fitted it. Pick the right one from the menu, or switch layout by hand while typing on it. |
| A mouse or game controller asks to be set up as a keyboard | Choose **Not a Keyboard** in the dialog, or uncheck it in **Settings → Use as Keyboard**. |
| A keyboard doesn't appear in the menu | It doesn't look like a keyboard (e.g. it has a built-in touchpad and no Caps Lock LED): check it in **Settings → Use as Keyboard**. |
| The dialog came up at a bad moment | Choose **Later**: it asks again the next time you connect that keyboard, or pick its layout from the menu. |
| Option and Command are still swapped after quitting | The app was force-quit (e.g. `kill -9`) and couldn't undo it: open AutoKeySwitch and quit it normally, or unplug and replug the keyboard. |
| Option and Command are swapped on a keyboard that has Mac keys | It got the swap from the old single switch: turn off **Swap ⌥ Option and ⌘ Command** in that keyboard's submenu. |
| Every keyboard counts as external | Karabiner-Elements and similar tools create a virtual keyboard, so key presses come from it. |

To see what the app detects (each device, whether it counts as a keyboard, what macOS knows of it and
its layout), run:

```bash
/Applications/AutoKeySwitch.app/Contents/MacOS/AutoKeySwitch --list
```

## Uninstalling

1. In the app's menu, choose **Quit AutoKeySwitch**.
2. Move `AutoKeySwitch.app` from Applications to the Trash.
3. Remove AutoKeySwitch from *Privacy & Security → Input Monitoring* and from *General → Login Items*.
4. Optionally, delete its settings:

```bash
defaults delete local.autokeyswitch
```
