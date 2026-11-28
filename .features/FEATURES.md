# Modular Feature Architecture & Generic Rebranding Guide

This document defines the generic architecture, naming conventions, and modular extension system of the desktop shell.

---

## 1. Directory & Canonical Identity

The shell uses a canonical layout designed to allow instant rebranding at any time:

| Asset | Canonical Path | Description |
|---|---|---|
| **Shell Source Directory** | `~/.local/share/caelestia-shell` | Primary QML source tree |
| **Quickshell Configuration** | `~/.config/quickshell/caelestia` | Quickshell active config root |
| **Shell Launcher** | `~/.local/bin/caelestia-shell` | Primary executable launcher |
| **Rebranding Tool** | `~/.local/bin/rebrand-shell` | One-command rebranding utility |
| **Process Priority Rule** | `scheduling/99-caelestia.rules` | Ananicy nice priority `-6` |
| **Features Manifest** | `.features/manifest.json` | Machine-readable feature registry |

---

## 2. Generic Modular Feature Architecture

All components belong to generic, decoupled domains:

```
.features/
├── manifest.json              # Central metadata & update-stream registry
├── FEATURES.md                # This architectural guide
│
├── core/                      # Base desktop shell foundation
│   ├── background/            # Desktop canvas & window layer
│   ├── bar/                   # Edge status bar & workspace switcher
│   ├── dashboard/             # Quick settings & system toggles
│   ├── drawers/               # Hidden pull-out utility panels
│   ├── launcher/              # Fuzzy app & action launcher
│   ├── lock/                  # Lock screen & PAM authenticator
│   ├── nexus/                 # Control center & preference manager
│   ├── notifications/         # Notification daemon & toast overlay
│   ├── session/               # Power menu & logout actions
│   ├── sidebar/               # Collapsible desktop sidebar
│   └── utilities/             # Helper tools & script runners
│
├── enhancements/              # Modular enhancements
│   ├── notch/                 # Dynamic Notch Island HUD
│   ├── notepad/               # Floating scratchpad popout
│   ├── todo/                  # Milestone & task manager
│   ├── aichat/                # AI Assistant drawer
│   ├── areapicker/            # Screen region capture & snip tool
│   ├── bottomtext/            # Minimal desktop text overlay
│   ├── windowinfo/            # Active window title & class badge
│   ├── scheduling/            # High-priority nice -6 scheduler
│   └── services/              # Backend singletons for enhancements
│
├── wallpaper/                 # Live video wallpaper engine
│   ├── Wallpaper.qml          # Hardware-accelerated video renderer
│   ├── Wallpapers.qml         # Wallpaper management singleton
│   └── WallpaperSettings.qml  # Nexus wallpaper configuration page
│
├── selector/                  # 3D interactive wallpaper browser
│   ├── CustomWallpaper/       # Standalone 3D coverflow quickshell app
│   └── launch-selector.sh     # Selector execution wrapper
│
└── extensions/                # Multi-shell extension slot
    └── (plug in features from other desktop shells here)
```

---

## 3. How to Rebrand the Shell to a New Name

When you decide on your permanent shell name (e.g. `Cosmos`, `Aura`, `Nebula`), run:

```bash
rebrand-shell "YourNewName"
```

The script automatically:
1. Updates `shell-branding.json` with the new display name and CLI identifier.
2. Updates `manifest.json`.
3. Creates new executable launchers `~/.local/bin/<your-new-name>` and `~/.local/bin/<your-new-name>-shell`.
4. Creates the corresponding configuration symlink `~/.config/quickshell/<your-new-name>`.
5. Updates desktop UI titles seamlessly.

---

## 4. Adding Features from Other Shells in the Future

The shell's modular architecture makes adding features from other shells seamless:

1. **Place Component**: Add the QML component or folder into `modules/` (or `features/extensions/`).
2. **Expose Service**: If the feature requires backend state/IPC, place its singleton in `services/`.
3. **Register in `manifest.json`**:
   ```json
   {
     "id": "my_new_feature",
     "module": "modules/my_new_feature",
     "service": "services/MyService.qml",
     "description": "Imported feature from external shell"
   }
   ```
4. **Mount in `shell.qml`**: Add `<ComponentName> {}` to `shell.qml`.

Because feature enhancements are decoupled from base modules, updating the base shell will never overwrite your custom enhancements.

---

## 5. Update Streams

The system accommodates independent update streams:
- **System**: CachyOS / Arch Linux kernel and system packages (`pacman`).
- **Base Upstream**: Base shell upstream changes.
- **Modular Enhancements**: Custom additions and optimizations.
- **Extensions**: Custom user plugins and scripts.
