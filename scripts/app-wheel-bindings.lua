-- Keep the normal Tab and middle-click actions in applications.
hl.bind("SUPER + SHIFT + Tab", hl.dsp.global("caelestia:dockWheel"), { description = "Open app wheel" })
hl.bind("SUPER + mouse:274", hl.dsp.global("caelestia:dockWheel"), { description = "Open app wheel" })

hl.layer_rule({ match = { namespace = "^caelestia-dock$" }, no_anim = true })
-- The tree slides from its Layout edge inside the overlay.
hl.layer_rule({ match = { namespace = "^caelestia-app-trie$" }, no_anim = true })

-- Temporary direct access while the launcher is being replaced.
hl.bind("SUPER + SHIFT + W", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/skwd-wall-v2"), { description = "Open wallpaper selector" })
