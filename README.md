# Ouroborus Shell

A reactive Wayland desktop shell for Hyprland built on Quickshell and Qt 6, with Material Design 3 dynamic theming, `skwd-wall-v2` animated wallpaper integration, and a unified configuration and update CLI.

[![Arch Linux](https://img.shields.io/badge/Arch_Linux-1793D1?style=flat-square&logo=arch-linux&logoColor=white)](https://archlinux.org)
[![Hyprland](https://img.shields.io/badge/Hyprland-Wayland-00B4D8?style=flat-square&logo=wayland&logoColor=white)](https://hyprland.org)
[![Qt 6](https://img.shields.io/badge/Qt-6-41CD52?style=flat-square&logo=qt&logoColor=white)](https://qt.io)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue?style=flat-square)](LICENSE)

[Documentation](https://pratyush283p.github.io/Ouroborus/) · [Issues](https://github.com/Pratyush283p/Ouroborus/issues)

---

## Installation

### Automated

```bash
bash <(curl -sSL https://raw.githubusercontent.com/Pratyush283p/Ouroborus/main/install.sh)
```

The installer checks system dependencies, backs up any existing shell configuration, sets up autostart, and installs the `ouroborus` CLI to `~/.local/bin/ouroborus`.

### Manual

```bash
git clone https://github.com/Pratyush283p/Ouroborus.git ~/.local/share/caelestia-shell

mkdir -p ~/.config/quickshell ~/.local/bin
ln -sf ~/.local/share/caelestia-shell ~/.config/quickshell/caelestia
cp ~/.local/share/caelestia-shell/bin/ouroborus ~/.local/bin/ouroborus
chmod +x ~/.local/bin/ouroborus

ouroborus start
```

### Dependencies

- **Compositor**: `hyprland`
- **Shell Runtime**: `quickshell` (or `quickshell-git`)
- **Media & Utilities**: `python3`, `qt6-multimedia`, `ffmpeg`, `foot`
- **Audio & Brightness**: `wireplumber` (`wpctl`), `brightnessctl`

---

## Core Features

- **Material Design 3 Color Engine**: Generates tonal palettes from the active wallpaper and synchronizes them across the bar, panels, cards, popouts, and `skwd-wall-v2`.
- **`skwd-wall-v2` Wallpaper & Selector Integration**:
  - Hardware-accelerated static and live video wallpaper playback (`skwd-wall-still` / `skwd-wall-vk`).
  - Interactive 3D/slice/depth wallpaper selector (`>wallpaper`), Colour Studio (`c`), and desktop clock widgets (`e`) with `Depth::Behind` foreground masking on static wallpapers and per-wallpaper widget memory.
  - Custom `WallpaperCrop` tool (`Crop` in Colour Studio) for non-destructive framing/zooming of both static and video wallpapers with persistent per-wallpaper crop memory.
    Install the Python package `ispc-texcomp` in the crop tool's Python environment to refresh Skwd's compressed selector thumbnails.
  - Update-safe patch workflow (`scripts/skwd-wall/update-skwd-wall` + `scripts/skwd-wall/skwd-custom.patch`).
  - The updater applies the Skwd Deck widget handoff patch and the Skwd Paper clock and depth patches, then rebuilds the daemon, still renderer, and picker together. Widgets appear after the wallpaper transition with the applied palette and available depth masks.
- **Dynamic Notch Island**: Expands for MPRIS media controls, playback animations, download progress, and notifications.
- **Nexus Control Center**: Unified settings interface for panels, keybindings, assets, themes, weather, and non-destructive shell updates.
- **Smart Weather & Power Heuristics**: Atmospheric weather views and automatic media/wallpaper pausing on fullscreen windows, game mode, or battery thresholds.

---

## `ouroborus` CLI

| Command | Description |
| :--- | :--- |
| `ouroborus start` | Start the shell in background daemon mode |
| `ouroborus stop` | Gracefully stop the running shell |
| `ouroborus restart` | Reload shell QML components and clear transient caches |
| `ouroborus status` | Show PID, memory usage, uptime, and active outputs |
| `ouroborus nexus [page]` | Open Nexus directly (`updates`, `wallpaper`, etc.) |
| `ouroborus wallpaper [file]` | Apply a static or live wallpaper |
| `ouroborus update` | Check and apply shell updates |
| `ouroborus doctor` | Audit system dependencies and QML integrity |
| `ouroborus logs [-f]` | View or follow shell logs |

---

## Default Keybindings

| Keybinding | Action |
| :--- | :--- |
| `SUPER + Tab` / `CTRL + Tab` | Workspace Overview |
| `SUPER + Space` | Application Launcher (`>wallpaper` for `skwd-wall-v2`) |
| `SUPER + N` | Nexus Control Center |
| `SUPER + V` | Clipboard Manager |
| `SUPER + Shift + S` | Area Screenshot |

To open the window switcher with **Super+Alt+Tab**, add this to your Hyprland Lua keybindings:

```lua
hl.bind("SUPER + ALT + TAB", hl.dsp.global("caelestia:windowSwitcher"))
```

Press **Enter** to focus the selected window or **Esc** to dismiss the switcher.

---

## Project Structure

```text
Ouroborus/
├── bin/                   # ouroborus CLI entrypoint
├── components/            # Shared QML controls, shapes, and animations
├── daemons/               # Background monitors (idle, shortcuts, wallpaper rotation)
├── modules/
│   ├── background/        # Wallpaper and desktop overlay integration
│   ├── bar/               # Status bar and system tray
│   ├── launcher/          # Fuzzy launcher and actions
│   ├── nexus/             # Nexus Control Center
│   ├── notch/             # Dynamic Notch Island
│   └── sidebar/           # Quick toggles and notification center
├── scripts/
│   ├── skwd-wall/         # Custom skwd-wall-v2 patch, updater, and WallpaperCrop
│   └── ...                # Update engines and system helpers
├── services/              # Global QML singletons
├── docs/                  # Documentation site
├── install.sh             # Automated installer
└── shell.qml              # Root Quickshell entrypoint
```

---

## Credits & Acknowledgments

Ouroborus Shell builds directly on the work and ideas of several open-source projects and contributors:

- **[Caelestia Shell](https://github.com/caelestia-dots/shell)** (`caelestia-dots`) — Upstream Quickshell desktop shell foundation, Material 3 architecture, and GPL-3.0 codebase.
- **[skwd-wall](https://github.com/liixini/skwd-wall)** (`liixini`) — Animated wallpaper engine, slice/depth selector, Drawing transitions, Colour Studio, and desktop depth widget system.
- **[Anserin](https://github.com/lukpednoi/Anserin)** (`lukpednoi`) — Notch island, UI layout patterns, and shell refinements.
- **[caelestia-aw](https://github.com/AdiAmbassador/caelestia-aw)** (`AdiAmbassador`) — Community Caelestia extensions and component inspiration.
- **[Caelestia Live Wallpapers Integration](https://github.com/SunnydeuS/Caelestia-Live-Wallpapers-Integration)** (`SunnydeuS`) — Live video wallpaper pipeline and preview integration ideas for Caelestia.
- **[Wallestile](https://github.com/coderPriyanshu007/Wallestile)** (`coderPriyanshu007`) — 3D wallpaper selector & store integration (`SUPER + B`).
- **Cykler** — Caelestia-based Quickshell customizations and layout inspiration.
- **Antigravity (Google DeepMind)** — AI coding assistant used for architecture, QML/Rust integrations, debugging, and update tooling.

---

## License

Maintained by **[@Pratyush283p](https://github.com/Pratyush283p)**. Licensed under the [GNU General Public License v3.0](LICENSE).
