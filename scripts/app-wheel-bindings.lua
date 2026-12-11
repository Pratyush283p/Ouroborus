-- Keep the normal Tab and middle-click actions in applications.
hl.bind("SUPER + SHIFT + Tab", hl.dsp.global("caelestia:dockWheel"), { description = "Open app wheel" })
hl.bind("SUPER + mouse:274", hl.dsp.global("caelestia:dockWheel"), { description = "Open app wheel" })

hl.layer_rule({ match = { namespace = "^caelestia-dock$" }, no_anim = true })
