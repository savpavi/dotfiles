// Solda dikey ray: Fener, Kar, Rosé Pine.
// Sadeleştirilmiş mantık: parça açıkken medya, minimal telemetri (AI limitleri + Ses; CPU/RAM/KB
// yük veya değişimde ya da çekmece açılınca), gizli SysTray ve akıllı tepsi.
import QtQuick

Item {
    id: rail
    required property var sh
    required property string output
    required property var win

    readonly property var b: sh.b
    readonly property var st: sh.outputs[output] ?? null
    readonly property bool selected: st ? st.active === 1 : false
    readonly property int cell: width - 16
    property bool drawerOpen: false

    readonly property color fgColor: b.title
    readonly property color hoverBg: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.12)

    component Label: Text {
        color: rail.b.fg
        font.family: rail.b.font
        font.pixelSize: rail.b.fontPx
        horizontalAlignment: Text.AlignHCenter
        width: rail.width
    }

    Rectangle {
        visible: !!rail.b.line
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
        width: 1
        color: rail.b.line || "transparent"
    }

    Column {
        id: top
        anchors.top: parent.top
        anchors.topMargin: 8
        width: parent.width
        spacing: 4

        Repeater {
            model: rail.st ? rail.st.tags.length : 0

            Item {
                id: tag
                required property int index
                readonly property var t: rail.st.tags[index]
                readonly property bool active: (t.s & 1) !== 0
                readonly property bool isUrgent: (t.s & 2) !== 0

                visible: index < rail.sh.minTags || t.c > 0 || active
                width: rail.width
                height: visible ? rail.cell : 0

                Rectangle {
                    anchors.centerIn: parent
                    width: rail.cell; height: rail.cell
                    radius: 4
                    color: tag.active ? (rail.selected ? rail.b.accent : rail.b.fg)
                         : tag.isUrgent ? rail.b.urgent : "transparent"
                }
                Text {
                    anchors.centerIn: parent
                    text: tag.index + 1
                    font.family: rail.b.font
                    font.pixelSize: rail.b.fontPx
                    font.bold: tag.active
                    color: tag.active || tag.isUrgent ? rail.b.onAccent
                         : tag.t.c > 0 ? rail.b.fg : rail.b.faded
                }
                // dolu tag: sağ kenarda ince işaret
                Rectangle {
                    visible: tag.t.c > 0 && !tag.active
                    anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter }
                    width: 2; height: 8
                    color: rail.b.accent
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: ev => rail.sh.view(rail.output, tag.index, ev.button === Qt.RightButton)
                }
            }
        }

        // Düzen simgesi: varsayılan []= iken sakin; monocle veya çekmece açıkken görünür
        Label {
            readonly property string sym: rail.st ? rail.st.layout : ""
            visible: sym !== "" && (sym !== "[]=" || rail.drawerOpen)
            topPadding: 6
            text: sym
            color: rail.b.faded
            font.pixelSize: rail.b.fontPx - 2
            MouseArea {
                anchors.fill: parent
                onClicked: rail.sh.cycleLayout(rail.output, rail.st ? rail.st.layout : "")
            }
        }
    }

    // Pencere başlığı, aşağıdan yukarı okunur
    Item {
        anchors { top: top.bottom; bottom: bottom.top; topMargin: 12; bottomMargin: 12 }
        width: parent.width
        clip: true
        Text {
            anchors.centerIn: parent
            rotation: -90
            width: parent.height
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: rail.st ? rail.st.title : ""
            color: rail.selected ? rail.b.title : rail.b.faded
            font.family: rail.b.font
            font.pixelSize: rail.b.fontPx - 1
        }
    }

    Column {
        id: bottom
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        width: parent.width
        spacing: 8

        // Medya: parça açıkken görünür; duraklatınca soluk kalır, tıklayıp sürdürülebilir
        Item {
            readonly property bool playing: rail.sh.player !== null && rail.sh.player.isPlaying
            visible: mediaItem.hasTrack
            width: rail.width
            height: visible ? rail.cell : 0

            Media {
                id: mediaItem
                sh: rail.sh
                glyphOnly: true
                width: rail.width
                height: rail.cell
                fg: rail.b.accent
                dim: rail.b.title
            }
        }

        Item {
            visible: rail.sh.aiBarProviders.length > 0
            width: rail.width
            height: visible ? aiCol.implicitHeight : 0
            Column {
                id: aiCol
                width: parent.width
                spacing: 6
                Repeater {
                    model: rail.sh.aiBarProviders
                    Column {
                        id: provCol
                        required property var modelData
                        readonly property int maxPct: rail.sh.providerMax(modelData)
                        width: aiCol.width
                        spacing: 2
                        ProviderIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            provider: provCol.modelData.id
                            size: rail.b.fontPx + 1
                            color: provCol.maxPct >= 80 ? rail.b.urgent : rail.b.accent
                            opacity: provCol.modelData.stale ? 0.55 : 1.0
                        }
                        Label {
                            text: rail.sh.providerRailText(provCol.modelData)
                            lineHeight: 0.95
                            font.pixelSize: rail.b.fontPx - 2
                            color: provCol.maxPct >= 80 ? rail.b.urgent : rail.b.title
                            opacity: provCol.modelData.stale ? 0.65 : 1.0
                        }
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: rail.sh.togglePanel("ai", rail.output)
            }
        }
        Label {
            visible: rail.drawerOpen || rail.sh.cpu >= 75
            text: "cpu\n" + rail.sh.cpu
            lineHeight: 0.95
            font.pixelSize: rail.b.fontPx - 2
            color: rail.sh.cpu >= 85 ? rail.b.urgent : rail.b.title
        }
        Label {
            visible: rail.drawerOpen || rail.sh.ram >= 85
            text: "ram\n" + rail.sh.ram
            lineHeight: 0.95
            font.pixelSize: rail.b.fontPx - 2
            color: rail.sh.ram >= 90 ? rail.b.urgent : rail.b.title
        }
        Label {
            visible: rail.sh.hasSink
            text: (rail.sh.muted ? "\u{F0581}\n--" : "\u{F057E}\n" + rail.sh.volume)
            lineHeight: 0.95
            font.pixelSize: rail.b.fontPx - 2
            color: rail.sh.muted ? rail.b.faded : rail.b.title
            MouseArea {
                anchors.fill: parent
                onClicked: rail.sh.toggleMute()
                onWheel: ev => rail.sh.nudgeVolume(ev.angleDelta.y > 0)
            }
        }
        Label {
            visible: rail.sh.kb !== "" && (rail.drawerOpen || rail.sh.kb !== "tr")
            text: rail.sh.kb.toUpperCase()
            font.pixelSize: rail.b.fontPx - 2
            color: rail.sh.kb === "tr" ? rail.b.title : rail.b.accent
        }

        // Çekmece düğmesi: SysTray + sessiz Tray + CPU/RAM/KB açıp kapatır
        Item {
            width: rail.width
            height: rail.cell

            Rectangle {
                anchors.centerIn: parent
                width: rail.cell; height: rail.cell
                radius: 4
                color: drawerMa.containsMouse || rail.drawerOpen ? rail.hoverBg : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            Text {
                anchors.centerIn: parent
                text: rail.drawerOpen ? "\u{F0140}" : "\u{F0143}"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: rail.b.fontPx + 1
                color: rail.drawerOpen ? rail.b.accent : rail.b.title
                opacity: rail.drawerOpen || drawerMa.containsMouse ? 0.95 : 0.6
            }
            MouseArea {
                id: drawerMa
                anchors.fill: parent
                hoverEnabled: true
                onClicked: rail.drawerOpen = !rail.drawerOpen
            }
        }

        // SysTray yalnız çekmece açıkken görünür
        Item {
            visible: rail.drawerOpen && sysTray.visible
            width: rail.width
            height: visible ? sysTray.implicitHeight : 0

            SysTray {
                id: sysTray
                win: rail.win
                vertical: true
                cell: rail.cell
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }

        Tray {
            sh: rail.sh
            output: rail.output
            vertical: true
            compact: true
            showToggle: false
            expanded: rail.drawerOpen
            cell: rail.cell
            anchors.horizontalCenter: parent.horizontalCenter
            fg: rail.b.title
        }
        Label {
            text: rail.sh.clockText()
            lineHeight: 0.95
            font.bold: true
            color: rail.b.clockFg
        }
    }
}
