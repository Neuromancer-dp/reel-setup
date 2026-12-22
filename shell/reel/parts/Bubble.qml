import QtQuick
import qs
// What the mascot is saying
Rectangle {
    id: b
    property bool big: false
    property string who: "strip"
    readonly property bool talking: Anime.line !== "" && Anime.who === who
    width: Math.max(j.implicitWidth, e.implicitWidth) + 32; height: col.implicitHeight + 18
    radius: Theme.r(18); color: "#fff7fa"; border.width: 2; border.color: Theme.accent
    opacity: talking ? 1 : 0; scale: talking ? 1 : 0.5; transformOrigin: Item.Bottom; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 160 } }
    Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack } }
    property string kj: ""
    property string ke: ""
    Connections { target: Anime; function onLineChanged() { if (Anime.line !== "") { b.kj = Anime.line; b.ke = Anime.sub; } } }
    Component.onCompleted: { kj = Anime.line; ke = Anime.sub; }
    Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: -5 } width: 12; height: 12; rotation: 45; color: b.color; border.width: 2; border.color: Theme.accent }
    Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 } width: 22; height: 8; color: b.color }
    Column { id: col; anchors.centerIn: parent
        Txt { id: j; anchors.horizontalCenter: parent.horizontalCenter; text: b.kj; round: 100; font.pixelSize: b.big ? 19 : 14; color: "#5a3a4e" }
        Txt { id: e; anchors.horizontalCenter: parent.horizontalCenter; text: b.ke; font.pixelSize: b.big ? 13 : 11; weight: 560; color: "#96708a" } }
}
