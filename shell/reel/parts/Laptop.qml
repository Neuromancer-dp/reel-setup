import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs
// This computer, cut out, with your wallpaper on its screen. A drawn one stands in when there is no picture.
Item {
    id: l
    property string path: ""
    property var hole: null          // left, top, right, bottom as fractions of the picture
    property bool awake: false
    readonly property bool real: pic.status === Image.Ready
    readonly property var h: real ? hole : [0.115, 0.04, 0.885, 0.735]
    implicitHeight: width * (real ? pic.implicitHeight / pic.implicitWidth : 0.7)
    // the screen
    Rectangle {
        visible: l.h !== null
        x: l.h ? l.width * l.h[0] - 1 : 0; y: l.h ? l.height * l.h[1] - 1 : 0
        width: l.h ? l.width * (l.h[2] - l.h[0]) + 2 : 0; height: l.h ? l.height * (l.h[3] - l.h[1]) + 2 : 0
        color: "#08090c"; clip: true; z: l.real ? 0 : 2
        Item {
            anchors.fill: parent; opacity: l.awake ? 1 : 0; scale: l.awake ? 1 : 1.12
            Behavior on opacity { NumberAnimation { duration: 700 } }
            Behavior on scale { NumberAnimation { duration: 1100; easing.type: Easing.OutCubic } }
            Image { anchors.fill: parent; source: Ui.fileUrl(Theme.wallpaper); fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 900 }
            Txt { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: parent.height * 0.13 } text: Qt.formatDateTime(Ui.now, Ui.cfg.clock24 ? "HH:mm" : "h:mm"); font.pixelSize: parent.height * 0.24; weight: 780; round: 100; color: "white"; style: Text.Raised; styleColor: "#40000000" }
            Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: parent.height * 0.03 } width: parent.width * 0.34; height: parent.height * 0.075; radius: Theme.r(height / 2); color: Theme.alpha(Theme.surface, 0.8)
                Row { anchors.centerIn: parent; spacing: parent.height * 0.35; Repeater { model: [Theme.accentSoft, Theme.accent, Theme.cardHi, Theme.warm]; Rectangle { required property var modelData; required property int index; width: height * (index === 1 ? 2.4 : 1); height: l.height * 0.022; radius: Theme.r(height / 2); color: modelData } } } }
        }
        // a soft reflection
        Rectangle { width: parent.width * 0.5; height: parent.height * 2; x: parent.width * 0.62; y: -parent.height * 0.5; rotation: 24; color: "white"; opacity: 0.045 }
    }
    Image { id: pic; anchors.fill: parent; source: Ui.fileUrl(l.path); smooth: true; mipmap: true; asynchronous: true; cache: false; z: 1; fillMode: Image.PreserveAspectFit }
    // the drawn one
    Item {
        anchors.fill: parent; visible: !l.real; z: 1
        Rectangle { x: parent.width * 0.09; width: parent.width * 0.82; height: parent.height * 0.8; radius: Theme.r(14); color: Theme.cardHi; border.width: 1; border.color: Theme.line }
        Rectangle { y: parent.height * 0.8; width: parent.width; height: parent.height * 0.08; topLeftRadius: 4; topRightRadius: 4; bottomLeftRadius: 18; bottomRightRadius: 18; color: Theme.line
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: parent.width * 0.16; height: 6; bottomLeftRadius: 6; bottomRightRadius: 6; color: Theme.faint } }
    }
}
