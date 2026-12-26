pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.filedialog
import qs.services

Item {
    id: root

    required property ScreenState screenState
    required property ShellScreen screen
    required property FileDialog facePicker

    readonly property var dashboardTabs: {
        const allTabs = [
            {
                key: "dashboard",
                component: dashComponent,
                iconName: "dashboard",
                text: Tr.tr("Dashboard"),
                enabled: Config.dashboard.showDashboard
            },
            {
                key: "media",
                component: mediaComponent,
                iconName: "queue_music",
                text: Tr.tr("Media"),
                enabled: Config.dashboard.showMedia
            },
            {
                key: "performance",
                component: performanceComponent,
                iconName: "speed",
                text: Tr.tr("Performance"),
                enabled: Config.dashboard.showPerformance
            },
            {
                key: "weather",
                component: weatherComponent,
                iconName: "cloud",
                text: Tr.tr("Weather"),
                enabled: Config.dashboard.showWeather
            },
            {
                key: "usage",
                component: usageComponent,
                iconName: "water_drop",
                text: Tr.tr("AI usage"),
                enabled: AiUsage.enabled
            }
        ];
        return allTabs.filter(tab => tab.enabled);
    }

    property bool tabsPrewarmed: false
    property bool slideSettled: true
    readonly property real nonAnimWidth: dashboardTabs.length > 0 ? view.implicitWidth + viewWrapper.anchors.margins * 2 : 0
    readonly property real nonAnimHeight: dashboardTabs.length > 0 ? tabs.implicitHeight + tabs.anchors.topMargin + view.implicitHeight + viewWrapper.anchors.margins * 2 : 0

    implicitWidth: nonAnimWidth
    implicitHeight: nonAnimHeight

    // Prewarm non-current tabs asynchronously shortly after opening so sliding
    // between tabs never destroys/recreates them mid-animation (all tabs are
    // still torn down and GC'd when the dashboard closes).
    Timer {
        interval: 120
        running: true
        onTriggered: root.tabsPrewarmed = true
    }

    // Hold off heavy tab animations (Media visualiser, drifting shapes, lyrics
    // clock) until the horizontal slide finishes so the transition stays smooth.
    Timer {
        id: slideSettleTimer

        interval: 280
        onTriggered: root.slideSettled = true
    }

    Tabs {
        id: tabs

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: CUtils.clamp(anchors.margins - Config.border.thickness, 0, anchors.margins)
        anchors.margins: Tokens.padding.large

        nonAnimWidth: root.nonAnimWidth - anchors.margins * 2
        screenState: root.screenState
        tabs: root.dashboardTabs
    }

    ClipRect {
        id: viewWrapper

        anchors.top: tabs.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large

        radius: Tokens.rounding.large
        color: "transparent"

        Flickable {
            id: view

            readonly property int currentIndex: Math.min(root.screenState.dashboardTab, repeater.count - 1)
            readonly property Item currentItem: {
                CUtils.dependency(repeater.count); // Trigger update on count change
                return repeater.itemAt(currentIndex);
            }

            anchors.fill: parent

            flickableDirection: Flickable.HorizontalFlick

            implicitWidth: currentItem?.implicitWidth ?? 0
            implicitHeight: currentItem?.implicitHeight ?? 0

            contentX: currentItem?.x ?? 0
            contentWidth: row.implicitWidth
            contentHeight: row.implicitHeight

            onCurrentIndexChanged: {
                root.slideSettled = false;
                slideSettleTimer.restart();
            }

            onContentXChanged: {
                if (!moving || !currentItem)
                    return;

                const x = contentX - currentItem.x;
                if (x > currentItem.implicitWidth / 2)
                    root.screenState.dashboardTab = Math.min(root.screenState.dashboardTab + 1, tabs.count - 1);
                else if (x < -currentItem.implicitWidth / 2)
                    root.screenState.dashboardTab = Math.max(root.screenState.dashboardTab - 1, 0);
            }

            onDragEnded: {
                if (!currentItem)
                    return;

                const x = contentX - currentItem.x;
                if (x > currentItem.implicitWidth / 10)
                    root.screenState.dashboardTab = Math.min(root.screenState.dashboardTab + 1, tabs.count - 1);
                else if (x < -currentItem.implicitWidth / 10)
                    root.screenState.dashboardTab = Math.max(root.screenState.dashboardTab - 1, 0);
                else
                    contentX = Qt.binding(() => currentItem?.x ?? 0);
            }

            RowLayout {
                id: row

                Repeater {
                    id: repeater

                    model: ScriptModel {
                        values: root.dashboardTabs
                    }

                    onCountChanged: {
                        if (root.screenState.dashboardTab >= count)
                            root.screenState.dashboardTab = Math.max(0, count - 1);
                    }

                    delegate: Loader {
                        id: paneLoader

                        required property int index
                        required property var modelData
                        readonly property bool isCurrent: index === view.currentIndex
                        property real cachedWidth: modelData.key === "media" ? Tokens.sizes.dashboard.mediaTabWidth : (modelData.key === "weather" ? 960 : 0)

                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: active ? -1 : cachedWidth

                        active: isCurrent || root.tabsPrewarmed
                        asynchronous: !isCurrent
                        sourceComponent: modelData.component

                        onLoaded: {
                            if (item && item.implicitWidth > 0)
                                cachedWidth = item.implicitWidth;
                        }
                    }
                }
            }

            Component {
                id: dashComponent

                Dash {
                    screenState: root.screenState
                    facePicker: root.facePicker
                }
            }

            Component {
                id: mediaComponent

                Media {
                    screenState: root.screenState
                    tabActive: root.screenState.dashboard && root.slideSettled && root.dashboardTabs[view.currentIndex]?.key === "media"
                }
            }

            Component {
                id: performanceComponent

                Performance {
                    screen: root.screen
                    tabActive: root.screenState.dashboard && root.dashboardTabs[view.currentIndex]?.key === "performance"
                }
            }

            Component {
                id: weatherComponent

                WeatherTab {
                    isCurrent: root.screenState.dashboard && root.dashboardTabs[view.currentIndex]?.key === "weather"
                }
            }

            Component {
                id: usageComponent

                AiUsageTab {
                    selected: root.screenState.dashboard && root.dashboardTabs[view.currentIndex]?.key === "usage"
                    screenWidth: root.screen.width
                    screenHeight: root.screen.height
                }
            }

            Behavior on contentX {
                Anim {}
            }
        }
    }

    Behavior on implicitWidth {
        Anim {}
    }

    Behavior on implicitHeight {
        Anim {}
    }
}
