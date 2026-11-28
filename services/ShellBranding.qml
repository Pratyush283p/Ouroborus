pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils

Singleton {
    id: root

    property bool enabled: false
    property string displayName: "Caelestia"
    property string cliName: ""
    property string logo: ""
    property string cliError: ""
    property string cliStatus: ""

    readonly property string scriptPath: Quickshell.shellPath("assets/manage-branding.sh")
    readonly property string configPath: `${Paths.config}/shell-branding.json`

    FileView {
        id: brandingFile
        path: root.configPath
        watchChanges: true
        printErrors: false

        onLoaded: {
            try {
                const data = JSON.parse(text().trim());
                root.enabled = !!data.enabled;
                root.displayName = data.displayName || "Caelestia";
                root.cliName = data.cliName || "";
                root.logo = data.logo || "";
                if (root.enabled) {
                    if (root.logo) GlobalConfig.general.logo = root.logo;
                    if (root.cliName) {
                        applyProc.command = [root.scriptPath, "apply", root.cliName, ""];
                        applyProc.running = true;
                    }
                }
            } catch (e) {
                root.enabled = false;
                root.displayName = "Caelestia";
                root.cliName = "";
                root.logo = "";
            }
        }

        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound) {
                root.save();
            }
        }
    }

    function save() {
        const data = {
            enabled: root.enabled,
            displayName: root.displayName || "Caelestia",
            cliName: root.cliName || "",
            logo: root.logo || ""
        };
        brandingFile.setText(JSON.stringify(data, null, 4));
    }

    function setEnabled(val) {
        const oldCli = root.cliName;
        root.enabled = !!val;
        if (!root.enabled) {
            root.displayName = "Caelestia";
            root.logo = "";
            root.cliName = "";
            root.cliError = "";
            root.cliStatus = "";
            restoreLogoProc.command = [root.scriptPath, "restore-logo"];
            restoreLogoProc.running = true;
            if (oldCli) {
                removeProc.command = [root.scriptPath, "remove", oldCli];
                removeProc.running = true;
            }
            save();
            Toaster.toast(Tr.tr("Custom branding disabled"), Tr.tr("Restored default Caelestia identity & stock black hole logo"), "refresh", Toast.Info);
        } else {
            save();
            if (root.cliName) {
                applyProc.command = [root.scriptPath, "apply", root.cliName, ""];
                applyProc.running = true;
            }
            if (root.logo) {
                applyLogoProc.command = [root.scriptPath, "apply-logo", root.logo];
                applyLogoProc.running = true;
            }
            Toaster.toast(Tr.tr("Custom branding enabled"), Tr.tr("Using '%1'").arg(root.displayName || "Caelestia"), "palette", Toast.Success);
        }
    }

    function setDisplayName(name) {
        root.displayName = name.trim() || "Caelestia";
        save();
    }

    function validateCli(name) {
        const trimmed = (name || "").trim().toLowerCase();
        if (!trimmed) {
            root.cliError = "";
            root.cliStatus = "";
            return;
        }
        root.cliStatus = "checking";
        valProc.command = [root.scriptPath, "validate", trimmed, root.cliName];
        valProc.running = true;
    }

    function setCliName(name) {
        const trimmed = (name || "").trim().toLowerCase();
        const oldCli = root.cliName;
        if (!trimmed) {
            root.cliName = "";
            root.cliError = "";
            root.cliStatus = "";
            save();
            if (oldCli) {
                removeProc.command = [root.scriptPath, "remove", oldCli];
                removeProc.running = true;
            }
            return;
        }

        root.cliName = trimmed;
        save();
        if (root.enabled) {
            applyProc.command = [root.scriptPath, "apply", trimmed, oldCli];
            applyProc.running = true;
        }
    }

    function setCustomLogo(sourcePath) {
        if (!sourcePath) return;
        const clean = sourcePath.replace(/^file:\/\//, "");
        root.logo = clean;
        applyLogoProc.command = [root.scriptPath, "apply-logo", clean];
        applyLogoProc.running = true;
        save();
    }

    function resetLogo() {
        root.logo = "";
        restoreLogoProc.command = [root.scriptPath, "restore-logo"];
        restoreLogoProc.running = true;
        save();
    }

    Process {
        id: valProc
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                if (out.startsWith("VALID:")) {
                    root.cliError = "";
                    root.cliStatus = "valid";
                } else if (out.startsWith("ERROR:")) {
                    root.cliError = out.slice(6);
                    root.cliStatus = "error";
                } else {
                    root.cliError = "";
                    root.cliStatus = "";
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim()) {
                    root.cliError = text.trim();
                    root.cliStatus = "error";
                }
            }
        }
    }

    Process {
        id: applyProc
    }

    Process {
        id: removeProc
    }

    Process {
        id: applyLogoProc
    }

    Process {
        id: restoreLogoProc
    }
}
