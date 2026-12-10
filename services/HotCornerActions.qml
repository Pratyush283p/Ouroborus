pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.utils

Singleton {
    id: root

    // Extended hot corner actions beyond C++ HotCornerAction (none, overview, sidebar)
    property string topLeft: ""
    property string topRight: ""
    property string bottomLeft: ""
    property string bottomRight: "utilities"

    readonly property var options: [
        { id: "none", label: qsTr("Nothing"), icon: "block", nativeIndex: 0 },
        { id: "overview", label: qsTr("Overview"), icon: "grid_view", nativeIndex: 1 },
        { id: "sidebar", label: qsTr("Sidebar"), icon: "dock_to_right", nativeIndex: 2 },
        { id: "utilities", label: qsTr("Utilities"), icon: "construction", nativeIndex: 0 },
        { id: "dashboard", label: qsTr("Dashboard"), icon: "dashboard", nativeIndex: 0 },
        { id: "launcher", label: qsTr("Launcher"), icon: "apps", nativeIndex: 0 }
    ]

    function save(): void {
        storage.setText(JSON.stringify({
            topLeft: root.topLeft,
            topRight: root.topRight,
            bottomLeft: root.bottomLeft,
            bottomRight: root.bottomRight
        }));
    }

    function actionFor(top: bool, left: bool): string {
        const key = top ? (left ? "topLeft" : "topRight") : (left ? "bottomLeft" : "bottomRight");
        const ext = root[key];
        if (ext && ext !== "")
            return ext;
        const nativeVal = top ? (left ? Config.hotCorners.topLeft : Config.hotCorners.topRight) : (left ? Config.hotCorners.bottomLeft : Config.hotCorners.bottomRight);
        if (nativeVal === HotCornerAction.Overview)
            return "overview";
        if (nativeVal === HotCornerAction.Sidebar)
            return "sidebar";
        return "none";
    }

    function indexFor(top: bool, left: bool): int {
        const act = actionFor(top, left);
        const idx = options.findIndex(o => o.id === act);
        return idx >= 0 ? idx : 0;
    }

    function setCorner(cornerKey: string, actionId: string): void {
        root[cornerKey] = actionId;
        const opt = options.find(o => o.id === actionId);
        if (opt)
            GlobalConfig.hotCorners[cornerKey] = opt.nativeIndex;
        root.save();
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.config}/hot_corners_ext.json`
        onLoaded: {
            try {
                const d = JSON.parse(text());
                for (const k of ["topLeft", "topRight", "bottomLeft", "bottomRight"]) {
                    if (typeof d[k] === "string")
                        root[k] = d[k];
                }
            } catch (e) {}
        }
    }
}
