import QtQuick
import Quickshell
import qs.services

Scope {
    id: root

    Variants {
        model: Screens.screens

        TaskManagerWindow {
            required property ShellScreen modelData

            screen: modelData
        }
    }
}
