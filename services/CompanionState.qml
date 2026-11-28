pragma Singleton

import QtQuick
import Quickshell
import qs.services

/**
 * CompanionState.qml - Global singleton managing Ouroborus Companion (Ava) lifecycle.
 * Ensures zero-resource footprint when inactive by driving lazy loaders.
 */
Singleton {
    id: root

    property bool active: false
    property string visualMode: "orb" // "orb" or "avatar"
    property string currentMood: "attentive"
    property string currentExpression: "neutral"
    property string companionName: "Ava"

    property int loyalty: 85
    property int affection: 72
    property int energy: 90
    property int stress: 15

    function toggle() {
        active = !active;
        if (active) {
            NotchIsland.companionListening = true;
        } else {
            NotchIsland.companionListening = false;
            NotchIsland.companionSpeaking = false;
            NotchIsland.companionThinking = false;
        }
    }

    function open() {
        active = true;
        NotchIsland.companionListening = true;
    }

    function close() {
        active = false;
        NotchIsland.companionListening = false;
        NotchIsland.companionSpeaking = false;
        NotchIsland.companionThinking = false;
    }
}
