pragma Singleton

import Quickshell
import Caelestia.Config

// The sidebar's tabs, in the order its tab bar shows them. The notification dock is always the
// first tab; the others are on unless turned off in the settings
// (see modules/notifpopout/Content.qml)
Singleton {
    id: root

    readonly property var keys: {
        const tabs = ["notifications", "network"];
        const s = (typeof GlobalConfig !== "undefined" && GlobalConfig.sidebar) ? GlobalConfig.sidebar : (typeof Config !== "undefined" ? Config.sidebar : null);
        if (s?.music ?? true)
            tabs.push("music");
        if (s?.todo ?? true)
            tabs.push("todo");
        if (s?.notes ?? true)
            tabs.push("notes");
        tabs.push("timer");
        if (s?.aiChat ?? false)
            tabs.push("aiChat");
        return tabs;
    }

    function indexOf(key: string): int {
        return root.keys.indexOf(key);
    }

    function isEnabled(key: string): bool {
        return root.indexOf(key) !== -1;
    }
}
