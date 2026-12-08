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
2. **Keyboard layouts.** The layouts you want must be enabled in
   *System Settings → Keyboard → Input Sources*.
   The built-in keyboard keeps the layout in use the first time you type on it; each external keyboard
   is set up when you connect it (AutoKeySwitch asks when more than one layout could fit).
   To change one later, pick it from the app's menu or switch layout by hand while typing on that keyboard.
3. **Open at login.** In the app's menu, turn on **Settings → Open at Login**.
4. Optional: the AutoKeySwitch icon already shows the active layout, so you can hide the system one in
   *System Settings → Keyboard → Text Input → Edit… → Show Input menu in menu bar*.

## Updating

```bash
git pull
```

```bash
./scripts/install.sh
```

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
| The layout doesn't change | Check that the layout picked in the menu is enabled in Input Sources. |
| Every keyboard counts as external | Karabiner-Elements and similar tools create a virtual keyboard, so key presses come from it. |

## Uninstalling

1. In the app's menu, choose **Quit AutoKeySwitch**.
2. Move `AutoKeySwitch.app` from Applications to the Trash.
3. Remove AutoKeySwitch from *Privacy & Security → Input Monitoring* and from *General → Login Items*.
