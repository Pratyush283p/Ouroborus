pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Blobs
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus

Item {
    id: root

    readonly property NexusState nState: NexusState {
        id: nState

        onClose: root.close()
    }
    property color blobColour: Colours.tPalette.m3surfaceContainerLow

    readonly property real paneInset: Tokens.padding.medium

    signal close

    implicitWidth: Math.round(implicitHeight * Tokens.sizes.nexus.ratio)
    implicitHeight: Math.round(nState.screen.height * Tokens.sizes.nexus.heightMult)

    Behavior on blobColour {
        CAnim {}
    }

    TapHandler {
        onTapped: root.focus = true
    }

    BlobGroup {
        id: blobGroup

        smoothing: root.Tokens.rounding.medium
        color: root.blobColour
    }

    BlobInvertedRect {
        anchors.fill: parent
        group: blobGroup
        opacity: root.blobColour.a
        radius: Tokens.rounding.large

        borderLeft: navPane.width + navPane.anchors.margins * 2
        borderRight: root.paneInset
        borderTop: root.paneInset
        borderBottom: root.paneInset
    }

    IconButton {
        id: windowBtn

        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Tokens.padding.large
        z: 2
        visible: !root.isGargantua || !pages.currentItem?.currentItem?.sideDrawerOpen

        icon: nState.isWindow ? "close" : "pip"
        type: IconButton.Tonal
        isRound: true
        label.fill: 0
        inactiveColour: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 1)
        inactiveOnColour: hovered && nState.isWindow ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant

        onClicked: {
            if (!nState.isWindow)
                WindowFactory.create();
            root.close();
        }

        label.scale: pressed ? 0.8 : 1
        label.renderType: Text.QtRendering

        Behavior on label.scale {
            Anim {}
        }
    }

    readonly property real normalNavWidth: Math.min(Tokens.sizes.nexus.maxNavWidth, Math.round(root.width / 3))
    readonly property real collapsedNavWidth: 64
    readonly property bool isGargantua: nState.currentPageIdx === PageRegistry.indexOfKey("network")
    readonly property bool shouldMinimizeNav: isGargantua || nState.navCollapsed

    NavPane {
        id: navPane

        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: Tokens.padding.large

        nState: nState
        width: (!root.shouldMinimizeNav || navHover.hovered) ? root.normalNavWidth : root.collapsedNavWidth

        Behavior on width {
            Anim {
                type: Anim.DefaultSpatial
            }
        }

        HoverHandler {
            id: navHover
        }
    }

    Pages {
        id: pages

        anchors.left: navPane.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.isGargantua ? navPane.anchors.margins : navPane.anchors.margins + anchors.margins
        anchors.margins: root.isGargantua ? root.paneInset : Tokens.padding.extraLarge

        nState: nState
    }
}
