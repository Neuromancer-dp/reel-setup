import QtQuick
import Quickshell
import qs
import qs.parts

FocusScope {
    id: root
    focus: true
    property int shift: 0
    function opened() { shift = 0; Notes.unread = 0; }
    readonly property date first: new Date(Ui.now.getFullYear(), Ui.now.getMonth() + shift, 1)
    readonly property int lead: (first.getDay() + 6) % 7
    readonly property int days: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()
    Keys.onLeftPressed: shift--
    Keys.onRightPressed: shift++

    Column {
        id: cal
        width: 292; spacing: 8
        anchors.bottom: parent.bottom; anchors.bottomMargin: 6
        Row {
            spacing: 14
            Txt { text: Ui.now.getDate(); font.pixelSize: 76; weight: 780; round: 100; color: Theme.accent; lineHeight: 0.85 }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Txt { text: Qt.formatDate(Ui.now, "dddd"); font.pixelSize: Theme.title; weight: 680; round: 100 }
                Txt { text: Qt.formatDate(Ui.now, "MMMM yyyy"); color: Theme.dim }
            }
        }
        Item {
            width: parent.width; height: 34
            Txt { anchors.verticalCenter: parent.verticalCenter; x: 8; text: Qt.formatDate(root.first, root.shift === 0 ? "MMMM" : "MMMM yyyy"); weight: 650 }
            Row { anchors.right: parent.right; Btn { implicitHeight: 32; plain: true; icon: 0xF0141; onClicked: root.shift-- } Btn { implicitHeight: 32; plain: true; icon: 0xF0142; onClicked: root.shift++ } }
        }
        Grid {
            columns: 7
            Repeater { model: ["M", "T", "W", "T", "F", "S", "S"]; Txt { required property string modelData; width: 41; height: 24; horizontalAlignment: Text.AlignHCenter; text: modelData; font.pixelSize: Theme.small; color: Theme.faint } }
            Repeater {
                model: 42
                Item {
                    required property int index
                    readonly property int d: index - root.lead + 1
                    readonly property bool today: root.shift === 0 && d === Ui.now.getDate()
                    width: 41; height: 32
                    visible: d <= root.days || index < 35
                    Rectangle { anchors.centerIn: parent; width: 32; height: 30; radius: Theme.r(11); color: Theme.accent; visible: parent.today }
                    Txt { anchors.centerIn: parent; visible: parent.d > 0 && parent.d <= root.days; text: parent.d; weight: parent.today ? 750 : 480; color: parent.today ? Theme.inkAccent : index % 7 > 4 ? Theme.dim : Theme.text }
                }
            }
        }
    }
    Item {
        anchors { left: cal.right; right: parent.right; top: parent.top; bottom: parent.bottom; leftMargin: 22 }
        Item {
            id: nh
            width: parent.width; height: 40
            Txt { anchors.verticalCenter: parent.verticalCenter; text: Anime.t("Notifications", "お知らせ  Notifications"); font.pixelSize: 16; weight: 680 }
            Btn { anchors.right: parent.right; implicitHeight: 34; label: "Clear"; visible: Notes.all.length > 0; onClicked: Notes.clear() }
        }
        ListView {
            anchors { fill: parent; topMargin: 48 }
            clip: true; spacing: 8
            model: ScriptModel { values: Notes.all.slice().reverse() }
            delegate: Note { required property var modelData; width: ListView.view.width; note: modelData }
            displaced: Transition { NumberAnimation { properties: "y"; duration: 260; easing.type: Easing.OutCubic } }
        }
        Column {
            anchors.centerIn: parent; spacing: 6; visible: Notes.all.length === 0
            Ico { cp: 0xF0176; size: 34; color: Theme.accent; anchors.horizontalCenter: parent.horizontalCenter }
            Txt { text: Anime.t("All quiet", "静かだね…  All quiet"); weight: 650; font.pixelSize: 16; anchors.horizontalCenter: parent.horizontalCenter }
        }
    }
}
