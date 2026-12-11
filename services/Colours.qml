pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Images
import qs.services
import qs.utils

Singleton {
    id: root

    property bool showPreview
    property string scheme
    property string flavour
    property string variant
    readonly property bool light: showPreview ? previewLight : currentLight
    property bool currentLight
    property bool previewLight
    readonly property M3Palette palette: showPreview ? preview : current
    readonly property M3TPalette tPalette: M3TPalette {}
    readonly property M3Palette current: M3Palette {}
    readonly property M3Palette preview: M3Palette {}
    readonly property Transparency transparency: Transparency {}
    readonly property alias wallLuminance: analyser.luminance

    property bool cooldownPending
    property real lastBaseTransparency

    function getLuminance(c: color): real {
        if (c.r == 0 && c.g == 0 && c.b == 0)
            return 0;
        return Math.sqrt(0.299 * (c.r ** 2) + 0.587 * (c.g ** 2) + 0.114 * (c.b ** 2));
    }

    function alterColour(c: color, a: real, layer: int): color {
        const luminance = getLuminance(c);

        const offset = (!light || layer == 1 ? 1 : -layer / 2) * (light ? 0.2 : 0.3) * (1 - transparency.base) * (1 + wallLuminance * (light ? (layer == 1 ? 3 : 1) : 2.5));
        if (luminance <= 0) {
            const v = Math.max(0, Math.min(1, offset));
            return Qt.rgba(v, v, v, a);
        }
        const scale = (luminance + offset) / luminance;
        const r = Math.max(0, Math.min(1, c.r * scale));
        const g = Math.max(0, Math.min(1, c.g * scale));
        const b = Math.max(0, Math.min(1, c.b * scale));

        return Qt.rgba(r, g, b, a);
    }

    function layer(c: color, layer: var): color {
        if (!transparency.enabled)
            return c;

        return layer === 0 ? Qt.alpha(c, transparency.base) : alterColour(c, transparency.layers, layer ?? 1);
    }

    function on(c: color): color {
        if (c.hslLightness < 0.5)
            return Qt.hsla(c.hslHue, c.hslSaturation, 0.9, 1);
        return Qt.hsla(c.hslHue, c.hslSaturation, 0.1, 1);
    }

    function load(data: string, isPreview: bool): void {
        let scheme;
        try {
            scheme = JSON.parse(data);
        } catch (e) {
            return;
        }
        if (!scheme || !scheme.colours)
            return;

        const colours = isPreview ? preview : current;

        if (!isPreview) {
            root.scheme = scheme.name;
            flavour = scheme.flavour;
            variant = scheme.variant ?? "";
            currentLight = scheme.mode === "light";
        } else {
            previewLight = scheme.mode === "light";
        }

        for (const [name, colour] of Object.entries(scheme.colours)) {
            const propName = name.startsWith("term") ? name : `m3${name}`;
            if (colours.hasOwnProperty(propName))
                colours[propName] = `#${colour}`;
        }
    }

    function reloadSkwdColors(): void {
        skwdColorsFile.reload();
    }

    function loadSkwdColors(rawText: string): void {
        if (root.scheme !== "dynamic")
            return;
        let skwd;
        try {
            skwd = JSON.parse(rawText);
        } catch (e) {
            return;
        }
        const strip = c => String(c || "").replace(/^#/, "");
        if (!skwd.primary || !skwd.surface)
            return;
        const mixHex = (a, b, t) => {
            const p = h => [parseInt(h.slice(0, 2), 16) || 0, parseInt(h.slice(2, 4), 16) || 0, parseInt(h.slice(4, 6), 16) || 0];
            const [r1, g1, b1] = p(a);
            const [r2, g2, b2] = p(b);
            const h2 = n => Math.max(0, Math.min(255, Math.round(n))).toString(16).padStart(2, "0");
            return h2(r1 + (r2 - r1) * t) + h2(g1 + (g2 - g1) * t) + h2(b1 + (b2 - b1) * t);
        };
        const luma = hex => {
            const h = strip(hex).padEnd(6, "0");
            const r = parseInt(h.slice(0, 2), 16) || 0;
            const g = parseInt(h.slice(2, 4), 16) || 0;
            const b = parseInt(h.slice(4, 6), 16) || 0;
            return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
        };
        let pri = strip(skwd.primary);
        let ter = strip(skwd.tertiary || pri);
        let bg = strip(skwd.background || skwd.surface);
        let surf = strip(skwd.surface);
        let sc = strip(skwd.surfaceContainer || mixHex(surf, "ffffff", 0.05));
        let fg = strip(skwd.surfaceText || "e8e0e2");
        let out = strip(skwd.outline || "9e8e8c");
        let surfVar = strip(skwd.surfaceVariant || mixHex(surf, fg, 0.12));
        let onPri = strip(skwd.primaryText || bg);

        // Enforce dark surfaces in dark mode (and light surfaces in light mode) even if skwd-colors.json flips polarity
        if (!root.light && luma(surf) > 0.45) {
            if (luma(pri) < 0.32)
                pri = mixHex(pri, "ffffff", 0.38);
            if (luma(ter) < 0.32)
                ter = mixHex(ter, "ffffff", 0.38);
            surf = mixHex("111114", pri, 0.07);
            bg = surf;
            sc = mixHex("1a191e", pri, 0.10);
            fg = "ede7ea";
            out = mixHex("9a9298", pri, 0.15);
            surfVar = mixHex("28242a", pri, 0.14);
            onPri = "1b1113";
        } else if (root.light && luma(surf) < 0.45) {
            if (luma(pri) > 0.68)
                pri = mixHex(pri, "000000", 0.35);
            if (luma(ter) > 0.68)
                ter = mixHex(ter, "000000", 0.35);
            surf = mixHex("f7f5f8", pri, 0.05);
            bg = surf;
            sc = mixHex("efecf2", pri, 0.08);
            fg = "1b191d";
            out = mixHex("6e676f", pri, 0.12);
            surfVar = mixHex("e4dfe7", pri, 0.10);
            onPri = "ffffff";
        }
        const sec = mixHex(pri, ter, 0.52);
        const mapped = {
            name: "dynamic",
            flavour: "default",
            mode: root.light ? "light" : "dark",
            variant: "content",
            colours: {
                background: bg,
                onBackground: fg,
                surface: surf,
                surfaceDim: surf,
                surfaceBright: mixHex(surf, fg, 0.16),
                surfaceContainerLowest: mixHex(surf, "000000", 0.25),
                surfaceContainerLow: mixHex(surf, fg, 0.03),
                surfaceContainer: sc,
                surfaceContainerHigh: mixHex(sc, fg, 0.06),
                surfaceContainerHighest: mixHex(sc, fg, 0.11),
                surfaceVariant: surfVar,
                onSurface: fg,
                onSurfaceVariant: out,
                outline: out,
                outlineVariant: surfVar,
                inverseSurface: fg,
                inverseOnSurface: surf,
                surfaceTint: pri,
                primary: pri,
                primaryDim: mixHex(pri, surf, 0.15),
                onPrimary: onPri,
                primaryContainer: mixHex(surf, pri, 0.26),
                onPrimaryContainer: pri,
                inversePrimary: mixHex(pri, surf, 0.45),
                primaryFixed: pri,
                primaryFixedDim: mixHex(pri, surf, 0.18),
                onPrimaryFixed: onPri,
                onPrimaryFixedVariant: mixHex(pri, surf, 0.55),
                secondary: sec,
                secondaryDim: mixHex(sec, surf, 0.15),
                onSecondary: onPri,
                secondaryContainer: mixHex(surf, sec, 0.24),
                onSecondaryContainer: sec,
                secondaryFixed: sec,
                secondaryFixedDim: mixHex(sec, surf, 0.18),
                onSecondaryFixed: onPri,
                onSecondaryFixedVariant: mixHex(sec, surf, 0.55),
                tertiary: ter,
                tertiaryDim: mixHex(ter, surf, 0.15),
                onTertiary: onPri,
                tertiaryContainer: mixHex(surf, ter, 0.24),
                onTertiaryContainer: ter,
                tertiaryFixed: ter,
                tertiaryFixedDim: mixHex(ter, surf, 0.18),
                onTertiaryFixed: onPri,
                onTertiaryFixedVariant: mixHex(ter, surf, 0.55)
            }
        };
        const mappedJson = JSON.stringify(mapped);
        load(mappedJson, false);
        if (pri) {
            if (Hypr.usingLua) {
                Hypr.extras.batchMessage([
                    `eval hl.config({ general = { ["col.active_border"] = "0xe6${pri}", ["col.inactive_border"] = "0x66${surfVar}" } })`
                ]);
            } else {
                Hypr.extras.batchMessage([
                    `keyword general:col.active_border 0xe6${pri}`,
                    `keyword general:col.inactive_border 0x66${surfVar}`
                ]);
            }
            const seq = `\x1b]10;#${fg}\x07\x1b]11;#${bg}\x07\x1b]12;#${pri}\x07`
                + `\x1b]4;0;#${bg}\x07\x1b]4;1;#${pri}\x07\x1b]4;2;#${ter}\x07\x1b]4;3;#${ter}\x07`
                + `\x1b]4;4;#${pri}\x07\x1b]4;5;#${pri}\x07\x1b]4;6;#${ter}\x07\x1b]4;7;#${fg}\x07`
                + `\x1b]4;8;#${out}\x07\x1b]4;12;#${pri}\x07\x1b]4;15;#${fg}\x07`
                + `\x1b]4;16;#${pri}\x07\x1b]4;17;#${sec}\x07\x1b]4;18;#${ter}\x07`;
            seqFile.setText(seq);
            Quickshell.execDetached([
                "python3", "-c",
                "import json, re, sys\nsp, lp, sj, pri, sv, bg, sf, fg, ter = sys.argv[1:10]\ntry:\n cur = json.load(open(sp))\n new = json.loads(sj)['colours']\n if cur.get('name') == 'dynamic' and any(cur['colours'].get(k) != v for k, v in new.items()):\n  cur['colours'].update(new)\n  open(sp, 'w').write(json.dumps(cur))\nexcept Exception: pass\ntry:\n t = open(lp).read()\n for k, v in (('primary', pri), ('surfaceVariant', sv), ('background', bg), ('surface', sf), ('onSurface', fg), ('tertiary', ter)):\n  t = re.sub(rf'({k}\\s*=\\s*\")[0-9a-fA-F]+(\")', rf'\\g<1>{v}\\2', t)\n open(lp, 'w').write(t)\nexcept Exception: pass",
                `${Paths.state}/scheme.json`,
                `${Paths.config}/hypr/scheme/current.lua`,
                mappedJson,
                pri,
                surfVar,
                bg,
                surf,
                fg,
                ter
            ]);
        }
    }

    FileView {
        id: seqFile
        path: `${Paths.state}/sequences.txt`
        printErrors: false
    }

    function setMode(mode: string): void {
        Quickshell.execDetached(["caelestia", "scheme", "set", "--notify", "-m", mode]);
    }

    function reloadHyprRules(): void {
        let rule, trEnabled;
        if (Hypr.usingLua) {
            rule = `eval hl.layer_rule({ match = { namespace = "caelestia-drawers" }, %1 = %2 })`;
            trEnabled = transparency.enabled;
        } else {
            rule = "keyword layerrule %1 %2, match:namespace caelestia-drawers";
            trEnabled = transparency.enabled ? 1 : 0;
        }
        Hypr.extras.batchMessage([rule.arg("blur").arg(trEnabled), rule.arg("ignore_alpha").arg(Math.max(0, transparency.base - 0.03))]);
    }

    function requestReloadHyprRules(): void {
        if (cooldownTimer.running) {
            root.cooldownPending = true;
        } else {
            root.reloadHyprRules();
            cooldownTimer.restart();
        }
    }

    Component.onCompleted: root.requestReloadHyprRules()

    Connections {
        function onConfigReloaded(): void {
            root.reloadHyprRules();
        }

        target: Hypr
    }

    FileView {
        path: `${Paths.state}/scheme.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            root.load(text(), false);
            if (root.scheme === "dynamic")
                skwdColorsFile.reload();
        }
    }

    FileView {
        id: skwdColorsFile
        path: `${Quickshell.env("XDG_CACHE_HOME") || Paths.home + "/.cache"}/skwd-wall-v2/skwd-colors.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.loadSkwdColors(text())
    }

    ImageAnalyser {
        id: analyser

        source: Wallpapers.current
    }

    Timer {
        id: cooldownTimer

        interval: 30
        onTriggered: {
            if (root.cooldownPending) {
                root.cooldownPending = false;
                root.reloadHyprRules();
                restart();
            }
        }
    }

    Timer {
        id: cAnimCompleteTimer

        interval: Tokens.anim.durations.expressiveSlowEffects
        onTriggered: root.requestReloadHyprRules()
    }

    component Transparency: QtObject {
        readonly property bool enabled: Tokens.transparency.enabled
        readonly property real base: Math.max(0, Math.min(1, Tokens.transparency.base - (root.light ? 0.1 : 0)))
        readonly property real layers: Math.max(0, Math.min(1, Tokens.transparency.layers))

        onEnabledChanged: {
            if (enabled)
                root.requestReloadHyprRules();
            else
                cAnimCompleteTimer.start();
        }
        onBaseChanged: {
            if (root.lastBaseTransparency > base)
                root.requestReloadHyprRules();
            else
                cAnimCompleteTimer.start();
            root.lastBaseTransparency = base;
        }
    }

    component M3TPalette: QtObject {
        readonly property color m3primary_paletteKeyColor: root.layer(root.palette.m3primary_paletteKeyColor)
        readonly property color m3secondary_paletteKeyColor: root.layer(root.palette.m3secondary_paletteKeyColor)
        readonly property color m3tertiary_paletteKeyColor: root.layer(root.palette.m3tertiary_paletteKeyColor)
        readonly property color m3neutral_paletteKeyColor: root.layer(root.palette.m3neutral_paletteKeyColor)
        readonly property color m3neutral_variant_paletteKeyColor: root.layer(root.palette.m3neutral_variant_paletteKeyColor)
        readonly property color m3background: root.layer(root.palette.m3background, 0)
        readonly property color m3onBackground: root.layer(root.palette.m3onBackground)
        readonly property color m3surface: root.layer(root.palette.m3surface, 0)
        readonly property color m3surfaceDim: root.layer(root.palette.m3surfaceDim, 0)
        readonly property color m3surfaceBright: root.layer(root.palette.m3surfaceBright, 0)
        readonly property color m3surfaceContainerLowest: root.layer(root.palette.m3surfaceContainerLowest)
        readonly property color m3surfaceContainerLow: root.layer(root.palette.m3surfaceContainerLow)
        readonly property color m3surfaceContainer: root.layer(root.palette.m3surfaceContainer)
        readonly property color m3surfaceContainerHigh: root.layer(root.palette.m3surfaceContainerHigh)
        readonly property color m3surfaceContainerHighest: root.layer(root.palette.m3surfaceContainerHighest)
        readonly property color m3onSurface: root.layer(root.palette.m3onSurface)
        readonly property color m3surfaceVariant: root.layer(root.palette.m3surfaceVariant, 0)
        readonly property color m3onSurfaceVariant: root.layer(root.palette.m3onSurfaceVariant)
        readonly property color m3inverseSurface: root.layer(root.palette.m3inverseSurface, 0)
        readonly property color m3inverseOnSurface: root.layer(root.palette.m3inverseOnSurface)
        readonly property color m3outline: root.layer(root.palette.m3outline)
        readonly property color m3outlineVariant: root.layer(root.palette.m3outlineVariant)
        readonly property color m3shadow: root.layer(root.palette.m3shadow)
        readonly property color m3scrim: root.layer(root.palette.m3scrim)
        readonly property color m3surfaceTint: root.layer(root.palette.m3surfaceTint)
        readonly property color m3primary: root.layer(root.palette.m3primary)
        readonly property color m3onPrimary: root.layer(root.palette.m3onPrimary)
        readonly property color m3primaryContainer: root.layer(root.palette.m3primaryContainer)
        readonly property color m3onPrimaryContainer: root.layer(root.palette.m3onPrimaryContainer)
        readonly property color m3inversePrimary: root.layer(root.palette.m3inversePrimary)
        readonly property color m3secondary: root.layer(root.palette.m3secondary)
        readonly property color m3onSecondary: root.layer(root.palette.m3onSecondary)
        readonly property color m3secondaryContainer: root.layer(root.palette.m3secondaryContainer)
        readonly property color m3onSecondaryContainer: root.layer(root.palette.m3onSecondaryContainer)
        readonly property color m3tertiary: root.layer(root.palette.m3tertiary)
        readonly property color m3onTertiary: root.layer(root.palette.m3onTertiary)
        readonly property color m3tertiaryContainer: root.layer(root.palette.m3tertiaryContainer)
        readonly property color m3onTertiaryContainer: root.layer(root.palette.m3onTertiaryContainer)
        readonly property color m3error: root.layer(root.palette.m3error)
        readonly property color m3onError: root.layer(root.palette.m3onError)
        readonly property color m3errorContainer: root.layer(root.palette.m3errorContainer)
        readonly property color m3onErrorContainer: root.layer(root.palette.m3onErrorContainer)
        readonly property color m3success: root.layer(root.palette.m3success)
        readonly property color m3onSuccess: root.layer(root.palette.m3onSuccess)
        readonly property color m3successContainer: root.layer(root.palette.m3successContainer)
        readonly property color m3onSuccessContainer: root.layer(root.palette.m3onSuccessContainer)
        readonly property color m3primaryFixed: root.layer(root.palette.m3primaryFixed)
        readonly property color m3primaryFixedDim: root.layer(root.palette.m3primaryFixedDim)
        readonly property color m3onPrimaryFixed: root.layer(root.palette.m3onPrimaryFixed)
        readonly property color m3onPrimaryFixedVariant: root.layer(root.palette.m3onPrimaryFixedVariant)
        readonly property color m3secondaryFixed: root.layer(root.palette.m3secondaryFixed)
        readonly property color m3secondaryFixedDim: root.layer(root.palette.m3secondaryFixedDim)
        readonly property color m3onSecondaryFixed: root.layer(root.palette.m3onSecondaryFixed)
        readonly property color m3onSecondaryFixedVariant: root.layer(root.palette.m3onSecondaryFixedVariant)
        readonly property color m3tertiaryFixed: root.layer(root.palette.m3tertiaryFixed)
        readonly property color m3tertiaryFixedDim: root.layer(root.palette.m3tertiaryFixedDim)
        readonly property color m3onTertiaryFixed: root.layer(root.palette.m3onTertiaryFixed)
        readonly property color m3onTertiaryFixedVariant: root.layer(root.palette.m3onTertiaryFixedVariant)
    }

    component M3Palette: QtObject {
        property color m3primary_paletteKeyColor: "#a8627b"
        property color m3secondary_paletteKeyColor: "#8e6f78"
        property color m3tertiary_paletteKeyColor: "#986e4c"
        property color m3neutral_paletteKeyColor: "#807477"
        property color m3neutral_variant_paletteKeyColor: "#837377"
        property color m3background: "#191114"
        property color m3onBackground: "#efdfe2"
        property color m3surface: "#191114"
        property color m3surfaceDim: "#191114"
        property color m3surfaceBright: "#403739"
        property color m3surfaceContainerLowest: "#130c0e"
        property color m3surfaceContainerLow: "#22191c"
        property color m3surfaceContainer: "#261d20"
        property color m3surfaceContainerHigh: "#31282a"
        property color m3surfaceContainerHighest: "#3c3235"
        property color m3onSurface: "#efdfe2"
        property color m3surfaceVariant: "#514347"
        property color m3onSurfaceVariant: "#d5c2c6"
        property color m3inverseSurface: "#efdfe2"
        property color m3inverseOnSurface: "#372e30"
        property color m3outline: "#9e8c91"
        property color m3outlineVariant: "#514347"
        property color m3shadow: "#000000"
        property color m3scrim: "#000000"
        property color m3surfaceTint: "#ffb0ca"
        property color m3primary: "#ffb0ca"
        property color m3onPrimary: "#541d34"
        property color m3primaryContainer: "#6f334a"
        property color m3onPrimaryContainer: "#ffd9e3"
        property color m3inversePrimary: "#8b4a62"
        property color m3secondary: "#e2bdc7"
        property color m3onSecondary: "#422932"
        property color m3secondaryContainer: "#5a3f48"
        property color m3onSecondaryContainer: "#ffd9e3"
        property color m3tertiary: "#f0bc95"
        property color m3onTertiary: "#48290c"
        property color m3tertiaryContainer: "#b58763"
        property color m3onTertiaryContainer: "#000000"
        property color m3error: "#ffb4ab"
        property color m3onError: "#690005"
        property color m3errorContainer: "#93000a"
        property color m3onErrorContainer: "#ffdad6"
        property color m3success: "#B5CCBA"
        property color m3onSuccess: "#213528"
        property color m3successContainer: "#374B3E"
        property color m3onSuccessContainer: "#D1E9D6"
        property color m3primaryFixed: "#ffd9e3"
        property color m3primaryFixedDim: "#ffb0ca"
        property color m3onPrimaryFixed: "#39071f"
        property color m3onPrimaryFixedVariant: "#6f334a"
        property color m3secondaryFixed: "#ffd9e3"
        property color m3secondaryFixedDim: "#e2bdc7"
        property color m3onSecondaryFixed: "#2b151d"
        property color m3onSecondaryFixedVariant: "#5a3f48"
        property color m3tertiaryFixed: "#ffdcc3"
        property color m3tertiaryFixedDim: "#f0bc95"
        property color m3onTertiaryFixed: "#2f1500"
        property color m3onTertiaryFixedVariant: "#623f21"
        property color term0: "#353434"
        property color term1: "#ff4c8a"
        property color term2: "#ffbbb7"
        property color term3: "#ffdedf"
        property color term4: "#b3a2d5"
        property color term5: "#e98fb0"
        property color term6: "#ffba93"
        property color term7: "#eed1d2"
        property color term8: "#b39e9e"
        property color term9: "#ff80a3"
        property color term10: "#ffd3d0"
        property color term11: "#fff1f0"
        property color term12: "#dcbc93"
        property color term13: "#f9a8c2"
        property color term14: "#ffd1c0"
        property color term15: "#ffffff"
    }
}
