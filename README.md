<p align="center">
  <img alt="GhostMenu's icon, a white ghost on black" src="docs/images/icon.png" width="112" height="112">
</p>

<h1 align="center">GhostMenu</h1>

<p align="center">Shows the menu bar apps hiding behind your MacBook's notch</p>

<p align="center">
  <img alt="A MacBook menu bar with a ghost and the number 3. Below it, a second row shows the three hidden apps and a settings gear." src="docs/images/ghostmenu.png" width="640">
</p>

Too many menu bar apps and macOS just hides them behind the notch. No warning, they're just gone. GhostMenu counts them and lets you open them

- Click the ghost → hidden apps show up in a second row
- Click an app → opens right under its icon, click again to close it
- Ghost hops when another app gets hidden, sleeps when nothing is
- Keyboard shortcut if you want one (off by default)

<br>

## Install

1. Download the zip from [Releases](https://github.com/nickkjolsing/GhostMenu/releases/latest), move **GhostMenu.app** to `/Applications`

2. Open it. macOS will block it since I don't pay Apple $99 a year → **System Settings → Privacy & Security → Open Anyway**

3. Allow **Accessibility** when it asks, that's how it sees and opens the hidden apps

Needs Apple silicon and macOS 14+

> Only tested on macOS 26. macOS 27 changed how the menu bar works, so the count might be off

> Doesn't record your screen or typing. Only goes online when you check for updates

<br>

## Build it yourself

Needs Xcode Command Line Tools (`xcode-select --install`)

```bash
git clone https://github.com/nickkjolsing/GhostMenu.git
cd GhostMenu
./build.sh --install
```

macOS will ask for Accessibility again after each rebuild, since you won't have my signing cert

For releases, see [docs/RELEASING.md](docs/RELEASING.md)
