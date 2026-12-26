pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Caelestia
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.State
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.bar.popouts as BarPopouts
import "../../../utils/toggleRows.js" as ToggleRows

StyledRect {
    id: root

    required property ScreenState screenState
    required property BarPopouts.Wrapper popouts

    readonly property var quickToggles: {
        const seenIds = new Set();

        const base = Config.utilities.quickToggles.values.filter(item => {
            if (!item.enabled || seenIds.has(item.id))
                return false;

            // TODO: hide wallpaper playing toggle if wallpaper is live

            if (item.id === "vpn")
                return GlobalConfig.utilities.vpn.selectedProvider.length > 0;

            seenIds.add(item.id);
            return true;
        });

        if (!seenIds.has("notch")) {
            base.push({ id: "notch", enabled: true });
        }
        if (!seenIds.has("screenShader")) {
            base.push({ id: "screenShader", enabled: true });
        }
        return base;
    }
    readonly property int columns: Math.max(1, Config.utilities.cards.toggleColumns)
    readonly property var rows: ToggleRows.pack(quickToggles, columns)

    implicitHeight: layout.implicitHeight + Tokens.padding.extraLargeIncreased

    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surfaceContainer

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        StyledText {
            text: Tr.tr("Quick toggles")
            font: Tokens.font.body.medium
        }

        Repeater {
            model: root.rows

            QuickToggleRow {
                required property var modelData

                model: modelData
            }
        }
    }

    component QuickToggleRow: ButtonRow {
        property alias model: repeater.model

        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        Repeater {
            id: repeater

            delegate: DelegateChooser {
                role: "id"

                DelegateChoice {
                    roleValue: "wifi"
                    delegate: Toggle {
                        icon: Nmcli.activeEthernet ? "cable" : (Nmcli.wifiEnabled ? "wifi" : "wifi_off")
                        checked: !!Nmcli.activeEthernet || Nmcli.wifiEnabled
                        optimistic: !Nmcli.activeEthernet
                        onClicked: {
                            if (Nmcli.activeEthernet) {
                                root.screenState.utilities = false;
                                root.popouts.detach("network");
                            } else {
                                Nmcli.toggleWifi();
                            }
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "bluetooth"
                    delegate: Toggle {
                        icon: "bluetooth"
                        checked: Bluetooth.defaultAdapter?.enabled ?? false
                        onClicked: {
                            const adapter = Bluetooth.defaultAdapter;
                            if (adapter)
                                adapter.enabled = !adapter.enabled;
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "mic"
                    delegate: Toggle {
                        icon: "mic"
                        checked: !Audio.sourceMuted
                        onClicked: {
                            const audio = Audio.source?.audio;
                            if (audio)
                                audio.muted = !audio.muted;
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "screenshot"
                    delegate: Toggle {
                        icon: "screenshot_monitor"
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        isToggle: false
                        onClicked: {
                            root.screenState.utilities = false;
                            ShellState.screenshotRequested(false);
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "timer"
                    delegate: Toggle {
                        icon: "timer"
                        // Not a switch: pressing it opens the panel the clocks are set in, and it stays lit while
                        // that panel is open or either of them has something to show.
                        checked: CountdownTimer.active || Stopwatch.active || (root.screenState.sidebar && (root.screenState.notifPopoutTabKey === "timer" || root.screenState.timerPane))
                        optimistic: false
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        onClicked: {
                            if (root.screenState.sidebar && (root.screenState.notifPopoutTabKey === "timer" || root.screenState.timerPane)) {
                                root.screenState.sidebar = false;
                            } else {
                                root.screenState.notifPopoutTabKey = "timer";
                                root.screenState.sidebar = true;
                            }
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "notepad"
                    delegate: Toggle {
                        icon: "edit_note"
                        checked: root.screenState.sidebar && root.screenState.notifPopoutTabKey === "notes"
                        optimistic: false
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        onClicked: {
                            if (root.screenState.sidebar && root.screenState.notifPopoutTabKey === "notes") {
                                root.screenState.sidebar = false;
                            } else {
                                root.screenState.notifPopoutTabKey = "notes";
                                root.screenState.sidebar = true;
                            }
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "todo"
                    delegate: Toggle {
                        icon: "checklist"
                        checked: root.screenState.sidebar && root.screenState.notifPopoutTabKey === "todo"
                        optimistic: false
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        onClicked: {
                            if (root.screenState.sidebar && root.screenState.notifPopoutTabKey === "todo") {
                                root.screenState.sidebar = false;
                            } else {
                                root.screenState.notifPopoutTabKey = "todo";
                                root.screenState.sidebar = true;
                            }
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "aichat"
                    delegate: Toggle {
                        icon: "forum"
                        checked: root.screenState.sidebar && root.screenState.notifPopoutTabKey === "aiChat"
                        optimistic: false
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        onClicked: {
                            if (root.screenState.sidebar && root.screenState.notifPopoutTabKey === "aiChat") {
                                root.screenState.sidebar = false;
                            } else {
                                root.screenState.notifPopoutTabKey = "aiChat";
                                root.screenState.sidebar = true;
                            }
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "ocr"
                    delegate: Toggle {
                        icon: "document_scanner"
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        isToggle: false
                        onClicked: {
                            root.screenState.utilities = false;
                            Quickshell.execDetached(["bash", Quickshell.shellPath("assets/ocr.sh")]);
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "lens"
                    delegate: Toggle {
                        icon: "center_focus_strong"
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        isToggle: false
                        onClicked: {
                            root.screenState.utilities = false;
                            const extra = GlobalConfig.general.apps.browser ?? [];
                            Quickshell.execDetached(["bash", Quickshell.shellPath("assets/lens.sh"), ...extra]);
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "screenShader"
                    delegate: Toggle {
                        icon: ScreenShaders.presetIcon()
                        checked: ScreenShaders.preset !== "normal"
                        optimistic: false
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        onClicked: {
                            ScreenShaders.cyclePreset();
                            Toaster.toast(qsTr("Screen Shader"), ScreenShaders.presetLabel(), ScreenShaders.presetIcon(), Toast.Info);
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "settings"
                    delegate: Toggle {
                        icon: "settings"
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        isToggle: false
                        onClicked: {
                            root.screenState.utilities = false;
                            WindowFactory.create();
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "gameMode"
                    delegate: Toggle {
                        icon: "gamepad"
                        // NOTE(fork): game mode is the fork's persistent GameMode service, not upstream's
                        // RuntimeState.gameMode, so that it survives restarts as it did before
                        checked: GameMode.enabled
                        onClicked: GameMode.enabled = !GameMode.enabled
                    }
                }
                DelegateChoice {
                    roleValue: "wallpaperPlaying"
                    delegate: Toggle {
                        icon: "smart_display"
                        checked: PersistentState.wallpaperPlaying
                        onClicked: PersistentState.wallpaperPlaying = !PersistentState.wallpaperPlaying
                    }
                }
                DelegateChoice {
                    roleValue: "dnd"
                    delegate: Toggle {
                        icon: "notifications_off"
                        checked: PersistentState.doNotDisturb
                        onClicked: PersistentState.doNotDisturb = !PersistentState.doNotDisturb
                    }
                }
                DelegateChoice {
                    roleValue: "vpn"
                    delegate: Toggle {
                        icon: "vpn_key"
                        checked: VPN.connected && VPN.status.state !== "needs-auth" && VPN.status.state !== "error"
                        enabled: !VPN.connecting && !VPN.disconnecting
                        isToggle: VPN.status.state !== "needs-auth" && VPN.status.state !== "error"
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        onClicked: VPN.toggle()
                    }
                }
                DelegateChoice {
                    roleValue: "notch"
                    delegate: Toggle {
                        icon: "queue_music"
                        checked: NotchIsland.expandedMode
                        onClicked: NotchIsland.toggleExpanded()
                    }
                }
                DelegateChoice {
                    roleValue: "notchSettings"
                    delegate: Toggle {
                        icon: "tune"
                        inactiveOnColour: Colours.palette.m3onSurfaceVariant
                        isToggle: false
                        onClicked: {
                            root.screenState.utilities = false;
                            WindowFactory.create(null, {
                                startPage: "notch"
                            });
                        }
                    }
                }
            }
        }
    }

    component Toggle: IconButton {
        required property var modelData

        fillWeight: ToggleRows.spanOf(modelData, root.columns)
        inactiveColour: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)
        fillWidth: true
        isToggle: true
        isRound: true
        shapeMorph: true
    }
}
