import QtQuick
import Quickshell
import qs
import qs.parts

FocusScope {
    id: root
    focus: true
    property string replying: ""
    function opened() { replying = ""; Mobile.send({ do: "find" }); }

    // not there yet
    Column {
        anchors.centerIn: parent; spacing: 10; visible: !Mobile.here
        Blob { width: 110; height: 110; lobes: 8; depth: 0.07; color: Theme.accentSoft; anchors.horizontalCenter: parent.horizontalCenter; Ico { anchors.centerIn: parent; cp: 0xF011C; size: 48; color: Theme.inkSoft } }
        Txt { anchors.horizontalCenter: parent.horizontalCenter; text: Mobile.d.paired ? Mobile.d.name + " isn't nearby" : Mobile.d.running ? "No phone paired" : "KDE Connect isn't running"; font.pixelSize: 20; weight: 700; round: 100 }
        Txt { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.dim; text: Mobile.d.paired ? "Join the same Wi-Fi and open KDE Connect on it" : Mobile.d.running ? "Pair it from the KDE Connect app" : "It connects your phone to this laptop" }
        Btn { anchors.horizontalCenter: parent.horizontalCenter; on: true; label: Mobile.d.running ? (Mobile.d.paired ? "Look again" : "Open KDE Connect") : "Start it"
            onClicked: { if (!Mobile.d.running) Mobile.send({ do: "start" }); else if (Mobile.d.paired) { Mobile.send({ do: "find" }); Mobile.say("Looking"); } else { Quickshell.execDetached(["kdeconnect-app"]); Ui.close(); } } }
    }

    Item {
        anchors.fill: parent; visible: Mobile.here
        // the phone, filled up to its battery level
        Rectangle {
            id: body
            x: 6; y: 6; width: 136; height: 268; radius: Theme.r(28); color: Theme.card; border.width: 3; border.color: Theme.alpha(Theme.text, 0.25); clip: true
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 9 }
                height: Math.max(36, (parent.height - 18) * Mobile.charge / 100); radius: Theme.r(20)
                color: Mobile.d.charging ? Theme.warm : Mobile.charge <= 15 ? Theme.bad : Theme.accent
                Behavior on height { NumberAnimation { duration: 900; easing.type: Easing.OutBack } }
            }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 2; color: Theme.alpha(Theme.bg, 0.35) }
            Rectangle { x: parent.width / 2 - 5; y: 18; width: 10; height: 10; radius: 5; color: Theme.bg }
            Column { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 78
                Txt { anchors.horizontalCenter: parent.horizontalCenter; text: Mobile.charge + "%"; font.pixelSize: 32; weight: 780; round: 100; color: Mobile.charge > 12 ? Theme.inkAccent : Theme.text }
                Txt { anchors.horizontalCenter: parent.horizontalCenter; visible: Mobile.d.charging === true; text: "Charging"; font.pixelSize: 12; weight: 650; color: Theme.inkAccent } }
        }
        Column {
            x: 6; y: 286; width: 200
            Txt { width: 150; text: Mobile.d.name || ""; font.pixelSize: 16; weight: 700; round: 100 }
            Txt { width: 150; text: Mobile.said || "Connected"; color: Mobile.said ? Theme.accent : Theme.dim }
        }
        Column {
            anchors { left: body.right; leftMargin: 20; right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: 6 }
            spacing: 10
            Grid {
                id: acts
                width: parent.width; columns: 2; spacing: 8
                component Act: Btn { width: (acts.width - 8) / 2; implicitHeight: 52 }
                Act { icon: 0xF048A; label: "Send files"; on: true; onClicked: { Mobile.pickFiles(); Ui.close(); } }
                Act { icon: 0xF0147; label: "Send clipboard"; onClicked: Mobile.send({ do: "clipboard" }) }
                Act { icon: 0xF024B; label: "Browse files"; onClicked: { Mobile.send({ do: "browse" }); } }
                Act { icon: 0xF009E; label: "Make it ring"; onClicked: Mobile.ring() }
            }
            Rectangle {
                visible: !!Mobile.d.title; width: parent.width; height: 58; radius: Theme.r(20); color: Theme.card
                Column { anchors { left: parent.left; leftMargin: 16; right: mb.left; verticalCenter: parent.verticalCenter }
                    Txt { width: parent.width; text: Mobile.d.title || ""; weight: 650 } Txt { width: parent.width; text: Mobile.d.artist || ""; font.pixelSize: 12; color: Theme.dim } }
                Row { id: mb; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    Btn { icon: Mobile.d.playing ? 0xF03E4 : 0xF040A; plain: true; onClicked: Mobile.send({ do: "media", action: "PlayPause" }) } Btn { icon: 0xF04AD; plain: true; onClicked: Mobile.send({ do: "media", action: "Next" }) } }
            }
            Txt { text: Mobile.notes.length ? "On your phone" : ""; visible: text !== ""; font.pixelSize: 15; weight: 680; topPadding: 2 }
            ListView {
                id: nl
                width: parent.width; height: Math.max(0, parent.height - y); clip: true; spacing: 8
                model: ScriptModel { objectProp: "id"; values: Mobile.notes }
                delegate: Rectangle {
                    id: n
                    required property var modelData
                    readonly property bool answering: root.replying === modelData.id
                    width: ListView.view.width; height: nc.implicitHeight + 22; radius: Theme.r(18); color: Theme.card
                    Rounded { id: pic; x: 12; y: 12; width: 34; height: 34; radius: Theme.r(11); decode: 80; color: Theme.accentSoft; source: Ui.fileUrl(n.modelData.icon); Ico { anchors.centerIn: parent; cp: 0xF009A; size: 17; color: Theme.inkSoft; visible: n.modelData.icon === "" } }
                    Column {
                        id: nc
                        anchors { left: pic.right; leftMargin: 12; right: parent.right; rightMargin: 12; top: parent.top; topMargin: 10 } spacing: 2
                        Txt { width: parent.width - 66; text: n.modelData.app; font.pixelSize: 12; weight: 600; color: Theme.accent }
                        Txt { width: parent.width; visible: text !== ""; text: n.modelData.title; weight: 650 }
                        Txt { width: parent.width; visible: text !== ""; text: n.modelData.text; color: Theme.dim; wrapMode: Text.Wrap; maximumLineCount: 3 }
                        Field { width: parent.width; visible: n.answering; implicitHeight: 40; color: Theme.cardHi; icon: 0xF045A; hint: "Reply"; onVisibleChanged: if (visible) input.forceActiveFocus()
                            onAccepted: { if (text.trim() !== "") Mobile.send({ do: "reply", id: n.modelData.reply, text: text.trim() }); text = ""; root.replying = ""; } }
                    }
                    Row { anchors { right: parent.right; top: parent.top; margins: 6 }
                        Btn { implicitHeight: 28; iconSize: 14; plain: true; icon: 0xF045A; visible: n.modelData.reply !== ""; onClicked: root.replying = n.answering ? "" : n.modelData.id }
                        Btn { implicitHeight: 28; iconSize: 14; plain: true; icon: 0xF0156; visible: n.modelData.closable; onClicked: Mobile.send({ do: "dismiss", id: n.modelData.id }) } }
                }
            }
        }
        Txt { visible: Mobile.notes.length === 0; x: body.width + 26 + (parent.width - body.width - 26 - width) / 2; y: 210; text: "No notifications on your phone"; color: Theme.faint }
    }
}
