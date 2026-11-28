<div align="center">

# 🐍 Ouroborus Shell

**A hyper-refined, reactive desktop shell for Hyprland built on Quickshell & Qt 6.**

[![Arch Linux](https://img.shields.io/badge/Arch_Linux-Compatible-1793D1?style=for-the-badge&logo=arch-linux&logoColor=white)](https://archlinux.org)
[![CachyOS](https://img.shields.io/badge/CachyOS-Optimized-00A86B?style=for-the-badge&logo=linux&logoColor=white)](https://cachyos.org)
[![Hyprland](https://img.shields.io/badge/Hyprland-Wayland-00FFFF?style=for-the-badge&logo=wayland&logoColor=black)](https://hyprland.org)
[![Qt6](https://img.shields.io/badge/Qt-6.12-41CD52?style=for-the-badge&logo=qt&logoColor=white)](https://qt.io)
[![Author](https://img.shields.io/badge/Author-@Pratyush283p-blueviolet?style=for-the-badge)](https://github.com/Pratyush283p)
[![License](https://img.shields.io/badge/License-GPL--3.0-orange?style=for-the-badge)](LICENSE)

[**Live Demo & Documentation**](https://pratyush283p.github.io/ouroborus-shell/) • [**Report Bug**](https://github.com/Pratyush283p/ouroborus-shell/issues) • [**Request Feature**](https://github.com/Pratyush283p/ouroborus-shell/issues)

---

</div>

## ⚡ Quick Install

Install Ouroborus Shell in seconds with a single command:

```bash
bash <(curl -sSL https://raw.githubusercontent.com/Pratyush283p/ouroborus-shell/main/install.sh)
```

> [!TIP]
> The automated installer checks required system dependencies, creates a safe backup of any existing setup, configures autostart, and installs the `ouroborus` management CLI to `~/.local/bin/`.

---

## 🌟 Highlights & Features

### 🎨 Material Design 3 & Dynamic Color Engine
- Full Material 3 tonal palettes dynamically generated from your active wallpaper.
- Real-time color synchronization across bars, panels, cards, and popouts.

### 🎬 Hardware-Accelerated Live Wallpapers & Previews
- Supports ultra-high-definition video wallpapers (`.mp4`, `.mkv`, `.webm`) using `QtMultimedia` & VAAPI hardware acceleration.
- Integrated live interactive previews right inside the **Wallpaper & Style** control panel with muted video looping and automatic static thumbnail fallbacks.
- Intelligent pause heuristics (pauses automatically on battery threshold, fullscreen apps, and game mode).

### 🏝️ Dynamic Notch Island
- Interactive top island that expands fluidly to display media playback, vinyl disc animations, active download rings, and notification alerts.
- Synchronized with active MPRIS players (`Spotify`, `Cider`, browsers).

### 🤖 Built-in Antigravity AI Engine
- Native AI assistant embedded inside the launcher and control panels.
- Configured out of the box with support for **Gemini 3.8 Flash**, **Gemini 3.8 Pro**, **Gemini 3.5**, **Claude 3.7 Sonnet**, and custom local OpenAI-compatible endpoints.

### 🌦️ Smart Weather System
- Live weather tracking with fluid atmospheric background shaders, hourly forecast carousels, and metric/imperial toggles.

### 🔄 One-Click Updates & CachyOS Integration
- **Unified Shell Updates**: Non-destructive update engine with protected files immunity (your custom widgets, configs, and models are never clobbered).
- **CachyOS Package Manager**: Dedicated one-click launcher that opens interactive `cachy-update` in terminal with full sudo authentication.

---

## 🛠️ The `ouroborus` CLI

Ouroborus comes with a dedicated CLI tool to manage every aspect of your shell:

| Command | Description |
| :--- | :--- |
| `ouroborus start` | Launch the shell in background daemon mode |
| `ouroborus stop` | Gracefully unload and stop the shell |
| `ouroborus restart` | Cleanly restart and reload shell QML components |
| `ouroborus status` | Check PID, memory footprint, uptime, and active monitors |
| `ouroborus nexus [page]` | Open Nexus control center directly (`updates`, `wallandstyle`, `antigravity`, etc.) |
| `ouroborus wallpaper [file]` | Apply a static or live wallpaper |
| `ouroborus update` | Check and pull updates directly from the official repository |
| `ouroborus doctor` | Audit all system dependencies and QML integrity |
| `ouroborus logs [-f]` | Inspect or live-follow shell debug logs |

---

## ⌨️ Default Keybindings

| Keybinding | Action |
| :--- | :--- |
| `SUPER + Tab` or `CTRL + Tab` | Workspace Overview (Desktop & Trackpad friendly) |
| `SUPER + Space` | Toggle Launcher & Application Search |
| `SUPER + N` | Open Nexus Control Center |
| `SUPER + V` | Open Clipboard Manager |
| `SUPER + Shift + S` | Area Screenshot with Annotation |

---

## 📦 Manual Installation

If you prefer installing manually from source:

```bash
# 1. Clone the repository
git clone https://github.com/Pratyush283p/ouroborus-shell.git ~/.local/share/caelestia-shell

# 2. Link configuration for Quickshell
mkdir -p ~/.config/quickshell
ln -sf ~/.local/share/caelestia-shell ~/.config/quickshell/caelestia

# 3. Install management CLI
mkdir -p ~/.local/bin
cp ~/.local/share/caelestia-shell/bin/ouroborus ~/.local/bin/ouroborus
chmod +x ~/.local/bin/ouroborus

# 4. Start the shell
ouroborus start
```

### Dependencies

- **Compositor**: `hyprland`
- **Shell Engine**: `quickshell` (or `quickshell-git`)
- **Terminal**: `foot`
- **Runtime**: `python3`, `qt6-multimedia`, `ffmpeg`
- **Audio / Backlight**: `wireplumber` (`wpctl`), `brightnessctl`

---

## 📂 Architecture

```
ouroborus-shell/
├── bin/                 # Ouroborus CLI utility
├── components/          # Reusable QML controls, shapes & animations
├── daemons/             # Background monitors (idle, shortcuts, rotator)
├── modules/
│   ├── background/      # Wallpaper engine (live video & static)
│   ├── bar/             # Top status bar & tray items
│   ├── launcher/        # Fuzzy app launcher & AI popouts
│   ├── nexus/           # Nexus Control Center (settings, updates, wallpaper)
│   ├── notch/           # Dynamic Notch Island
│   └── sidebar/         # Quick toggles & notifications
├── scripts/             # Update engines & system integration
├── services/            # Global singletons (Wallpapers, Audio, Branding)
├── docs/                # GitHub Pages documentation site
├── install.sh           # Automated installer
└── shell.qml            # Root shell entrypoint
```

---

## 📄 License & Credits

- Shell built and maintained by **[@Pratyush283p](https://github.com/Pratyush283p)**.
- Upstream foundations from [Caelestia](https://github.com/caelestia-dots/shell) (GPL-3.0 License).
- Licensed under the [GNU General Public License v3.0](LICENSE).
