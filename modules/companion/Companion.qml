import QtQuick
import Quickshell
import qs.services

/**
 * Companion.qml - Entry point for Ouroborus Companion AI (Ava).
 * Loaded in shell.qml. Unloads completely when inactive for 0.0% idle resource overhead.
 */
Scope {
    id: root

    Loader {
        active: CompanionState.active
        asynchronous: true
        sourceComponent: CompanionHud {}
    }
}
