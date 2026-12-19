// Yüzen cam kapsüller (Airy Capsules): Sadeleştirilmiş düzen.
// Solda tag noktaları + pencere başlığı, ortada yalnız müzik çalarken beliren medya,
// sağda 3 ince kapsül (telemetri, akıllı tepsi + gizli SysTray, saat).
import QtQuick

Item {
    id: isl
    required property var sh
    required property string output
    required property var win

    readonly property var b: sh.b
    readonly property var st: sh.outputs[output] ?? null
    readonly property bool selected: st ? st.active === 1 : false
    readonly property int m: b.margin ?? 8
    readonly property int h: b.size
    readonly property string monoFont: "JetBrainsMono Nerd Font"
    property bool drawerOpen: false

    readonly property color bgColor: b.bg
    readonly property color fgColor: b.fg
    readonly property color accentColor: b.accent
    readonly property color clockBgColor: b.clockBg
    readonly property bool isLight: (0.299 * bgColor.r + 0.587 * bgColor.g + 0.114 * bgColor.b) > 0.55
    readonly property color glassBg: Qt.rgba(bgColor.r, bgColor.g, bgColor.b, isLight ? 0.88 : 0.84)
    readonly property color glassBorder: isLight
        ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.15)
        : Qt.rgba(1, 1, 1, 0.12)
    readonly property color sepColor: isLight
        ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.14)
        : Qt.rgba(1, 1, 1, 0.11)
    readonly property color mutedIcon: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, isLight ? 0.58 : 0.62)
    readonly property color hoverBg: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.10)
    readonly property bool distinctClockBg: Math.abs(clockBgColor.r - bgColor.r)
        + Math.abs(clockBgColor.g - bgColor.g) + Math.abs(clockBgColor.b - bgColor.b) > 0.05
    readonly property color clockFill: distinctClockBg
        ? Qt.rgba(clockBgColor.r, clockBgColor.g, clockBgColor.b, 0.92)
        : glassBg

    component Pill: Rectangle {
        height: isl.h
        radius: isl.b.radius ?? isl.h / 2
        color: isl.glassBg
        border.width: 1
        border.color: isl.glassBorder
        antialiasing: true
    }
    component Label: Text {
        color: isl.b.fg
        font.family: isl.b.font
        font.pixelSize: isl.b.fontPx
        verticalAlignment: Text.AlignVCenter
        height: isl.h
    }

    // Sol kapsül: çalışma alanı noktaları (+ varsayılan dışı düzen) + pencere başlığı
    Pill {
        id: leftPill
        x: isl.m + 2
        y: isl.m
        width: leftRow.implicitWidth + 24

        Row {
            id: leftRow
            x: 12
            height: parent.height
            spacing: 8

            Row {
                height: parent.height
                spacing: 7

                Repeater {
                    model: isl.st ? isl.st.tags.length : 0

                    Item {
                        id: tag
                        required property int index
                        readonly property var t: isl.st.tags[index]
                        readonly property bool active: (t.s & 1) !== 0
                        readonly property bool isUrgent: (t.s & 2) !== 0
                        readonly property bool occupied: t.c > 0

                        visible: index < isl.sh.minTags || occupied || active
                        width: visible ? dot.width : 0
                        height: isl.h

                        Rectangle {
                            id: dot
                            anchors.verticalCenter: parent.verticalCenter
                            width: tag.active ? 24 : 9
                            height: 9
                            radius: 4.5
                            antialiasing: true
                            color: tag.active ? (isl.selected ? isl.b.accent : isl.b.fg)
                                 : tag.isUrgent ? isl.b.urgent
                                 : tag.occupied ? isl.b.fg : "transparent"
                            opacity: tag.active || tag.isUrgent ? 1.0 : tag.occupied ? 0.48 : 0.72
                            border.width: tag.occupied || tag.active || tag.isUrgent ? 0 : 1.5
                            border.color: isl.b.faded
                            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: ev => isl.sh.view(isl.output, tag.index, ev.button === Qt.RightButton)
                        }
                    }
                }
            }

            // Düzen simgesi: varsayılan []= iken sakin (çekmece açılınca veya monocle iken görünür)
            Rectangle {
                visible: layoutText.visible
                width: 1; height: 12
                anchors.verticalCenter: parent.verticalCenter
                color: isl.sepColor
            }
            Label {
                id: layoutText
                readonly property string sym: isl.st ? isl.st.layout : ""
                visible: sym !== "" && (sym !== "[]=" || isl.drawerOpen)
                font.family: isl.monoFont
                text: sym
                color: layoutMa.containsMouse ? isl.b.fg : isl.mutedIcon
                MouseArea {
                    id: layoutMa
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: isl.sh.cycleLayout(isl.output, layoutText.sym)
                }
            }

            Rectangle {
                visible: titleText.visible
                width: 1; height: 12
                anchors.verticalCenter: parent.verticalCenter
                color: isl.sepColor
            }
            Label {
                id: titleText
                visible: text !== ""
                width: Math.min(implicitWidth, Math.max(120, Math.round(isl.width * 0.21)))
                elide: Text.ElideRight
                text: isl.st ? isl.st.title : ""
                color: isl.selected ? isl.b.title : isl.b.faded
            }
        }
    }

    // Orta kapsül: parça açıkken görünür (duraklatınca soluk); sağ kümeyle çakışırsa gizlenir
    Pill {
        id: mediaPill
        readonly property bool playing: isl.sh.player !== null && isl.sh.player.isPlaying
        // çekmece açılıp sağ küme ortaya kadar uzarsa üst üste binmesin
        readonly property bool fits: x + width + 6 <= rightCluster.x && x >= leftPill.x + leftPill.width + 6
        visible: mediaItem.hasTrack && fits
        y: isl.m
        x: Math.round((isl.width - width) / 2)
        width: mediaItem.implicitWidth + 12
        border.color: Qt.rgba(isl.accentColor.r, isl.accentColor.g, isl.accentColor.b, 0.42)

        Media {
            id: mediaItem
            x: 6
            sh: isl.sh
            height: isl.h
            fg: isl.b.fg
            waveColor: isl.b.accent
            maxWidth: Math.min(280, Math.round(isl.width * 0.22))
        }
    }

    // Sağ küme: 3 sade kapsül (telemetri, akıllı tepsi, saat)
    Row {
        id: rightCluster
        anchors { right: parent.right; rightMargin: isl.m + 2 }
        y: isl.m
        spacing: 6

        // 1: Telemetri kapsülü — normalken AI limitleri + Ses; CPU/RAM/KB yükselince veya ‹ açılınca gelir
        Pill {
            // telRow.implicitWidth'e bağlanmaz: gizli Row genişlik hesaplamaz, kapsül bir kez gizlenince geri gelmez
            visible: isl.sh.aiBarProviders.length > 0 || isl.sh.hasSink || isl.drawerOpen
                || isl.sh.cpu >= 75 || isl.sh.ram >= 85 || (isl.sh.kb !== "" && isl.sh.kb !== "tr")
            width: telRow.implicitWidth + 24
            clip: true
            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

            Row {
                id: telRow
                x: 12
                height: parent.height
                spacing: 12

                // AI sağlayıcı kullanım limitleri (Claude, Codex, Copilot, Antigravity)
                Item {
                    visible: isl.sh.aiBarProviders.length > 0
                    width: visible ? aiRow.implicitWidth : 0
                    height: parent.height
                    Row {
                        id: aiRow
                        height: parent.height
                        spacing: 10
                        Repeater {
                            model: isl.sh.aiBarProviders
                            Row {
                                id: provItem
                                required property var modelData
                                readonly property int maxPct: isl.sh.providerMax(modelData)
                                height: aiRow.height
                                spacing: 4
                                ProviderIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    provider: provItem.modelData.id
                                    size: isl.b.fontPx + 2
                                    color: provItem.maxPct >= 80 ? isl.b.urgent : isl.b.accent
                                    opacity: provItem.modelData.stale ? 0.55 : 1.0
                                }
                                Label {
                                    font.family: isl.b.font
                                    text: isl.sh.providerBarText(provItem.modelData, "·")
                                    color: provItem.maxPct >= 80 ? isl.b.urgent : isl.b.fg
                                    opacity: provItem.modelData.stale ? 0.65 : 1.0
                                }
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: isl.sh.togglePanel("ai", isl.output)
                    }
                }

                // CPU (çekmece açıkken ya da yük >= %75 iken)
                Row {
                    visible: isl.drawerOpen || isl.sh.cpu >= 75
                    height: parent.height
                    spacing: 4
                    Label {
                        font.family: isl.monoFont
                        font.pixelSize: isl.b.fontPx + 1
                        text: "\u{F035B}"
                        color: isl.sh.cpu >= 85 ? isl.b.urgent : isl.mutedIcon
                    }
                    Label {
                        font.family: isl.b.font
                        text: isl.sh.cpu + "%"
                        color: isl.sh.cpu >= 85 ? isl.b.urgent : isl.b.fg
                    }
                }

                // RAM (çekmece açıkken ya da bellek >= %85 iken)
                Row {
                    visible: isl.drawerOpen || isl.sh.ram >= 85
                    height: parent.height
                    spacing: 4
                    Label {
                        font.family: isl.monoFont
                        font.pixelSize: isl.b.fontPx + 1
                        text: "\u{EFC5}"
                        color: isl.sh.ram >= 90 ? isl.b.urgent : isl.mutedIcon
                    }
                    Label {
                        font.family: isl.b.font
                        text: isl.sh.ram + "%"
                        color: isl.sh.ram >= 90 ? isl.b.urgent : isl.b.fg
                    }
                }

                // Ses
                Item {
                    visible: isl.sh.hasSink
                    width: visible ? volRow.implicitWidth : 0
                    height: parent.height
                    Row {
                        id: volRow
                        height: parent.height
                        spacing: 4
                        Label {
                            font.family: isl.monoFont
                            font.pixelSize: isl.b.fontPx + 1
                            text: isl.sh.muted ? "\u{F0581}"
                                : isl.sh.volume === 0 ? "\u{F057F}"
                                : isl.sh.volume < 50 ? "\u{F0580}"
                                : "\u{F057E}"
                            color: isl.sh.muted ? isl.mutedIcon : isl.b.fg
                        }
                        Label {
                            font.family: isl.b.font
                            text: isl.sh.muted ? "--" : String(isl.sh.volume)
                            color: isl.sh.muted ? isl.mutedIcon : isl.b.fg
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: isl.sh.toggleMute()
                        onWheel: ev => isl.sh.nudgeVolume(ev.angleDelta.y > 0)
                    }
                }

                // Klavye düzeni (tr dışına geçince veya çekmece açıkken)
                Label {
                    visible: isl.sh.kb !== "" && (isl.drawerOpen || isl.sh.kb !== "tr")
                    font.family: isl.b.font
                    text: isl.sh.kb.toUpperCase()
                    font.bold: isl.sh.kb !== "tr"
                    color: isl.sh.kb === "tr" ? isl.mutedIcon : isl.b.accent
                }
            }
        }

        // 2: Akıllı Tepsi — ‹ düğmesi hem SysTray uygulamalarını hem sessiz araçları açıp kapatır
        Pill {
            width: trayRow.implicitWidth + 14
            clip: true
            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

            Row {
                id: trayRow
                x: 7
                height: parent.height
                spacing: 2

                Item {
                    width: 24
                    height: isl.h - 2
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: Math.min(width, height) / 2
                        color: drawerMa.containsMouse || isl.drawerOpen ? isl.hoverBg : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: isl.drawerOpen ? "\u{F0142}" : "\u{F0141}"
                        font.family: isl.monoFont
                        font.pixelSize: isl.b.fontPx + 1
                        color: isl.drawerOpen ? isl.b.accent : isl.b.fg
                        opacity: isl.drawerOpen || drawerMa.containsMouse ? 0.95 : 0.55
                    }
                    MouseArea {
                        id: drawerMa
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: isl.drawerOpen = !isl.drawerOpen
                    }
                }

                // SysTray uygulama simgeleri yalnız çekmece açılınca görünür
                Item {
                    visible: isl.drawerOpen && sysTray.visible
                    width: visible ? sysTray.implicitWidth : 0
                    height: isl.h - 2
                    anchors.verticalCenter: parent.verticalCenter

                    SysTray {
                        id: sysTray
                        win: isl.win
                        cell: isl.h - 2
                        icon: 15
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Rectangle {
                    visible: isl.drawerOpen && sysTray.visible
                    width: 1; height: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: isl.sepColor
                }

                Tray {
                    sh: isl.sh
                    output: isl.output
                    cell: isl.h - 2
                    compact: true
                    showToggle: false
                    expanded: isl.drawerOpen
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        // 3: Saat kapsülü
        Pill {
            color: isl.clockFill
            width: clockText.implicitWidth + 26

            Label {
                id: clockText
                anchors.centerIn: parent
                font.weight: Font.Medium
                color: isl.b.clockFg
                text: isl.sh.clockText()
            }
        }
    }
}
