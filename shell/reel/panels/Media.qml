import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs
import qs.parts

FocusScope {
    id: root
    readonly property var p: Ui.player
    focus: true
    Keys.onSpacePressed: if (p) p.togglePlaying()
    Keys.onLeftPressed: if (p && p.canGoPrevious) p.previous()
    Keys.onRightPressed: if (p && p.canGoNext) p.next()
    property real pos: 0
    Timer { running: root.visible && root.p !== null; interval: 500; repeat: true; triggeredOnStart: true; onTriggered: if (!seek.pressed && root.p) root.pos = root.p.position }
    function mmss(s) { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }

    Binding { target: Music; property: "panelOpen"; value: root.visible && root.enabled; restoreMode: Binding.RestoreNone }
    Component.onDestruction: Music.panelOpen = false

    ListView {
        id: words
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: base.top; bottomMargin: 6 }
        visible: Music.found; clip: true; spacing: 2
        model: Music.found ? Music.lines : []
        currentIndex: Music.idx
        highlightRangeMode: ListView.ApplyRange; preferredHighlightBegin: height * 0.36; preferredHighlightEnd: height * 0.36 + 40; highlightMoveDuration: 380
        delegate: Txt {
            id: ln
            required property var modelData
            required property int index
            readonly property bool now: index === Music.idx
            width: ListView.view.width; leftPadding: 8; rightPadding: 8; topPadding: 4; bottomPadding: 4
            text: modelData[1] || "♪"; wrapMode: Text.Wrap; font.pixelSize: 20; weight: now ? 760 : 600; round: 100
            color: now ? Theme.accent : Theme.text; opacity: now ? 1 : Math.max(0.18, 0.6 - Math.abs(index - Music.idx) * 0.12)
            Behavior on opacity { NumberAnimation { duration: 300 } }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Music.seek(ln.index) }
        }
    }

    Item {
    id: base
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    height: Math.min(parent.height, 236)
    Column {
        anchors.centerIn: parent; spacing: 8; visible: !root.p
        Ico { cp: 0xF075A; size: 42; color: Theme.accent; anchors.horizontalCenter: parent.horizontalCenter }
        Txt { text: Anime.t("Nothing playing", "音楽、かけて？"); font.pixelSize: Theme.title; weight: 650; anchors.horizontalCenter: parent.horizontalCenter }
        Txt { text: "Start something and it'll land here"; color: Theme.dim; anchors.horizontalCenter: parent.horizontalCenter }
    }
    Bars { visible: !!root.p && Ui.playing; anchors { left: art.right; right: parent.right; bottom: parent.bottom; leftMargin: 24; rightMargin: 8 } height: 70; opacity: 0.22 }
    Rounded {
        id: art
        visible: !!root.p
        width: 220; height: 220; anchors.verticalCenter: parent.verticalCenter
        decode: 440; radius: Theme.r(Ui.playing ? 34 : 110)
        source: root.p ? root.p.trackArtUrl : ""
        Behavior on radius { NumberAnimation { duration: 520; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
        Ico { anchors.centerIn: parent; cp: 0xF075A; size: 64; color: Theme.accent; visible: art.img.status !== Image.Ready }
        MouseArea { anchors.fill: parent; onClicked: if (root.p && root.p.canRaise) { root.p.raise(); Ui.close(); } }
    }
    Column {
        visible: !!root.p
        anchors { left: art.right; right: parent.right; leftMargin: 24; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 6
        Txt { width: parent.width; text: root.p ? root.p.identity : ""; font.pixelSize: Theme.small; weight: 600; color: Theme.accent }
        Txt { width: parent.width; text: root.p ? root.p.trackTitle : ""; font.pixelSize: Theme.title; weight: 720; round: 100; wrapMode: Text.Wrap; maximumLineCount: 2 }
        Txt { width: parent.width; text: root.p ? root.p.trackArtist : ""; color: Theme.dim }
        Item {
            width: parent.width; height: 34
            visible: root.p && root.p.lengthSupported && root.p.length > 0
            readonly property real f: root.p && root.p.length > 0 ? Math.min(1, root.pos / root.p.length) : 0
            id: prog
            Rectangle { y: 7; width: parent.width; height: 6; radius: 3; color: Theme.cardHi }
            Rectangle { y: 7; width: parent.width * prog.f; height: 6; radius: 3; color: Theme.accent }
            Rectangle { x: parent.width * prog.f - 2; y: 1; width: 4; height: 18; radius: 2; color: Theme.accent }
            Txt { y: 20; text: root.mmss(root.pos); font.pixelSize: Theme.small; color: Theme.faint }
            Txt { y: 20; anchors.right: parent.right; text: root.p ? root.mmss(root.p.length) : ""; font.pixelSize: Theme.small; color: Theme.faint }
            MouseArea {
                id: seek
                width: parent.width; height: 20
                enabled: root.p && root.p.canSeek
                onPositionChanged: (m) => root.pos = Math.max(0, Math.min(1, m.x / width)) * root.p.length
                onReleased: (m) => { root.pos = Math.max(0, Math.min(1, m.x / width)) * root.p.length; root.p.position = root.pos; }
            }
        }
        Row {
            spacing: 8; topPadding: 4
            Btn { icon: 0xF049D; plain: true; visible: root.p && root.p.shuffleSupported; on: root.p && root.p.shuffle; onClicked: root.p.shuffle = !root.p.shuffle }
            Btn { icon: 0xF04AE; enabled: root.p && root.p.canGoPrevious; onClicked: root.p.previous() }
            Btn { icon: Ui.playing ? 0xF03E4 : 0xF040A; on: true; implicitWidth: 64; onClicked: root.p.togglePlaying() }
            Btn { icon: 0xF04AD; enabled: root.p && root.p.canGoNext; onClicked: root.p.next() }
        }
    }
    }
}
