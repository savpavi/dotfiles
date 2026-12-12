// Barın panel düğmeleri: boşta kilit, ağ, Drive, telefon, güncellemeler, tema, bildirimler, güç. Bütün düzenler bunu kullanır.
// compact: true ise normalken sessiz kalır; yalnız tema/bildirim/güç ile uyarı/etkinliği olanlar görünür,
// solundaki düğme geri kalanını açıp kapatır.
import QtQuick

Grid {
    id: tray
    required property var sh
    required property string output
    property bool vertical: false
    property bool compact: false
    property bool expanded: false
    property bool showToggle: true
    property int cell: 28
    property color fg: sh.b.fg
    property color active: sh.b.accent

    readonly property color fgColor: fg
    readonly property color hoverBg: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.10)

    columns: vertical ? 1 : 9
    spacing: vertical ? 4 : 0

    component Btn: Item {
        id: btn
        required property string kind
        required property string glyph
        property string badge: ""
        property bool alert: false // sorun var: simge vurgu renginde
        property bool always: false // compact kipinde de hep görünsün
        property bool noteworthy: false // compact kipinde etkinlik varken öne çıksın
        // "idle" panel açmaz: boşta kilitlemeyi açıp kapatır, kapalıyken vurgulu görünür
        readonly property bool open: kind === "idle" ? !tray.sh.idleEnabled
            : tray.sh.panelKind === kind && tray.sh.panelScreen === tray.output
        readonly property bool shown: !tray.compact || tray.expanded || always || open || alert || noteworthy || badge !== ""

        visible: shown
        width: !shown ? 0 : (tray.vertical ? tray.cell : Math.max(tray.cell, row.implicitWidth + 14))
        height: !shown ? 0 : tray.cell

        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            radius: Math.min(width, height) / 2
            // açık durum dolu kapsül: vurgu yazı rengine yakın temalarda (Monokrom) da fark edilsin
            color: btn.open ? tray.active : ma.containsMouse ? tray.hoverBg : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 4
            Text {
                text: btn.glyph
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: tray.sh.b.fontPx + 2
                color: btn.open ? tray.sh.b.onAccent : btn.alert ? tray.active : tray.fg
            }
            Text {
                visible: btn.badge !== "" && !tray.vertical
                text: btn.badge
                font.family: tray.sh.b.font
                font.pixelSize: tray.sh.b.fontPx - 1
                color: btn.open ? tray.sh.b.onAccent : tray.active
            }
        }
        // dikey rayda sayı yerine küçük nokta
        Rectangle {
            visible: btn.badge !== "" && tray.vertical
            anchors { right: parent.right; top: parent.top; rightMargin: 3; topMargin: 3 }
            width: 5; height: 5; radius: 3
            color: tray.active
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            onClicked: btn.kind === "idle" ? tray.sh.toggleIdle() : tray.sh.togglePanel(btn.kind, tray.output)
        }
    }

    // Compact kipinde sessiz düğmeleri açıp kapatan düğme
    Item {
        id: toggle
        visible: tray.compact && tray.showToggle && !tray.vertical
        width: visible ? Math.max(22, tray.cell - 4) : 0
        height: visible ? tray.cell : 0

        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            radius: Math.min(width, height) / 2
            color: toggleMa.containsMouse ? tray.hoverBg : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Text {
            anchors.centerIn: parent
            text: tray.expanded ? "\u{F0142}" : "\u{F0141}"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: tray.sh.b.fontPx + 1
            color: tray.expanded ? tray.active : tray.fg
            opacity: tray.expanded || toggleMa.containsMouse ? 0.95 : 0.55
        }
        MouseArea {
            id: toggleMa
            anchors.fill: parent
            hoverEnabled: true
            onClicked: tray.expanded = !tray.expanded
        }
    }

    Btn { kind: "idle"; glyph: "\u{F0176}" }
    Btn {
        kind: "net"
        glyph: tray.sh.net.type === "wifi" ? "\u{F05A9}" : tray.sh.net.type === "ethernet" ? "\u{F0200}" : "\u{F05AA}"
        alert: tray.sh.net.type === ""
    }
    Btn {
        kind: "drive"
        glyph: tray.sh.driveBad ? "\u{F09E0}" : tray.sh.driveBusy ? "\u{F063F}" : "\u{F0160}"
        alert: tray.sh.driveBad
        noteworthy: tray.sh.driveBusy
    }
    Btn { kind: "send"; glyph: "\u{F09D5}"; alert: false; opacity: tray.sh.phone.reachable ? 1 : 0.55 }
    Btn {
        kind: "update"
        glyph: tray.sh.updateBad ? "\u{F0028}" : tray.sh.updateBusy ? "\u{F06B0}" : "\u{F03D7}"
        badge: tray.sh.updateCount > 0 ? String(tray.sh.updateCount) : ""
        alert: tray.sh.updateBad
        noteworthy: tray.sh.updateBusy
    }
    Btn { kind: "theme"; glyph: "\u{F03D8}"; always: true }
    Btn {
        kind: "notif"
        glyph: tray.sh.notifPaused ? "\u{F009B}" : "\u{F009A}"
        badge: tray.sh.notifCount > 0 ? String(tray.sh.notifCount) : ""
        always: true
        noteworthy: tray.sh.notifPaused
    }
    Btn { kind: "power"; glyph: "\u{F011}"; always: true }
}
