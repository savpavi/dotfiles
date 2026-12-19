// Bardan açılan panel: tema seçici, bildirim merkezi, güncellemeler, güç menüsü ve diğerleri.
// Aynı anda yalnız biri açıktır; fare panelden çıkınca kendiliğinden kapanır.
import QtQuick
import Quickshell

PopupWindow {
    id: pop
    required property var sh
    required property var win
    required property string output
    property bool rail: false

    readonly property var m: sh.m
    readonly property string kind: sh.panelKind
    readonly property int pad: 10
    readonly property int rowH: 30
    property int armed: -1 // güç menüsünde onay bekleyen satır

    anchor.window: win
    anchor.rect.x: rail ? win.width + 6 : win.width - implicitWidth - 8
    anchor.rect.y: rail ? win.height - implicitHeight - 8 : win.height + 6
    anchor.rect.width: 1
    anchor.rect.height: 1
    anchor.edges: Edges.Top | Edges.Left
    anchor.gravity: Edges.Bottom | Edges.Right

    // Açıkken boyutu değişen popup bozuk çiziliyor (dwl/wlroots); bu yüzden içerik
    // her değiştiğinde popup kapanır, yeni boyutu alır ve yeniden açılır.
    readonly property bool wanted: kind !== "" && sh.panelScreen === output
    readonly property int wantW: kind === "notif" ? 380
        : kind === "drive" || kind === "send" || kind === "net" || kind === "update" || kind === "ai" ? 320 : 260
    readonly property int wantH: body.implicitHeight + 2 * pad
    property bool settled: false
    property int w: 260
    property int h: 100

    visible: wanted && settled
    color: "transparent"
    implicitWidth: w
    implicitHeight: h

    function resettle() {
        if (wanted && settled && w === wantW && h === wantH)
            return;
        settled = false;
        settle.restart();
    }
    onWantedChanged: { armed = -1; Qt.callLater(resettle); }
    onKindChanged: { armed = -1; Qt.callLater(resettle); }
    onWantWChanged: Qt.callLater(resettle)
    onWantHChanged: Qt.callLater(resettle)
    Timer {
        id: settle
        interval: 40
        onTriggered: {
            pop.w = pop.wantW;
            pop.h = pop.wantH;
            pop.settled = pop.wanted;
        }
    }

    component Label: Text {
        color: pop.m.text
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 13
        elide: Text.ElideRight
    }
    component Entry: Rectangle {
        id: entry
        property string text: ""
        property string hint: ""
        property bool marked: false
        property color swatch: "transparent"
        signal activated()

        width: body.width
        height: pop.rowH
        radius: Math.min(pop.m.radius, 8)
        color: hover.hovered ? pop.m.selBg : "transparent"

        Rectangle {
            id: sw
            visible: entry.swatch.a > 0
            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
            width: 10; height: 10
            color: entry.swatch
            border.width: 1
            border.color: hover.hovered ? pop.m.selText : pop.m.text
        }
        Label {
            anchors { left: sw.visible ? sw.right : parent.left; leftMargin: 8; right: tail.left; rightMargin: 6
                      verticalCenter: parent.verticalCenter }
            text: entry.text
            font.bold: entry.marked
            color: hover.hovered ? pop.m.selText : pop.m.text
        }
        Label {
            id: tail
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            text: entry.hint
            color: hover.hovered ? pop.m.selText : pop.m.match
        }
        HoverHandler { id: hover }
        TapHandler { onTapped: entry.activated() }
    }
    component Rule: Rectangle {
        width: body.width
        height: 1
        color: pop.m.border
        opacity: 0.5
    }

    Rectangle {
        anchors.fill: parent
        color: pop.m.bg
        border.width: pop.m.borderpx
        border.color: pop.m.border
        radius: pop.m.radius

        HoverHandler {
            id: inside
            onHoveredChanged: hovered ? leave.stop() : leave.restart()
        }
        Timer { id: leave; interval: 900; onTriggered: pop.sh.closePanel() }

        Column {
            id: body
            x: pop.pad
            y: pop.pad
            width: parent.width - 2 * pop.pad
            spacing: 2

            // --- Tema ---
            Repeater {
                model: pop.kind === "theme" ? pop.sh.themeData.themes : []
                Entry {
                    required property var modelData
                    text: modelData.name
                    marked: modelData.active
                    hint: modelData.active ? "etkin" : ""
                    swatch: modelData.accent
                    onActivated: pop.sh.applyTheme(modelData.id)
                }
            }
            Rule { visible: pop.kind === "theme" }
            Entry {
                visible: pop.kind === "theme"
                text: "Duvar kağıdı: sonraki"
                onActivated: pop.sh.wall("next")
            }
            Entry {
                visible: pop.kind === "theme"
                text: pop.sh.themeData.wallOff ? "Hareketli duvarı aç" : "Hareketli duvarı kapat"
                onActivated: pop.sh.wall("toggle")
            }

            // --- Bildirimler ---
            Item {
                visible: pop.kind === "notif"
                width: body.width
                height: pop.rowH
                Label {
                    anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                    text: "Bildirimler"
                    font.bold: true
                }
                Label {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    text: pop.sh.notifs.length ? pop.sh.notifs.length + " kayıt" : ""
                    color: pop.m.match
                }
            }
            Repeater {
                model: pop.kind === "notif" ? pop.sh.notifs : []
                Rectangle {
                    id: note
                    required property var modelData
                    width: body.width
                    height: noteCol.implicitHeight + 12
                    radius: Math.min(pop.m.radius, 8)
                    color: noteHover.hovered ? pop.m.selBg : "transparent"

                    Column {
                        id: noteCol
                        x: 8; y: 6
                        width: parent.width - 16
                        spacing: 1
                        Label {
                            width: parent.width
                            text: note.modelData.summary
                            font.bold: true
                            color: noteHover.hovered ? pop.m.selText : pop.m.text
                        }
                        Label {
                            visible: text !== ""
                            width: parent.width
                            text: note.modelData.body
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            font.pixelSize: 12
                            color: noteHover.hovered ? pop.m.selText : pop.m.text
                            opacity: 0.8
                        }
                        Label {
                            width: parent.width
                            text: note.modelData.app
                            font.pixelSize: 11
                            color: noteHover.hovered ? pop.m.selText : pop.m.match
                        }
                    }
                    HoverHandler { id: noteHover }
                    TapHandler { onTapped: pop.sh.removeNotif(note.modelData.id) }
                }
            }
            Label {
                visible: pop.kind === "notif" && pop.sh.notifs.length === 0
                width: body.width
                height: pop.rowH
                leftPadding: 8
                verticalAlignment: Text.AlignVCenter
                text: "Bildirim yok"
                opacity: 0.6
            }
            Rule { visible: pop.kind === "notif" }
            Entry {
                visible: pop.kind === "notif"
                text: pop.sh.notifPaused ? "Sessiz modu kapat" : "Sessiz mod"
                hint: pop.sh.notifPaused ? "açık" : ""
                onActivated: pop.sh.toggleNotifPause()
            }
            Entry {
                visible: pop.kind === "notif" && pop.sh.notifs.length > 0
                text: "Tümünü temizle"
                onActivated: pop.sh.clearNotifs()
            }

            // --- AI kullanımı ---
            Item {
                visible: pop.kind === "ai"
                width: body.width
                height: pop.rowH
                Label {
                    anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                    text: "AI kullanımı"
                    font.bold: true
                }
                Label {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    color: pop.m.match
                    text: pop.sh.aiBusy ? "yenileniyor…"
                        : pop.sh.aiBarProviders.length > 0 ? pop.sh.aiBarProviders.length + " aktif" : ""
                }
            }
            Repeater {
                model: pop.kind === "ai" ? pop.sh.aiPanelProviders : []
                Column {
                    id: aiProv
                    required property var modelData
                    required property int index
                    readonly property int maxPct: pop.sh.providerMax(modelData)
                    width: body.width
                    spacing: 2

                    Rule { visible: aiProv.index > 0 }

                    Item {
                        width: aiProv.width
                        height: 26
                        ProviderIcon {
                            id: provIco
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            provider: aiProv.modelData.id
                            size: 13
                            color: aiProv.maxPct >= 80 ? pop.m.match : pop.m.text
                            opacity: aiProv.modelData.status === "ok" && !aiProv.modelData.stale ? 1.0 : 0.65
                        }
                        Label {
                            anchors { left: provIco.right; leftMargin: 6; right: provMeta.left; rightMargin: 6
                                      verticalCenter: parent.verticalCenter }
                            text: aiProv.modelData.name
                            font.bold: true
                            opacity: aiProv.modelData.status === "ok" ? 1.0 : 0.7
                        }
                        Label {
                            id: provMeta
                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            font.pixelSize: 11
                            color: aiProv.modelData.stale || aiProv.modelData.status === "error" ? pop.m.match : pop.m.text
                            opacity: aiProv.modelData.stale || aiProv.modelData.status === "error" ? 1.0 : 0.65
                            text: aiProv.modelData.stale ? "eski veri"
                                : aiProv.modelData.status === "unauthenticated"
                                    ? (aiProv.modelData.hint || "oturum yok")
                                : aiProv.modelData.status === "error" ? "hata"
                                : (aiProv.modelData.plan || "")
                        }
                    }

                    Repeater {
                        model: aiProv.modelData.status === "ok" ? (aiProv.modelData.windows || []) : []
                        Item {
                            id: lim
                            required property var modelData
                            readonly property int pct: pop.sh.windowPct(modelData)
                            readonly property string resetStr: pop.sh.resetText(modelData)
                            readonly property string detailStr: modelData.detail || ""
                            readonly property bool hasFooter: resetStr !== "" || detailStr !== ""
                            width: aiProv.width
                            height: hasFooter ? 44 : 30

                            Label {
                                x: 8; y: 2
                                font.pixelSize: 12
                                text: lim.modelData.label
                                opacity: 0.9
                            }
                            Label {
                                anchors { right: parent.right; rightMargin: 8 }
                                y: 2
                                font.pixelSize: 12
                                text: "%" + lim.pct
                                font.bold: true
                                color: lim.pct >= 80 ? pop.m.match : pop.m.text
                            }
                            Rectangle {
                                x: 8; y: 21
                                width: parent.width - 16; height: 4
                                color: "transparent"
                                border.width: 1
                                border.color: pop.m.border
                                Rectangle {
                                    width: parent.width * Math.min(100, lim.pct) / 100
                                    height: parent.height
                                    color: lim.pct >= 80 ? pop.m.match : pop.m.text
                                }
                            }
                            Label {
                                visible: lim.resetStr !== ""
                                x: 8; y: 28
                                font.pixelSize: 11
                                opacity: 0.7
                                text: "sıfırlanma: " + lim.resetStr
                            }
                            Label {
                                visible: lim.detailStr !== ""
                                anchors { right: parent.right; rightMargin: 8 }
                                y: 28
                                font.pixelSize: 11
                                opacity: 0.7
                                text: lim.detailStr
                            }
                        }
                    }

                    Label {
                        visible: aiProv.modelData.status === "unauthenticated"
                        width: aiProv.width
                        height: 20
                        leftPadding: 8
                        verticalAlignment: Text.AlignVCenter
                        font.pixelSize: 11
                        opacity: 0.6
                        text: "Oturum açılmadı"
                    }
                    Label {
                        visible: aiProv.modelData.status === "error"
                        width: aiProv.width
                        height: 20
                        leftPadding: 8
                        verticalAlignment: Text.AlignVCenter
                        font.pixelSize: 11
                        color: pop.m.match
                        text: "Veri alınamadı"
                    }
                }
            }
            Label {
                visible: pop.kind === "ai" && pop.sh.aiPanelProviders.length === 0
                width: body.width
                height: pop.rowH
                leftPadding: 8
                verticalAlignment: Text.AlignVCenter
                text: "Yapılandırılmış sağlayıcı yok"
                opacity: 0.6
            }
            Rule { visible: pop.kind === "ai" }
            Entry {
                visible: pop.kind === "ai"
                text: "Şimdi yenile"
                hint: pop.sh.aiBusy ? "…" : ""
                onActivated: pop.sh.refreshAi(true)
            }

            // --- Ağ ---
            Item {
                visible: pop.kind === "net"
                width: body.width
                height: pop.rowH
                Label {
                    anchors { left: parent.left; leftMargin: 8; right: netState.left; rightMargin: 6
                              verticalCenter: parent.verticalCenter }
                    text: pop.sh.net.name !== "" ? pop.sh.net.name : "Ağ"
                    font.bold: true
                }
                Label {
                    id: netState
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    color: pop.m.match
                    text: pop.sh.net.type === "ethernet" ? "kablolu" : pop.sh.net.type === "wifi" ? "kablosuz" : "bağlı değil"
                }
            }
            Repeater {
                model: pop.kind === "net" ? [
                    { k: "IP", v: pop.sh.net.ip !== "" ? pop.sh.net.ip : "yok" },
                    { k: "Tailscale", v: pop.sh.net.tailscale === "Running" ? "açık"
                        : pop.sh.net.tailscale === "" ? "bilinmiyor" : "kapalı" }
                ] : []
                Item {
                    id: netRow
                    required property var modelData
                    width: body.width
                    height: 24
                    Label {
                        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                        text: netRow.modelData.k
                        font.pixelSize: 12
                        opacity: 0.8
                    }
                    Label {
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        text: netRow.modelData.v
                        font.pixelSize: 12
                    }
                }
            }

            // --- Google Drive ---
            Item {
                visible: pop.kind === "drive"
                width: body.width
                height: pop.rowH
                Label {
                    anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                    text: "Google Drive"
                    font.bold: true
                }
                Label {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    color: pop.m.match
                    text: !pop.sh.drive.active ? "kapalı"
                        : !pop.sh.drive.mounted ? "bağlı değil"
                        : pop.sh.drive.errored > 0 ? pop.sh.drive.errored + " hata"
                        : pop.sh.drive.uploading + pop.sh.drive.queued > 0
                            ? (pop.sh.drive.uploading + pop.sh.drive.queued) + " yükleniyor"
                        : "güncel"
                }
            }
            Repeater {
                model: pop.kind === "drive" ? pop.sh.drive.syncs : []
                Item {
                    id: syncRow
                    required property var modelData
                    width: body.width
                    height: 24
                    Label {
                        anchors { left: parent.left; leftMargin: 8; right: syncState.left; rightMargin: 6
                                  verticalCenter: parent.verticalCenter }
                        text: "senkron: " + syncRow.modelData.name
                        font.pixelSize: 12
                        opacity: 0.8
                    }
                    Label {
                        id: syncState
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        font.pixelSize: 12
                        color: pop.m.match
                        text: syncRow.modelData.state === "running" ? "sürüyor"
                            : syncRow.modelData.state === "error" ? "hata"
                            : syncRow.modelData.lastOk
                                ? Qt.formatTime(new Date(syncRow.modelData.lastOk * 1000), "HH:mm") + " tamam"
                            : syncRow.modelData.state
                    }
                }
            }
            Label {
                visible: pop.kind === "drive" && pop.sh.drive.lastError !== ""
                width: body.width
                leftPadding: 8
                rightPadding: 8
                wrapMode: Text.Wrap
                maximumLineCount: 3
                font.pixelSize: 12
                text: pop.sh.drive.lastError
                color: pop.m.match
            }
            Rule { visible: pop.kind === "drive" }
            Entry {
                visible: pop.kind === "drive"
                text: "Klasörü aç"
                onActivated: { pop.sh.closePanel(); pop.sh.driveCmd(["open"]); }
            }
            Entry {
                visible: pop.kind === "drive"
                text: "Web'de aç"
                onActivated: { pop.sh.closePanel(); pop.sh.driveCmd(["web"]); }
            }
            Entry {
                visible: pop.kind === "drive"
                text: "Şimdi senkronla"
                onActivated: pop.sh.driveCmd(["sync"])
            }
            Entry {
                visible: pop.kind === "drive"
                text: "Bağlantıyı yenile"
                onActivated: pop.sh.driveCmd(["restart"])
            }

            // --- Telefona gönder ---
            Item {
                visible: pop.kind === "send"
                width: body.width
                height: pop.rowH
                Label {
                    anchors { left: parent.left; leftMargin: 8; right: phoneState.left; rightMargin: 6
                              verticalCenter: parent.verticalCenter }
                    text: pop.sh.phone.device !== "" ? pop.sh.phone.device : "Telefon"
                    font.bold: true
                }
                Label {
                    id: phoneState
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    color: pop.m.match
                    text: pop.sh.phone.reachable ? "bağlı" : pop.sh.phone.paired ? "ulaşılamıyor" : "eşleşmemiş"
                }
            }
            Rule { visible: pop.kind === "send" }
            Entry {
                visible: pop.kind === "send"
                text: "Dosya gönder (KDE Connect)"
                onActivated: pop.sh.sendCmd([])
            }
            Entry {
                visible: pop.kind === "send"
                text: "LocalSend'i aç"
                onActivated: pop.sh.sendCmd(["localsend"])
            }

            // --- Güncellemeler (bin/dot-update) ---
            Item {
                visible: pop.kind === "update"
                width: body.width
                height: pop.rowH
                Label {
                    anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                    text: "Güncellemeler"
                    font.bold: true
                }
                Label {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    color: pop.m.match
                    text: pop.sh.updateBusy ? "taranıyor…"
                        : !pop.sh.updates ? "bilinmiyor"
                        : pop.sh.updates.error !== "" ? "tarama hatası"
                        : pop.sh.updateCount > 0 ? pop.sh.updateCount + " paket" : "güncel"
                }
            }
            Repeater {
                // Önce zararlı listesindekiler, sonra AUR paketleri; resmi depo yalnız sayı olarak.
                model: pop.kind === "update" && pop.sh.updates
                    ? pop.sh.updates.system.concat(pop.sh.updates.aur)
                        .filter(p => p.verdict !== "OK")
                        .sort((a, b) => (a.verdict === "FAIL" ? 0 : 1) - (b.verdict === "FAIL" ? 0 : 1))
                        .slice(0, 8)
                    : []
                Item {
                    id: updRow
                    required property var modelData
                    width: body.width
                    height: 24
                    Label {
                        anchors { left: parent.left; leftMargin: 8; right: updTag.left; rightMargin: 6
                                  verticalCenter: parent.verticalCenter }
                        text: updRow.modelData.name + "  " + updRow.modelData.new
                        font.pixelSize: 12
                        font.bold: updRow.modelData.verdict === "FAIL"
                        color: updRow.modelData.verdict === "FAIL" ? pop.m.match : pop.m.text
                    }
                    Label {
                        id: updTag
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        font.pixelSize: 12
                        color: pop.m.match
                        text: updRow.modelData.verdict === "FAIL" ? "zararlı listesinde" : "AUR · incele"
                    }
                }
            }
            Repeater {
                model: pop.kind === "update" && pop.sh.updates ? [
                    { k: "Resmi depo", v: pop.sh.updates.system.length + " paket" },
                    { k: "AUR", v: pop.sh.updates.aur.length + " paket" },
                    { k: "Zararlı listesi", v: pop.sh.updates.list.degraded
                        ? "güvenilmez" : pop.sh.updates.list.count + " ad · " + pop.sh.updates.list.date },
                    { k: "Son tarama", v: Qt.formatTime(new Date(pop.sh.updates.checked * 1000), "HH:mm") }
                ] : []
                Item {
                    id: updInfo
                    required property var modelData
                    width: body.width
                    height: 22
                    Label {
                        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                        text: updInfo.modelData.k
                        font.pixelSize: 12
                        opacity: 0.8
                    }
                    Label {
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        text: updInfo.modelData.v
                        font.pixelSize: 12
                    }
                }
            }
            Label {
                // Tarama hatası ya da listenin neden güvenilmediği
                visible: pop.kind === "update" && pop.sh.updates !== null
                    && (pop.sh.updates.error !== "" || pop.sh.updates.list.degraded)
                width: body.width
                leftPadding: 8
                rightPadding: 8
                wrapMode: Text.Wrap
                maximumLineCount: 3
                font.pixelSize: 12
                color: pop.m.match
                text: !pop.sh.updates ? "" : pop.sh.updates.error !== "" ? pop.sh.updates.error : pop.sh.updates.list.reason
            }
            Rule { visible: pop.kind === "update" }
            Entry {
                visible: pop.kind === "update" && pop.sh.updateCount > 0
                text: pop.sh.updates && pop.sh.updates.fail > 0 ? "Terminalde incele (güncelleme durur)" : "Güncelle (terminalde)"
                onActivated: pop.sh.openUpdater()
            }
            Entry {
                visible: pop.kind === "update"
                text: "Şimdi denetle"
                hint: pop.sh.updateBusy ? "…" : ""
                onActivated: pop.sh.checkUpdates()
            }

            // --- Güç ---
            Entry {
                visible: pop.kind === "power"
                text: "Kilitle"
                onActivated: pop.sh.lockNow()
            }
            Repeater {
                model: pop.kind === "power" ? [
                    { label: "Oturumu kapat", cmd: ["pkill", "-TERM", "-x", "dwl"] },
                    { label: "Yeniden başlat", cmd: ["systemctl", "reboot"] },
                    { label: "Bilgisayarı kapat", cmd: ["systemctl", "poweroff"] }
                ] : []
                Entry {
                    required property var modelData
                    required property int index
                    text: pop.armed === index ? "Emin misin? Tekrar tıkla" : modelData.label
                    marked: pop.armed === index
                    onActivated: {
                        if (pop.armed === index) {
                            pop.sh.closePanel();
                            Quickshell.execDetached(modelData.cmd);
                        }
                        else
                            pop.armed = index;
                    }
                }
            }
        }
    }
}
