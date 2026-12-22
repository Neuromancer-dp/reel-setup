import QtQuick
import qs
import qs.parts
Panel {
    id: w
    property bool live: true
    readonly property var p: Ui.player
    property real f: 0
    implicitWidth: 420; implicitHeight: 172
    Timer { running: w.live && Ui.playing; interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: w.f = w.p && w.p.length > 0 ? Math.min(1, w.p.position / w.p.length) : 0 }
    Blob { x: 10; y: 10; width: 152; height: 152; lobes: 9; depth: 0.05 + Music.level * 0.05; turn: Music.turn; color: Theme.accent; opacity: Ui.playing ? 1 : 0.35; Behavior on opacity { NumberAnimation { duration: 300 } } }
    ShapedPic { id: art; x: 19; y: 19; width: 134; height: 134; lobes: 0; depth: 0; decode: 300; source: w.p ? w.p.trackArtUrl : "" }
    Ico { anchors.centerIn: art; visible: !art.ready; cp: 0xF075A; size: 44; color: Theme.inkSoft }
    Column {
        anchors { left: art.right; leftMargin: 24; right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
        spacing: 4
        Txt { width: parent.width; text: w.p ? w.p.trackTitle : "Nothing playing"; font.pixelSize: 18; weight: 720; round: 100 }
        Txt { width: parent.width; text: w.p ? w.p.trackArtist : "Put something on"; color: Theme.dim }
        Item { width: parent.width; height: 14; visible: w.p !== null && w.p.length > 0
            Rectangle { y: 6; width: parent.width; height: 5; radius: 3; color: Theme.alpha(Theme.text, 0.14) }
            Rectangle { y: 6; width: Math.max(5, parent.width * w.f); height: 5; radius: 3; color: Theme.accent } }
        Row { spacing: 6; topPadding: 4; visible: w.p !== null
            Btn { icon: 0xF04AE; plain: true; enabled: w.p && w.p.canGoPrevious; onClicked: w.p.previous() }
            Btn { icon: Ui.playing ? 0xF03E4 : 0xF040A; on: true; implicitWidth: 60; onClicked: w.p.togglePlaying() }
            Btn { icon: 0xF04AD; plain: true; enabled: w.p && w.p.canGoNext; onClicked: w.p.next() } }
    }
}
