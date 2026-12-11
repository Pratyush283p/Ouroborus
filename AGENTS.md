# Ouroborus Shell

Wayland desktop shell for Hyprland built on Quickshell (Qt 6 QML), Material 3 theming, and `skwd-wall-v2` wallpaper integration. Live runtime files sync from this repo to `~/.local/share/caelestia-shell/`.

## Build, Lint & Test Commands
- **Run / Reload shell:** `ouroborus restart` (or `ouroborus start` / `ouroborus stop`)
- **Rebuild `skwd-wall-v2`:** `~/.local/bin/update-skwd-wall` (applies `scripts/skwd-wall/skwd-custom.patch`)
- **QML lint:** `/usr/lib/qt6/bin/qmllint -I ~/.local/lib/qt6/qml <file.qml>`
- **Lint ratchet:** `python3 scripts/qml-lint-ratchet.py`
- **Health / Logs:** `ouroborus doctor` and `ouroborus logs -f`

## Core Directory Map
- **Feature entry points:** `FILE_MAP.md`
- `shell.qml` — Root Quickshell entrypoint
- `bin/` — `ouroborus` CLI utility
- `components/` — Shared QML controls, shapes, and animations
- `daemons/` — Idle, shortcut, and background monitors
- `modules/` — UI modules (`bar/`, `launcher/`, `nexus/`, `notch/`, `background/`, `sidebar/`)
- `services/` — Global QML singletons (`UpdateChecker.qml`, `ShellUpdater.qml`, `Wallpapers.qml`, etc.)
- `scripts/` — Update engines (`shell_update_engine.py`, `skwd-wall/`) and system helpers
- `utils/` — JS/QML utility helpers and catalogs

## Code Style & Constraints
- Keep QML/Python/Bash changes minimal, single-purpose, and lint-clean (`qmllint`).
- Preserve existing comments/docstrings and `PROTECTED_FILES` in `scripts/shell_update_engine.py`.
- **Never** stage or push `scripts/companion/*` (in-development AI files) to Git.

## Mandatory Handoff Protocol
- **Session Start:** Always read `HANDOFF.md` and run `git status -s` + `git diff --stat` before making changes.
- **Session End / Tool Switch:** When asked to hand off or before ending a session, overwrite `HANDOFF.md` with the current state. Never append history; keep it strictly under 40 lines with zero code snippets (use `file:line` references only).
