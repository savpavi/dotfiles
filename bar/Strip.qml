// Düz şerit: Mürekkep, Evangelion, Monokrom, Neon, Vesper, Yosun.
// Sadeleştirilmiş mantık: parça açıkken medya, minimal telemetri (AI limitleri + Ses; CPU/RAM/KB
// yük veya değişimde ya da ‹ çekmecesi açılınca), gizli SysTray ve akıllı tepsi.
import QtQuick

Item {
    id: strip
    required property var sh
    required property string output
    required property var win

    readonly property var b: sh.b
    readonly property var st: sh.outputs[output] ?? null
    readonly property bool selected: st ? st.active === 1 : false
    readonly property int lineH: b.line ? 2 : 0
    readonly property int cellH: height - lineH
    readonly property string monoFont: "JetBrainsMono Nerd Font"
    property bool drawerOpen: false

    readonly property color fgColor: b.fg
    readonly property color mutedIcon: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.62)
    readonly property color sepColor: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.14)
    readonly property color hoverBg: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.10)

    component Cell: Text {
        color: strip.b.fg
        font.family: strip.b.font
        font.pixelSize: strip.b.fontPx
        height: strip.cellH
        verticalAlignment: Text.AlignVCenter
        leftPadding: 10
        rightPadding: 10
    }

    Rectangle {
        visible: strip.lineH > 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: strip.lineH
        color: strip.b.line || "transparent"
    }

    Row {
        id: left
        anchors.left: parent.left
        height: strip.cellH

        Repeater {
            model: strip.st ? strip.st.tags.length : 0

            Rectangle {
                id: tag
                required property int index
                readonly property var t: strip.st.tags[index]
                readonly property bool active: (t.s & 1) !== 0
                readonly property bool isUrgent: (t.s & 2) !== 0
                readonly property color ink: active ? (strip.selected ? strip.b.onAccent : strip.b.bg)
                    : t.c > 0 || isUrgent ? strip.b.fg : strip.b.faded

                visible: index < strip.sh.minTags || t.c > 0 || active
                width: visible ? strip.cellH + (strip.b.zeroPad ? 8 : 2) : 0
                height: strip.cellH
                color: active ? (strip.selected ? strip.b.accent : strip.b.fg)
                     : isUrgent ? strip.b.urgent : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: strip.b.zeroPad ? String(tag.index + 1).padStart(2, "0") : tag.index + 1
                    font.family: strip.b.font
                    font.pixelSize: strip.b.fontPx
                    font.bold: tag.active
                    color: tag.ink
                }
                // dwm usulü doluluk işareti: sol üstte küçük kare
                Rectangle {
                    visible: tag.t.c > 0
                    x: 3; y: 3; width: 5; height: 5
                    color: tag.t.f ? tag.ink : "transparent"
                    border.width: 1
                    border.color: tag.ink
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: ev => strip.sh.view(strip.output, tag.index, ev.button === Qt.RightButton)
                }
            }
        }

        // Düzen simgesi: varsayılan []= iken sakin; monocle veya çekmece açıkken görünür
        Cell {
            readonly property string sym: strip.st ? strip.st.layout : ""
            visible: sym !== "" && (sym !== "[]=" || strip.drawerOpen)
            text: sym
            color: strip.b.line || strip.mutedIcon
            MouseArea {
                anchors.fill: parent
                onClicked: strip.sh.cycleLayout(strip.output, strip.st ? strip.st.layout : "")
            }
        }
    }

    Cell {
        anchors.left: left.right
        anchors.right: right.left
        leftPadding: 10
        elide: Text.ElideRight
        text: strip.st ? strip.st.title : ""
        color: strip.selected ? strip.b.title : strip.b.faded
    }

    Row {
        id: right
        anchors.right: parent.right
        height: strip.cellH

        // Medya: parça açıkken görünür; duraklatınca soluk kalır, tıklayıp sürdürülebilir
        Item {
            readonly property bool playing: strip.sh.player !== null && strip.sh.player.isPlaying
            visible: mediaItem.hasTrack
            width: visible ? mediaItem.implicitWidth : 0
            height: strip.cellH

            Media {
                id: mediaItem
                sh: strip.sh
                height: strip.cellH
                fg: strip.b.fg
                waveColor: strip.b.accent
            }
        }

        // AI sağlayıcı kullanım limitleri
        Item {
            visible: strip.sh.aiBarProviders.length > 0
            width: visible ? aiRow.implicitWidth + 16 : 0
            height: strip.cellH

            Row {
                id: aiRow
                anchors.centerIn: parent
                spacing: 10
                Repeater {
                    model: strip.sh.aiBarProviders
                    Row {
                        id: provItem
                        required property var modelData
                        readonly property int maxPct: strip.sh.providerMax(modelData)
                        spacing: 4
                        ProviderIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            provider: provItem.modelData.id
                            size: strip.b.fontPx + 2
                            color: provItem.maxPct >= 80 ? strip.b.urgent : strip.b.accent
                            opacity: provItem.modelData.stale ? 0.55 : 1.0
                        }
                        Text {
                            text: strip.sh.providerBarText(provItem.modelData, "·")
                            font.family: strip.b.font
                            font.pixelSize: strip.b.fontPx
                            color: provItem.maxPct >= 80 ? strip.b.urgent : strip.b.fg
                            opacity: provItem.modelData.stale ? 0.65 : 1.0
                            height: strip.cellH
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: strip.sh.togglePanel("ai", strip.output)
            }
        }

        // CPU (çekmece açıkken veya yük >= %75)
        Item {
            visible: strip.drawerOpen || strip.sh.cpu >= 75
            width: visible ? cpuRow.implicitWidth + 16 : 0
            height: strip.cellH

            Row {
                id: cpuRow
                anchors.centerIn: parent
                spacing: 4
                Text {
                    text: "\u{F035B}"
                    font.family: strip.monoFont
                    font.pixelSize: strip.b.fontPx + 1
                    color: strip.sh.cpu >= 85 ? strip.b.urgent : strip.mutedIcon
                    height: strip.cellH
                    verticalAlignment: Text.AlignVCenter
                }
                Text {
                    text: strip.sh.cpu + "%"
                    font.family: strip.b.font
                    font.pixelSize: strip.b.fontPx
                    color: strip.sh.cpu >= 85 ? strip.b.urgent : strip.b.fg
                    height: strip.cellH
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // RAM (çekmece açıkken veya bellek >= %85)
        Item {
            visible: strip.drawerOpen || strip.sh.ram >= 85
            width: visible ? ramRow.implicitWidth + 16 : 0
            height: strip.cellH

            Row {
                id: ramRow
                anchors.centerIn: parent
                spacing: 4
                Text {
                    text: "\u{EFC5}"
                    font.family: strip.monoFont
                    font.pixelSize: strip.b.fontPx + 1
                    color: strip.sh.ram >= 90 ? strip.b.urgent : strip.mutedIcon
                    height: strip.cellH
                    verticalAlignment: Text.AlignVCenter
                }
                Text {
                    text: strip.sh.ram + "%"
                    font.family: strip.b.font
                    font.pixelSize: strip.b.fontPx
                    color: strip.sh.ram >= 90 ? strip.b.urgent : strip.b.fg
                    height: strip.cellH
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // Ses
        Item {
            visible: strip.sh.hasSink
            width: visible ? volRow.implicitWidth + 16 : 0
            height: strip.cellH

            Row {
                id: volRow
                anchors.centerIn: parent
                spacing: 4
                Text {
                    text: strip.sh.muted ? "\u{F0581}"
                        : strip.sh.volume === 0 ? "\u{F057F}"
                        : strip.sh.volume < 50 ? "\u{F0580}"
                        : "\u{F057E}"
                    font.family: strip.monoFont
                    font.pixelSize: strip.b.fontPx + 1
                    color: strip.sh.muted ? strip.mutedIcon : strip.b.fg
                    height: strip.cellH
                    verticalAlignment: Text.AlignVCenter
                }
                Text {
                    text: strip.sh.muted ? "--" : String(strip.sh.volume)
                    font.family: strip.b.font
                    font.pixelSize: strip.b.fontPx
                    color: strip.sh.muted ? strip.mutedIcon : strip.b.fg
                    height: strip.cellH
                    verticalAlignment: Text.AlignVCenter
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: strip.sh.toggleMute()
                onWheel: ev => strip.sh.nudgeVolume(ev.angleDelta.y > 0)
            }
        }

        // Klavye düzeni (tr dışında ya da çekmece açıkken)
        Cell {
            visible: strip.sh.kb !== "" && (strip.drawerOpen || strip.sh.kb !== "tr")
            text: strip.sh.kb.toUpperCase()
            font.bold: strip.sh.kb !== "tr"
            color: strip.sh.kb === "tr" ? strip.mutedIcon : strip.b.accent
        }

        Rectangle {
            width: 1; height: 12
            anchors.verticalCenter: parent.verticalCenter
            color: strip.sepColor
        }

        // Çekmece düğmesi: SysTray + sessiz Tray + CPU/RAM/KB açıp kapatır
        Item {
            width: 26
            height: strip.cellH

            Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                radius: 3
                color: drawerMa.containsMouse || strip.drawerOpen ? strip.hoverBg : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            Text {
                anchors.centerIn: parent
                text: strip.drawerOpen ? "\u{F0142}" : "\u{F0141}"
                font.family: strip.monoFont
                font.pixelSize: strip.b.fontPx + 1
                color: strip.drawerOpen ? strip.b.accent : strip.b.fg
                opacity: strip.drawerOpen || drawerMa.containsMouse ? 0.95 : 0.55
            }
            MouseArea {
                id: drawerMa
                anchors.fill: parent
                hoverEnabled: true
                onClicked: strip.drawerOpen = !strip.drawerOpen
            }
        }

        // SysTray yalnız çekmece açıkken görünür
        Item {
            visible: strip.drawerOpen && sysTray.visible
            width: visible ? sysTray.implicitWidth : 0
            height: strip.cellH

            SysTray {
                id: sysTray
                win: strip.win
                cell: strip.cellH
            }
        }

        Tray {
            sh: strip.sh
            output: strip.output
            cell: strip.cellH
            compact: true
            showToggle: false
            expanded: strip.drawerOpen
        }

        Rectangle {
            height: strip.cellH
            width: clockText.implicitWidth
            color: strip.b.clockBg
            Cell {
                id: clockText
                color: strip.b.clockFg
                text: strip.sh.clockText()
            }
        }
    }
}
