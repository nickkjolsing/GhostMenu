<p align="center">
  <img alt="GhostMenu's icon, a white ghost on black" src="docs/images/icon.png" width="128" height="128">
</p>

<h1 align="center">GhostMenu</h1>

<p align="center">Shows the menu bar apps your MacBook's notch is hiding.</p>

<p align="center">
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-222222?logo=apple&amp;logoColor=white">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple_silicon-arm64-222222">
  <a href="https://github.com/nickkjolsing/GhostMenu/actions/workflows/build.yml"><img alt="Build" src="https://github.com/nickkjolsing/GhostMenu/actions/workflows/build.yml/badge.svg"></a>
</p>

When the menu bar runs out of room, macOS stops drawing the items nearest the notch without telling you. GhostMenu puts a count of them in the menu bar.

- The ghost hops when another app gets hidden, and sleeps when nothing is.
- Click the count to see the hidden apps in a second row. Click one to open it right under its icon.
- Prefer the keyboard? Turn on the shortcut in Settings, press <kbd>⌃</kbd><kbd>⌥</kbd><kbd>M</kbd> (or keys you choose) from anywhere, then use the arrow keys and Return.
- Click the gear at the end of the row for Settings, updates, and Quit. Right-clicking the count works too.

## Install

**Requirements** · Apple silicon and macOS 14 or later.

Tested on macOS 26. macOS 27 draws the menu bar differently and is untested, so GhostMenu may miscount hidden apps there.

Download the ZIP from [Releases](https://github.com/nickkjolsing/GhostMenu/releases/latest), unzip it, and move **GhostMenu.app** to `/Applications`.

The downloads are self-signed. Gatekeeper may block them because they lack Apple notarization.

The welcome window asks for one permission: choose **Allow…** and turn on GhostMenu in **System Settings → Privacy & Security → Accessibility**. macOS requires this to read which app owns each menu bar item and to open its menu. GhostMenu doesn't record your screen or keystrokes, and it only goes online when you check for updates.

<details>
<summary>Build from source</summary>

Building requires [Xcode Command Line Tools](https://developer.apple.com/xcode/resources/).

```sh
git clone https://github.com/nickkjolsing/GhostMenu.git
cd GhostMenu
./build.sh --install
```

Without the release certificate the build is ad-hoc signed, so macOS asks for Accessibility access again after each rebuild.

</details>

See [Releasing](docs/RELEASING.md) for versioning, signing, and publishing.
