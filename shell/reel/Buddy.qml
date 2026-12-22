import QtQuick
import Quickshell.Wayland
import qs
import qs.parts

// Tiny companion that hops along the strip to the focused window.
// Naps when you're away, dances to music. Every animation is short, then it stops.
Item {
    id: bud
    property real targetX: 0
    property bool asleep: idle.isIdle && !Ui.playing
    property bool dancing: Ui.playing && !walking
    property bool walking: false
    property bool happy: false
    width: Anime.chibi ? 48 : 26; height: Anime.chibi ? 56 : 22
    readonly property int dir: targetX >= x + width / 2 ? 1 : -1
    property int face: 1

    IdleMonitor { id: idle; timeout: 75; respectInhibitors: false }

    onTargetXChanged: go.restart()
    Component.onCompleted: x = targetX - width / 2
    Timer { id: go; interval: 60; onTriggered: bud.step() }
    function step() {
        let goal = targetX - width / 2, d = goal - x;
        if (Math.abs(d) < 2) { walking = false; return; }
        if (hop.running) return;
        walking = true;
        face = d > 0 ? 1 : -1;
        let stride = Math.max(26, Math.min(90, Math.abs(d) / 3));
        move.to = Math.abs(d) <= stride * 1.3 ? goal : x + Math.sign(d) * stride;
        hop.restart();
    }
    SequentialAnimation {
        id: hop
        ParallelAnimation {
            NumberAnimation { id: move; target: bud; property: "x"; duration: 170; easing.type: Easing.InOutSine }
            SequentialAnimation {
                NumberAnimation { target: body; property: "lift"; to: 9; duration: 85; easing.type: Easing.OutQuad }
                NumberAnimation { target: body; property: "lift"; to: 0; duration: 85; easing.type: Easing.InQuad }
            }
            SequentialAnimation {
                NumberAnimation { target: body; property: "squash"; to: 1.14; duration: 85 }
                NumberAnimation { target: body; property: "squash"; to: 0.84; duration: 85 }
            }
        }
        NumberAnimation { target: body; property: "squash"; to: 1; duration: 90 }
        onFinished: bud.step()
    }
    // Music: one little bop per beat
    Timer {
        running: bud.dancing && bud.visible; interval: 620; repeat: true
        onTriggered: { bop.restart(); if (Math.random() < 0.25) bud.face *= -1; }
    }
    SequentialAnimation {
        id: bop
        NumberAnimation { target: body; property: "squash"; to: 0.82; duration: 90; easing.type: Easing.OutQuad }
        NumberAnimation { target: body; property: "squash"; to: 1; duration: 200; easing.type: Easing.OutBack }
    }
    Timer {
        running: !bud.asleep && bud.visible; interval: 4200; repeat: true
        onTriggered: { interval = 3000 + Math.random() * 6000; blink.restart(); }
    }
    property real lid: 1
    SequentialAnimation {
        id: blink
        NumberAnimation { target: bud; property: "lid"; to: 0.1; duration: 60 }
        NumberAnimation { target: bud; property: "lid"; to: 1; duration: 90 }
    }
    function poke() { if (Anime.chibi) Anime.chat(); happy = true; calm.restart(); boing.restart(); heart.restart(); }
    Timer { id: calm; interval: 1400; onTriggered: bud.happy = false }
    SequentialAnimation {
        id: boing
        ParallelAnimation {
            NumberAnimation { target: body; property: "lift"; to: 20; duration: 170; easing.type: Easing.OutQuad }
            NumberAnimation { target: body; property: "rotation"; to: 360 * bud.face; duration: 380 }
            SequentialAnimation { PauseAnimation { duration: 190 } NumberAnimation { target: body; property: "lift"; to: 0; duration: 190; easing.type: Easing.InQuad } }
        }
        ScriptAction { script: { body.rotation = 0; bop.restart(); } }
    }

    Item {
        id: body
        property real lift: 0
        property real squash: 1
        width: 24; height: 18
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - lift + 1
        transform: Scale { origin.x: 12; origin.y: 18; yScale: bud.asleep ? 0.72 : body.squash; xScale: bud.asleep ? 1.12 : 2 - body.squash; Behavior on yScale { enabled: bud.asleep; NumberAnimation { duration: 400 } } }
        Chibi { visible: Anime.chibi; height: 58; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } mood: bud.happy || Anime.line !== "" && Anime.who === "strip" ? "happy" : bud.asleep || bud.lid < 0.5 ? "shut" : "open" }
        Item { visible: !Anime.chibi; anchors.fill: parent
        // ears
        Rectangle { x: 3; y: -3; width: 6; height: 8; radius: 3; rotation: -14; color: Theme.accent }
        Rectangle { x: 15; y: -3; width: 6; height: 8; radius: 3; rotation: 14; color: Theme.accent }
        Rectangle { width: 24; height: 18; topLeftRadius: 11; topRightRadius: 11; bottomLeftRadius: 7; bottomRightRadius: 7; color: Theme.accent }
        // eyes
        Repeater {
            model: 2
            Rectangle {
                required property int index
                x: (index ? 14 : 6.5) + bud.face * 1.5; y: 9 - height / 2
                width: bud.happy ? 4 : 3.4
                height: bud.asleep || bud.happy ? 1.6 : 5 * bud.lid
                radius: 2; color: Theme.inkAccent
            }
        }
        // cheeks
        Rectangle { x: 3 + bud.face; y: 11; width: 4; height: 2.6; radius: 1.3; color: Theme.warm; opacity: 0.9 }
        Rectangle { x: 17 + bud.face; y: 11; width: 4; height: 2.6; radius: 1.3; color: Theme.warm; opacity: 0.9 }
        }
    }
    Ico {
        id: hrt
        cp: 0xF02D1; size: 12; color: Theme.warm; x: 16; opacity: 0
        ParallelAnimation {
            id: heart
            NumberAnimation { target: hrt; property: "y"; from: 0; to: -20; duration: 800; easing.type: Easing.OutCubic }
            SequentialAnimation { NumberAnimation { target: hrt; property: "opacity"; to: 1; duration: 120 } PauseAnimation { duration: 300 } NumberAnimation { target: hrt; property: "opacity"; to: 0; duration: 380 } }
        }
    }
    Txt { visible: bud.asleep; text: "z z"; font.pixelSize: 11; weight: 700; color: Theme.dim; x: Anime.chibi ? 42 : 23; y: -8 }
    Timer { running: Anime.chibi && bud.visible && !bud.asleep; interval: 240000; repeat: true; onTriggered: Anime.chat() }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: bud.poke() }
}
