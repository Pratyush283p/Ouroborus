# Ouroborus file map

For current work and verification, start with [HANDOFF.md](HANDOFF.md).

| Area | Start here |
| --- | --- |
| Shell startup and windows | `shell.qml`, `bin/ouroborus`, `modules/drawers/` |
| Bar and status icons | `modules/bar/components/`, `modules/bar/popouts/` |
| Dashboard AI usage | `modules/dashboard/AiUsageTab.qml`, `services/AiUsage.qml`, `scripts/ai-usage.py`, `modules/nexus/pages/panels/DashboardPanel.qml` |
| Task Manager and process control | `modules/taskmanager/`, `modules/launcher/services/Actions.qml`, `modules/launcher/TrieStage.qml`, `scripts/caelestia-process-monitor.py` |
| Notifications and sidebar | `modules/notifpopout/Content.qml`, `modules/sidebar/Content.qml`, `services/SidebarTabs.qml` |
| Settings navigation and search | `modules/nexus/Nexus.qml`, `modules/nexus/WindowFactory.qml`, `modules/nexus/PageRegistry.qml`, `modules/nexus/SettingsIndex.qml` |
| Settings controls and dropdowns | `modules/nexus/common/`, `components/controls/` |
| Wi-Fi, Ethernet, and Bluetooth | `services/Nmcli.qml`, `modules/bar/components/StatusIcons.qml`, `modules/bar/components/HStatusIcons.qml`, `modules/bar/popouts/Wrapper.qml`, `modules/nexus/pages/NetworkPage.qml`, `modules/nexus/pages/network/` |
| Wallpapers, crop, and Skwd widgets | `services/Wallpapers.qml`, `modules/nexus/pages/wallandstyle/`, `scripts/skwd-apply-wallpaper.py`, `scripts/skwd-wall/` |
| Wallpaper colors | `services/Colours.qml`, `scripts/sync-external-themes.py` |
| Cybercenter & Stashd | `modules/launcher/services/Actions.qml`, `scripts/cybercenter-ouroborus-theme.patch`, `scripts/cybercenter-ai-usage.py`, `services/Colours.qml` |
| Hyprland shortcuts, gestures, and workspaces | `services/Hypr.qml`, `services/Keybinds.qml`, `daemons/Shortcuts.qml` |
| Lock screen and suspend | `modules/lock/Lock.qml`, `modules/lock/LockSurface.qml`, `daemons/IdleMonitors.qml`, `shell.qml`, `bin/ouroborus` |
| Tiled and floating window mode | `modules/nexus/pages/LayoutPage.qml`, `services/WindowLayout.qml` |
| App tree and launcher commands | `modules/launcher/Wrapper.qml`, `modules/launcher/LauncherTrie.qml`, `modules/launcher/AppTrie.js`, `modules/launcher/TrieStage.qml`, `modules/launcher/services/Apps.qml`, `modules/launcher/services/Actions.qml`, `modules/launcher/services/Calculator.qml`, `services/LauncherPlacement.qml` |
| Pinned app wheel | `modules/dock/Dock.qml`, `services/DockState.qml`, `scripts/app-wheel-bindings.lua`, `modules/nexus/pages/LayoutPage.qml` |
| Desktop widgets | `services/DesktopWidgetLayouts.qml`, `utils/WidgetCatalog.qml`, `modules/background/DesktopWidgets.qml`, `modules/background/widgets/` |
| Floating desktop lyrics | `modules/background/widgets/FloatingLyrics.qml`, `modules/background/widgets/LyricsCard.qml`, `modules/dashboard/media/LyricsClock.qml` |
| Skwd Deck, Fan, Carousel, and depth-widget bridge | `scripts/skwd-wall/skwd-picker-presentations.patch`, `scripts/skwd-wall/skwd-live-widget-layout.patch`, `scripts/skwd-wall/skwd-random-drawing.patch`, `scripts/skwd-apply-wallpaper.py`, `scripts/app-wheel-bindings.lua` |
| Screenshots | `modules/areapicker/`, `daemons/Shortcuts.qml` |
| CPU and thermal cards | `services/Sensors.qml`, `services/WidgetData.qml`, `modules/background/widgets/ThermalCard.qml`, `modules/dashboard/performance/` |
| Installer and shell updates | `install.sh`, `scripts/shell_update_engine.py` |
