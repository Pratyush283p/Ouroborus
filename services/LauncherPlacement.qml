pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    readonly property var positions: ["left-top", "left-center", "left-bottom", "right-top", "right-center", "right-bottom"]
    property string position: "left-center"
    readonly property bool fromRight: position.startsWith("right-")
    readonly property string heightSlot: position.split("-")[1]

    function setPosition(value: string): void {
        if (positions.includes(value) && value !== position) {
            position = value;
            storage.setText(position);
        }
    }

    FileView {
        id: storage

        path: Paths.config + "/launcher-placement"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const value = text().trim();
            if (root.positions.includes(value))
                root.position = value;
        }
    }
}
