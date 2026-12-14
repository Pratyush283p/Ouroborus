pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services
import qs.modules.nexus

Singleton {
    id: root

    function create(parent: Item, props: var): void {
        nexusComp.createObject(parent ?? dummy, props);
    }

    function openNamedPage(page: string): void {
        create(null, {
            startPage: page === "bluetooth" ? "network" : page,
            networkMode: page === "bluetooth" ? "bt" : "wifi"
        });
    }

    function openWallpaperSettings(): void {
        const win = nexusComp.createObject(dummy);
        if (win && win.nexus) {
            win.nexus.nState.currentPageIdx = 0;
            win.nexus.nState.openSubPage(4);
        }
    }

    function openNotchSettings(): void {
        const panelsIdx = PageRegistry.indexOfKey("panels");
        openPage(panelsIdx, 11);
    }

    function openPage(pageIdx: int, subPageIdx: var): void {
        const win = nexusComp.createObject(dummy);
        if (win && win.nexus) {
            win.nexus.nState.currentPageIdx = pageIdx;
            if (subPageIdx !== undefined && subPageIdx >= 0) {
                win.nexus.nState.openSubPage(subPageIdx);
            }
        }
    }

    QtObject {
        id: dummy
    }

    Component {
        id: nexusComp

        FloatingWindow {
            id: win

            readonly property alias nexus: nexus

            // Key of the settings page to open on (see PageRegistry), e.g. "updates"; empty for the default page
            property string startPage
            property string networkMode: "wifi"

            color: "transparent"
            surfaceFormat.opaque: false

            onVisibleChanged: {
                if (!visible) {
                    destroy();
                    if (typeof gc === "function")
                        Qt.callLater(gc);
                }
            }

            implicitWidth: nexus.implicitWidth
            implicitHeight: nexus.implicitHeight

            minimumSize.width: contentItem.Tokens.sizes.nexus.minWidth
            minimumSize.height: contentItem.Tokens.sizes.nexus.minHeight

            contentItem.Config.screen: screen.name
            contentItem.Tokens.screen: screen.name

            title: Tr.tr("Nexus — %1").arg(PageRegistry.pages[nexus.nState.currentPageIdx].label)

            Component.onCompleted: {
                if (startPage) {
                    if (startPage === "notch") {
                        nexus.nState.currentPageIdx = PageRegistry.indexOfKey("panels");
                        Qt.callLater(() => nexus.nState.openSubPage(11));
                    } else {
                        nexus.nState.currentPageIdx = Math.max(0, PageRegistry.indexOfKey(startPage));
                    }
                }
            }

            ClipRect {
                anchors.fill: parent
                radius: Tokens.rounding.extraLarge
                color: Colours.tPalette.m3surface

                Nexus {
                    id: nexus

                    anchors.fill: parent
                    nState.screen: win.screen
                    nState.isWindow: true
                    nState.networkMode: win.networkMode
                    onClose: win.destroy()
                }
            }
        }
    }
}
