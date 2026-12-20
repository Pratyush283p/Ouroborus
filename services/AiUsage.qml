pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property bool enabled: false
    property var providers: []
    property date lastChecked: new Date(0)
    property bool failed: false
    readonly property bool refreshing: reader.running

    property bool cacheReady: false
    property bool refreshPending: false
    property bool forcePending: false
    property double lastAttempt: 0
    property var providerOrder: []

    function setEnabled(value: bool): void {
        root.enabled = value;
        storage.setText(value ? "enabled\n" : "disabled\n");
    }

    function refresh(force: bool): void {
        if (!root.enabled || reader.running)
            return;
        if (!root.cacheReady) {
            root.refreshPending = true;
            root.forcePending = root.forcePending || force;
            return;
        }
        if (!force && Date.now() - root.lastAttempt < 300000)
            return;
        root.lastAttempt = Date.now();
        root.failed = false;
        reader.running = true;
    }

    function finishCacheLoad(): void {
        root.cacheReady = true;
        if (root.refreshPending) {
            const force = root.forcePending;
            root.refreshPending = false;
            root.forcePending = false;
            root.refresh(force);
        }
    }

    function receive(message: var): void {
        if (Array.isArray(message.providers)) {
            root.providerOrder = message.providers;
            root.providers = root.providers.filter(provider => root.providerOrder.includes(provider.provider));
        } else if (message.result) {
            let result = message.result;
            const previous = root.providers.find(provider => provider.provider === result.provider);
            if (result.status === "unavailable" && previous?.groups.length)
                result = Object.assign({}, previous, { status: "stale" });

            const next = root.providers.filter(provider => provider.provider !== result.provider);
            if (result.status !== "no_limits")
                next.push(result);
            root.providers = next.sort((a, b) => root.providerOrder.indexOf(a.provider) - root.providerOrder.indexOf(b.provider));
        } else if (message.done) {
            root.lastChecked = new Date();
            cache.setText(JSON.stringify({ version: 2, checked: root.lastChecked.getTime(), providers: root.providers }));
        }
    }

    FileView {
        id: storage

        path: Paths.config + "/dashboard-ai-usage"
        printErrors: false
        onLoaded: root.enabled = text().trim() === "enabled"
    }

    FileView {
        id: cache

        path: Paths.cache + "/dashboard-ai-usage.json"
        printErrors: false
        atomicWrites: true
        onLoaded: {
            try {
                const saved = JSON.parse(text());
                if (saved.version === 2 && Array.isArray(saved.providers) && Number.isFinite(saved.checked)) {
                    root.providers = saved.providers;
                    root.lastChecked = new Date(saved.checked);
                    root.lastAttempt = saved.checked;
                }
            } catch (err) {
                // The cache is disposable; the next fetch will replace it.
            }
            root.finishCacheLoad();
        }
        onLoadFailed: root.finishCacheLoad()
    }

    Process {
        id: reader

        command: ["python3", Quickshell.shellPath("scripts/ai-usage.py"), "--stream"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.receive(JSON.parse(line));
                } catch (err) {
                    root.failed = true;
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                root.failed = true;
        }
    }
}
