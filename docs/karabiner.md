# Karabiner-Elements

macOS only, off by default. Installs [Karabiner-Elements](https://karabiner-elements.pqrs.org) with one rule for Caps Lock, which no longer locks capitals:

- **Tapped**, it switches between English (ABC) and your previous Chinese input method when you let go.
- **Held**, it is Hyper (Control + Option + Shift + Command), for shortcuts such as Hyper + `C` in Raycast.

## After the install

Homebrew asks for your password during the install. Then:

1. Open Karabiner-Elements once and allow its driver extension, Accessibility and, if asked, Input Monitoring.
2. If Caps Lock does not get you to Chinese, log out and in once.

## What it changes

- **The rule** is merged into the selected profile of `~/.config/karabiner/karabiner.json`, before your other complex modifications. Your other rules stay.
- **The macOS shortcut** "Select the previous input source" (System Settings > Keyboard > Keyboard Shortcuts > Input Sources) is turned on and set to F18, which the rule sends from English.

Turning the item off removes the rule and puts the shortcut back, unless you changed it since. The app stays; `brew uninstall --cask karabiner-elements` removes it.

## When it does not work

- **Another complex modification uses Caps Lock**: remove one of the two, only the first applies.
- **A simple modification changes Caps Lock**: remove it. Those apply first, so the rule never sees the key.
- **`karabiner.json` has comments**: the installer leaves it alone. Add the rule in Karabiner's Settings > Complex Modifications.

The rule does not select Chinese directly, because macOS sometimes only half activates a Chinese, Japanese or Korean input method selected by a program: Zhuyin then shows `y 9 4` instead of ㄗㄞˋ.
