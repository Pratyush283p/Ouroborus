pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    readonly property var today: Weather.forecast && Weather.forecast.length > 0 ? Weather.forecast[0] : null
    readonly property var forecastList: Weather.forecast ?? []

    function sceneCondition(code: var): string {
        if (code === undefined || code === null)
            return "clear";
        const c = Number(code);
        if (c === 0) return "clear";
        if (c === 1 || c === 2) return "cloudy";
        if (c === 3) return "overcast";
        if (c === 45 || c === 48) return "mist";
        if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return "rain";
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "snow";
        if (c >= 95) return "storm";
        return "clear";
    }

    implicitWidth: 840
    implicitHeight: 520

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.medium

        // Top Living Weather Landscape (Anserin WeatherScene)
        StyledRect {
            id: landscapeContainer
            Layout.fillWidth: true
            Layout.preferredHeight: 330

            radius: Tokens.rounding.extraLarge
            color: Colours.tPalette.m3surfaceContainer
            clip: true

            WeatherScene {
                id: scene

                width: 565
                height: 262
                transform: Scale {
                    xScale: landscapeContainer.width / 565
                    yScale: landscapeContainer.height / 262
                }
                cornerRadius: Tokens.rounding.extraLarge * 565 / Math.max(1, landscapeContainer.width)
                running: root.visible
                hour: (new Date()).getHours() + (new Date()).getMinutes() / 60
                date: new Date()
                condition: root.sceneCondition(Weather.cc?.weatherCode)
                wind: Weather.windSpeed ? (Weather.windSpeed * 1000 / 3600) : 3
                showPath: true
                pathTone: "daynight"
                themeColor: Colours.palette.m3primary
            }

            // Top Bar: Location & Current Condition
            RowLayout {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.small

                Column {
                    spacing: 2

                    StyledText {
                        text: Weather.city || Tr.tr("Local Weather")
                        font: Tokens.font.title.builders.large.weight(Font.Bold).build()
                        color: "#ffffff"
                        style: Text.Outline
                        styleColor: "#40000000"
                    }

                    StyledText {
                        text: Tr.formatDateTime(new Date(), "dddd, MMMM d") + (Weather.description ? ` · ${Weather.description}` : "")
                        font: Tokens.font.body.medium
                        color: Qt.alpha("#ffffff", 0.9)
                        style: Text.Outline
                        styleColor: "#40000000"
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Quick stats pills on top right
                Row {
                    spacing: Tokens.spacing.small

                    Rectangle {
                        height: 32
                        width: statsRow.implicitWidth + Tokens.padding.medium * 2
                        radius: 16
                        color: Qt.alpha("#000000", 0.35)

                        Row {
                            id: statsRow

                            anchors.centerIn: parent
                            spacing: Tokens.spacing.medium

                            Row {
                                spacing: 4
                                anchors.verticalCenter: parent.verticalCenter

                                MaterialIcon {
                                    text: "air"
                                    color: Colours.palette.m3primary
                                    fontStyle: Tokens.font.icon.small
                                }
                                StyledText {
                                    text: `${Math.round(Weather.windSpeed || 0)} km/h`
                                    color: "#ffffff"
                                    font: Tokens.font.label.small
                                }
                            }

                            Row {
                                spacing: 4
                                anchors.verticalCenter: parent.verticalCenter

                                MaterialIcon {
                                    text: "humidity_mid"
                                    color: Colours.palette.m3secondary
                                    fontStyle: Tokens.font.icon.small
                                }
                                StyledText {
                                    text: `${Weather.humidity}%`
                                    color: "#ffffff"
                                    font: Tokens.font.label.small
                                }
                            }
                        }
                    }
                }
            }

            // Center / Floating Temperature Readout
            Item {
                anchors.centerIn: parent
                width: tempCol.implicitWidth
                height: tempCol.implicitHeight

                Column {
                    id: tempCol

                    anchors.centerIn: parent
                    spacing: 0

                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Weather.temp !== "--" ? Weather.temp : "--°"
                        font: Tokens.font.display.builders.large.weight(Font.Black).size(64).build()
                        color: "#ffffff"
                        style: Text.Outline
                        styleColor: "#60000000"
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Tokens.spacing.small
                        visible: root.today !== null

                        StyledText {
                            text: `H: ${Weather.formatTemp(root.today?.maxTempC, true)}`
                            color: Qt.alpha("#ffffff", 0.95)
                            font: Tokens.font.body.builders.medium.weight(Font.DemiBold).build()
                            style: Text.Outline
                            styleColor: "#40000000"
                        }

                        StyledText {
                            text: `L: ${Weather.formatTemp(root.today?.minTempC, true)}`
                            color: Qt.alpha("#ffffff", 0.75)
                            font: Tokens.font.body.builders.medium.weight(Font.DemiBold).build()
                            style: Text.Outline
                            styleColor: "#40000000"
                        }
                    }
                }
            }

            // Bottom subtle twilight/sunset indicator inside the landscape
            Row {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottomMargin: Tokens.padding.medium
                spacing: Tokens.spacing.large

                Row {
                    spacing: 4

                    MaterialIcon {
                        text: "wb_twilight"
                        color: Colours.palette.m3tertiary
                        fontStyle: Tokens.font.icon.small
                    }
                    StyledText {
                        text: `Sunrise ${Weather.sunrise}`
                        color: Qt.alpha("#ffffff", 0.85)
                        font: Tokens.font.label.small
                        style: Text.Outline
                        styleColor: "#40000000"
                    }
                }

                Row {
                    spacing: 4

                    MaterialIcon {
                        text: "bedtime"
                        color: Colours.palette.m3tertiary
                        fontStyle: Tokens.font.icon.small
                    }
                    StyledText {
                        text: `Sunset ${Weather.sunset}`
                        color: Qt.alpha("#ffffff", 0.85)
                        font: Tokens.font.label.small
                        style: Text.Outline
                        styleColor: "#40000000"
                    }
                }
            }
        }

        // Bottom 5-Day Forecast Row
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 150
            spacing: Tokens.spacing.small

            Repeater {
                model: Math.min(5, root.forecastList.length)

                StyledRect {
                    id: card

                    required property int index
                    readonly property var fData: root.forecastList[card.index]

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Tokens.rounding.large
                    color: card.index === 0 ? Qt.alpha(Colours.palette.m3primaryContainer, 0.5) : Colours.tPalette.m3surfaceContainer

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: {
                                if (card.index === 0) return Tr.tr("Today");
                                if (card.index === 1) return Tr.tr("Tomorrow");
                                if (card.fData?.date) {
                                    return Tr.formatDateTime(new Date(card.fData.date), "ddd");
                                }
                                return `Day ${card.index + 1}`;
                            }
                            font: Tokens.font.title.small
                            color: Colours.palette.m3onSurface
                        }

                        MaterialIcon {
                            Layout.alignment: Qt.AlignHCenter
                            text: card.fData?.icon ?? "cloud"
                            fontStyle: Tokens.font.icon.extraLarge
                            color: card.index === 0 ? Colours.palette.m3primary : Colours.palette.m3secondary
                        }

                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: {
                                const max = Weather.formatTemp(card.fData?.maxTempC, true);
                                const min = Weather.formatTemp(card.fData?.minTempC, true);
                                return `${max} / ${min}`;
                            }
                            font: Tokens.font.body.builders.small.weight(Font.DemiBold).build()
                            color: Colours.palette.m3tertiary
                        }
                    }
                }
            }
        }
    }
}
