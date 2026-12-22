import QtQuick
import qs
import qs.parts
Item {
    id: w
    readonly property string face: Ui.cfg.clockFace
    readonly property real h: Ui.now.getHours() % 12 + Ui.now.getMinutes() / 60
    readonly property real m: Ui.now.getMinutes()
    implicitWidth: face === "big" ? 340 : 260; implicitHeight: face === "big" ? 250 : 260
    Blob { visible: w.face !== "big"; anchors.fill: parent; lobes: 12; depth: 0.045; color: Theme.accentSoft }
    // hands
    Item {
        visible: w.face === "cookie"; anchors.fill: parent
        Repeater { model: 12
            Item { required property int index; anchors.centerIn: parent; height: 196; rotation: index * 30
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: index % 3 ? 5 : 8; height: width; radius: Theme.r(width / 2); color: Theme.inkSoft; opacity: index % 3 ? 0.4 : 0.9 } } }
        Txt { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 66 } text: Qt.formatDate(Ui.now, "ddd d"); weight: 680; font.pixelSize: 15; color: Theme.inkSoft; opacity: 0.8 }
        Rectangle { x: 130 - 9; y: 130 - 62; width: 18; height: 71; radius: Theme.r(9); color: Theme.accent; transform: Rotation { origin.x: 9; origin.y: 62; angle: w.h * 30; Behavior on angle { RotationAnimation { duration: 600; direction: RotationAnimation.Shortest; easing.type: Easing.OutBack } } } }
        Rectangle { x: 130 - 5; y: 130 - 88; width: 10; height: 93; radius: 5; color: Theme.inkSoft; transform: Rotation { origin.x: 5; origin.y: 88; angle: w.m * 6; Behavior on angle { RotationAnimation { duration: 600; direction: RotationAnimation.Shortest; easing.type: Easing.OutBack } } } }
        Rectangle { anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: Theme.surface }
    }
    // stacked digits in the cookie
    Column {
        visible: w.face === "digits"; anchors.centerIn: parent; spacing: -22
        Txt { text: Qt.formatDateTime(Ui.now, Ui.cfg.clock24 ? "HH" : "hh AP").slice(0, 2); font.pixelSize: 96; weight: 800; round: 100; color: Theme.accent; anchors.horizontalCenter: parent.horizontalCenter }
        Txt { text: Qt.formatDateTime(Ui.now, "mm"); font.pixelSize: 96; weight: 800; round: 100; color: Theme.inkSoft; anchors.horizontalCenter: parent.horizontalCenter }
    }
    // straight on the wallpaper
    Column {
        visible: w.face === "big"; anchors.centerIn: parent; spacing: -10
        Txt { text: Qt.formatDateTime(Ui.now, Ui.cfg.clock24 ? "HH:mm" : "h:mm"); font.pixelSize: 128; weight: 780; round: 100; color: Theme.onWall; style: Text.Raised; styleColor: "#30000000"; anchors.horizontalCenter: parent.horizontalCenter }
        Txt { text: Qt.formatDate(Ui.now, "dddd, d MMMM"); font.pixelSize: 26; weight: 600; color: Theme.onWallAccent; style: Text.Raised; styleColor: "#30000000"; anchors.horizontalCenter: parent.horizontalCenter }
    }
}
