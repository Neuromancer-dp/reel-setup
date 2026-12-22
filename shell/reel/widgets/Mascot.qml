import QtQuick
import qs
import qs.parts
Item {
    id: w
    property bool live: true
    property bool preview: false
    implicitWidth: 230; implicitHeight: 300
    property bool blink: false
    property bool happy: false
    readonly property bool sleepy: { let h = Ui.now.getHours(); return h >= 1 && h < 6 && !Ui.playing; }
    Bubble { id: bub; who: "desk"; big: true; visible: opacity > 0 && !w.preview; anchors.horizontalCenter: parent.horizontalCenter; y: 58 - height }
    Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 } width: 110; height: 14; radius: 7; color: "#000000"; opacity: 0.18 }
    Chibi {
        id: her
        height: 226; anchors.horizontalCenter: parent.horizontalCenter; y: 66
        mood: w.happy || bub.talking && !w.preview ? "happy" : w.blink || w.sleepy ? "shut" : "open"
        transform: Scale { id: sq; origin.x: her.width / 2; origin.y: her.height; xScale: 2 - yScale }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { w.happy = true; calm.restart(); jump.restart(); Anime.chat("desk"); } }
    }
    Timer { id: calm; interval: 1600; onTriggered: w.happy = false }
    Timer { running: w.live && !w.sleepy; interval: 4000; repeat: true; onTriggered: { interval = 2500 + Math.random() * 5000; w.blink = true; open.restart(); } }
    Timer { id: open; interval: 140; onTriggered: w.blink = false }
    Timer { running: w.live && !w.preview; interval: 420000; repeat: true; onTriggered: Anime.chat("desk") }
    // music: sways with the beat, using the visualiser's own rhythm
    rotation: Ui.playing && w.live ? Math.sin(Music.turn * 0.35) * 4 : 0
    transformOrigin: Item.Bottom
    SequentialAnimation {
        id: jump
        NumberAnimation { target: sq; property: "yScale"; to: 0.86; duration: 90 }
        ParallelAnimation { NumberAnimation { target: sq; property: "yScale"; to: 1.06; duration: 130 } NumberAnimation { target: her; property: "y"; to: 40; duration: 170; easing.type: Easing.OutQuad } }
        ParallelAnimation { NumberAnimation { target: her; property: "y"; to: 66; duration: 170; easing.type: Easing.InQuad } NumberAnimation { target: sq; property: "yScale"; to: 0.9; duration: 170 } }
        NumberAnimation { target: sq; property: "yScale"; to: 1; duration: 260; easing.type: Easing.OutBack }
    }
}
