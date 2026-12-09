pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.utils

// Polls GitHub for new commits on upstream & integrated repositories and
// toasts once when a commit lands that wasn't there on the previous check.
Singleton {
    id: root

    readonly property var trackedRepos: [
        { id: "caelestia", name: "Caelestia Shell", repo: "caelestia-dots/shell", branch: "main", updater: "" },
        { id: "skwd-wall", name: "skwd-wall", repo: "liixini/skwd-wall", branch: "main", updater: "skwd" },
        { id: "anserin", name: "Anserin", repo: "lukpednoi/Anserin", branch: "main", updater: "" },
        { id: "wallestile", name: "Wallestile (3D Wallpaper Store)", repo: "coderPriyanshu007/Wallestile", branch: "main", updater: "" },
        { id: "caelestia-aw", name: "caelestia-aw", repo: "AdiAmbassador/caelestia-aw", branch: "main", updater: "" },
        { id: "live-wallpapers", name: "Live Wallpapers Integration", repo: "SunnydeuS/Caelestia-Live-Wallpapers-Integration", branch: "main", updater: "" }
    ]

    // Title of the "new commit" toast; the toast list recognises it to open the Updates page when it is clicked
    readonly property string toastTitle: Tr.tr("Update available")

    property var seenShas: ({})
    property var repoStates: ({})
    property bool loaded: false
    property int pendingCount: 0
    readonly property bool checkPending: pendingCount > 0

    function statusFor(repoId: string): var {
        return repoStates[repoId] ?? { sha: "", message: "", date: "", hasUpdate: false, error: "" };
    }

    function setRepoState(repoId: string, stateObj: var): void {
        const next = Object.assign({}, repoStates);
        next[repoId] = stateObj;
        repoStates = next;
    }

    function markSeen(repoId: string): void {
        const st = statusFor(repoId);
        const full = st.fullSha || st.sha;
        if (!full)
            return;
        const nextSeen = Object.assign({}, seenShas);
        nextSeen[repoId] = full;
        seenShas = nextSeen;
        setRepoState(repoId, Object.assign({}, st, { hasUpdate: false }));
        shaSaveTimer.restart();
    }

    function openRepo(repoSlug: string): void {
        Quickshell.execDetached(["xdg-open", `https://github.com/${repoSlug}/commits`]);
    }

    function runSkwdUpdate(): void {
        markSeen("skwd-wall");
        Quickshell.execDetached(["foot", "-e", "bash", "-lc", `${Paths.home}/.local/bin/update-skwd-wall; echo ""; read -rp "Press Enter to close..."`]);
    }

    function check(): void {
        if (checkPending)
            return;
        for (let i = 0; i < trackedRepos.length; i++)
            checkOne(trackedRepos[i]);
    }

    function checkOne(entry: var): void {
        pendingCount += 1;
        const url = `https://api.github.com/repos/${entry.repo}/commits/${entry.branch}`;
        const headers = {
            "User-Agent": `ouroborus-shell/${CUtils.version} (+https://github.com/${entry.repo})`,
            "Accept": "application/vnd.github+json"
        };

        Requests.get(url, text => {
            pendingCount = Math.max(0, pendingCount - 1);

            let json;
            try {
                json = JSON.parse(text);
            } catch (error) {
                setRepoState(entry.id, Object.assign({}, statusFor(entry.id), { error: "Parse error" }));
                console.warn(lc, `Unable to parse GitHub response for ${entry.repo}: ${error}`);
                return;
            }

            const sha = json.sha;
            if (!sha) {
                setRepoState(entry.id, Object.assign({}, statusFor(entry.id), { error: json.message ?? "No commit data" }));
                return;
            }

            const summary = json.commit?.message?.split("\n")[0] ?? "";
            const date = json.commit?.committer?.date ?? json.commit?.author?.date ?? "";
            const prev = seenShas[entry.id] ?? "";
            const isNew = root.loaded && prev !== "" && sha !== prev;

            if (isNew && GlobalConfig.utilities.toasts.repoUpdateAvailable) {
                const what = summary ? Tr.tr("New commit on %1: %2").arg(entry.name).arg(summary) : Tr.tr("New commit on %1").arg(entry.name);
                Toaster.toast(root.toastTitle, `${what}\n${Tr.tr("Click to open Settings > Updates")}`, "update", Toast.Info, 10000);
            }

            if (prev === "") {
                const nextSeen = Object.assign({}, seenShas);
                nextSeen[entry.id] = sha;
                seenShas = nextSeen;
                shaSaveTimer.restart();
            }

            setRepoState(entry.id, {
                sha: sha.slice(0, 7),
                fullSha: sha,
                message: summary,
                date: date,
                hasUpdate: prev !== "" && sha !== prev,
                error: ""
            });
        }, error => {
            pendingCount = Math.max(0, pendingCount - 1);
            setRepoState(entry.id, Object.assign({}, statusFor(entry.id), { error: String(error) }));
            console.warn(lc, `GitHub check failed for ${entry.repo}: ${error}`);
        }, headers);
    }

    Timer {
        interval: 30 * 60 * 1000 // 30 minutes
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.check()
    }

    Timer {
        id: shaSaveTimer

        interval: 1000
        onTriggered: {
            if (root.loaded)
                shaStorage.setText(JSON.stringify(root.seenShas, null, 2));
        }
    }

    FileView {
        id: shaStorage

        printErrors: false
        path: `${Paths.cache}/update-checker-shas.json`
        onLoaded: {
            try {
                const parsed = JSON.parse(text().trim() || "{}");
                root.seenShas = (parsed && typeof parsed === "object") ? parsed : ({});
            } catch (e) {
                root.seenShas = ({});
            }
            root.loaded = true;
        }
        onLoadFailed: err => {
            root.loaded = true;
            if (err === FileViewError.FileNotFound)
                Qt.callLater(() => setText("{}"));
            else
                console.warn(lc, `Unable to load cached commit shas: ${err}`);
        }
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.services.updatechecker"
        defaultLogLevel: LoggingCategory.Info
    }
}
