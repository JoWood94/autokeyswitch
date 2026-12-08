# Per-keyboard layouts and new-keyboard setup

## Why

Layouts were stored per *kind* (one for the built-in keyboard, one for every external keyboard).
Plugging in a different external keyboard (a friend's US keyboard) gave no way to set it up, and the
3cec1d9 update left both keyboards "Not set" because the old hard-coded defaults had never been saved.
A physical keyboard's legends never change, so the layout belongs to the keyboard itself.

## Goals

- Each external keyboard remembers its own input source; keyboards seen before are applied silently.
- A keyboard never seen before is set up when it is connected, without asking whenever macOS already
  tells us enough to pick the only sensible layout.
- The built-in keyboard is never left without a layout and is never affected by external keyboards.
- Icon and menu reflect what is actually connected.

## Non-goals

- Guessing the input language from hardware: macOS only knows the physical shape (ANSI/ISO/JIS) or,
  for some keyboards, a HID country code. The user always picks the exact input source
  (e.g. U.S. vs U.S. International – PC); the app only skips the question when that choice is obvious.
- Per-keyboard Option/Command swap (stays global for external keyboards, see 3f1d6be).

## Behaviour

1. **Identity.** An external keyboard is identified by vendor ID + product ID. Several HID interfaces of
   one device count as one keyboard; two identical keyboards share a layout.
2. **Built-in.** If it has no layout, it takes the active one the first time it is typed on.
3. **New external keyboard** (connected, or already connected at launch, with no stored layout):
   - Wait ~3 s. If Keyboard Setup Assistant (`com.apple.KeyboardSetupAssistant`) is running,
     wait until it quits.
   - Hardware info: the HID `CountryCode` if non-zero, else the keyboard type macOS stored in
     `com.apple.keyboardtype` (`"<product>-<vendor>-0"`), mapped with `KBGetLayoutType` to ANSI/ISO/JIS.
   - Compatible enabled sources: ANSI → English layouts except British/Irish; ISO → all others;
     JIS → Japanese; country code → that language (US/UK split as for ANSI).
   - Exactly one compatible enabled source → assign it silently.
   - Otherwise → dialog "New keyboard: <name>" with a pop-up: compatible enabled sources first, other
     enabled sources, then "Other Layouts" grouped by language (installed but not enabled). Pre-selected
     only when there is no hardware info (first enabled source); with hardware info and no compatible
     enabled source nothing is pre-selected. Choosing a non-enabled layout enables it
     (`TISEnableInputSource`). "Later" leaves the keyboard unset; it can be chosen from the menu.
4. **Migration.** A stored legacy `source.external` is given to the first unknown external keyboard
   seen, then removed.
5. **Learning** (switching layout by hand while typing on a keyboard) now applies to that keyboard.
6. **Icon.** Only the built-in keyboard connected → a single key. Otherwise the two-key icon.
7. **Menu.** "Built-in keyboard" row always; one row per connected external keyboard, by name.
   No external rows when none is connected.

## Approaches considered

- *Ask the user to type on the new keyboard to identify it* — rejected: the connection event already
  tells which device arrived.
- *Send the user to System Settings to add a layout* — rejected: every Apple layout is installed, the
  app can enable it directly, and Settings cannot be opened on the Input Sources sheet.
- *Hardware info + enabled sources, dialog only when ambiguous* — chosen.
