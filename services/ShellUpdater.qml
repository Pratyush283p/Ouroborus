pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils

// Drives the Updates page: manages unified personal shell releases and integrates CachyOS package updates.
Singleton {
    id: root

    // =========================================================================
    // SHELL RELEASE SETTINGS (Placeholder for user's own custom shell releases)
    // Edit these variables or rename them to your custom shell name/repo:
    // =========================================================================
    property string shellReleaseName: (ShellBranding.enabled && ShellBranding.displayName) ? ShellBranding.displayName : "Ouroborus"
    property string shellReleaseRepo: "https://github.com/Pratyush283p/ouroborus-shell.git"
    property string shellReleaseBranch: GlobalConfig.services.updateBranch || "main"

    readonly property string repoPath: GlobalConfig.services.repoPath || `${Paths.home}/.local/share/caelestia-shell`
    readonly property string branch: shellReleaseBranch
    readonly property string script: Quickshell.shellPath("scripts/shell-update.sh")

    // "idle" | "checking" | "installing" | "done" | "error"
    property string state: "idle"
    property string errorText: ""
    property string currentStep: ""
    property string head: ""
    property string localBranch: ""
    property string currentDate: ""
    property string latestDate: ""
    property bool dirty: false

    property list<string> dirtyFiles: []
    property list<string> riskFiles: []
    property bool stashSafe: true
    property int behind: 0
    property list<string> commits: []
    property list<string> log: []
    property list<string> warnings: []
    property bool checked: false

    // Backward-compatibility properties
    property int personalBehind: 0
    property bool personalSelected: true
    property int upstreamBehind: 0
    property string upstreamHead: ""
    property list<string> upstreamCommits: []
    property bool upstreamSelected: true
    property int enhancementsBehind: 0
    property string enhancementsHead: ""
    property list<string> enhancementsCommits: []
    property bool enhancementsSelected: false
    property int systemCount: 0
    property list<string> systemPkgs: []
    property bool systemSelected: false

    // Branches available on origin, offered by the Update page's branch picker
    property list<string> branches: []
    property bool branchesLoading: false

    readonly property bool busy: state === "checking" || state === "installing"

    function reset(): void {
        errorText = "";
        commits = [];
        log = [];
        warnings = [];
    }

    // Launch CachyOS Update interactive tool in Foot terminal
    function openCachyUpdate(): void {
        Quickshell.execDetached(["foot", "-T", "CachyOS Update", "cachy-update"]);
    }

    // Unified installer for shell updates
    function install(mode: string): void {
        if (busy)
            return;

        reset();
        state = "installing";
        currentStep = "";
        installProc.command = ["bash", script, "install-selected", "shell", mode || "no"];
        installProc.running = true;
    }

    function installSelected(mode: string): void {
        install(mode);
    }

    function check(): void {
        if (busy)
            return;

        reset();
        state = "checking";
        checkProc.found = [];
        checkProc.dirtyFound = [];
        checkProc.riskFound = [];
        root.stashSafe = true;
        checkProc.command = ["bash", script, "check-all"];
        checkProc.running = true;
    }

    // Refresh the list of branches offered by the Update page's picker
    function fetchBranches(): void {
        if (branchesProc.running)
            return;

        branchesLoading = true;
        branchesProc.found = [];
        branchesProc.command = ["bash", script, "branches", repoPath];
        branchesProc.running = true;
    }

    // Restart the shell
    function restart(): void {
        Quickshell.execDetached(["caelestia", "shell", "-r"]);
    }

    // Unload the shell
    function kill(): void {
        Quickshell.execDetached(["caelestia", "shell", "-k"]);
    }

    // Unload the shell, start it again and open Nexus back on `page`
    function restartAndReopen(page: string): void {
        Quickshell.execDetached([
            "sh",
            "-c",
            `caelestia shell -k && sleep 1 && caelestia shell -d && { i=0; while [ "$i" -lt 30 ]; do caelestia shell nexus openPage ${page} >/dev/null 2>&1 && break; i=$((i + 1)); sleep 0.5; done; }`
        ]);
    }

    Process {
        id: checkProc

        property var found: []
        property var dirtyFound: []
        property var riskFound: []

        stdout: SplitParser {
            onRead: line => {
                const i = line.indexOf(":");
                const key = line.slice(0, i);
                const value = line.slice(i + 1);

                if (key === "SHELL_NAME") {
                    if (value && !ShellBranding.enabled)
                        root.shellReleaseName = value;
                } else if (key === "BEHIND")
                    root.behind = parseInt(value) || 0;
                else if (key === "HEAD")
                    root.head = value;
                else if (key === "BRANCH")
                    root.localBranch = value;
                else if (key === "CURRENT")
                    root.currentDate = value;
                else if (key === "LATEST")
                    root.latestDate = value;
                else if (key === "DIRTY")
                    root.dirty = value === "1";
                else if (key === "STASHSAFE")
                    root.stashSafe = value === "1";
                else if (key === "LOG")
                    checkProc.found.push(value);
                else if (key === "DIRTYFILE")
                    checkProc.dirtyFound.push(value);
                else if (key === "RISKFILE")
                    checkProc.riskFound.push(value);
                else if (key === "ERROR")
                    root.errorText = value;
            }
        }

        onExited: (code, status) => {
            if (code !== 0) {
                root.state = "error";
                if (!root.errorText)
                    root.errorText = Tr.tr("The check failed. Is the repository path right?");
                return;
            }
            root.commits = checkProc.found;
            root.dirtyFiles = checkProc.dirtyFound;
            root.riskFiles = checkProc.riskFound;
            root.checked = true;
            root.state = "idle";
        }
    }

    Process {
        id: branchesProc

        property var found: []

        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("BRANCH:"))
                    branchesProc.found.push(line.slice(7));
            }
        }

        onExited: (code, status) => {
            root.branches = branchesProc.found;
            root.branchesLoading = false;
        }
    }

    Process {
        id: installProc

        stdout: SplitParser {
            onRead: line => {
                const i = line.indexOf(":");
                const key = line.slice(0, i);
                const value = line.slice(i + 1);
                if (key === "STEP")
                    root.currentStep = value;
                else if (key === "LOG")
                    root.log = [...root.log, value].slice(-12);
                else if (key === "WARN")
                    root.warnings = [...root.warnings, value];
                else if (key === "ERROR")
                    root.errorText = value;
                else if (line === "DONE")
                    root.currentStep = "done";
            }
        }

        onExited: (code, status) => {
            if (code === 0 && root.currentStep === "done") {
                root.state = "done";
                restartTimer.start();
            } else {
                root.state = "error";
                if (!root.errorText)
                    root.errorText = Tr.tr("The update did not finish.");
            }
        }
    }

    Timer {
        id: restartTimer

        interval: 2500
        onTriggered: root.restart()
    }
}
