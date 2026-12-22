import QtQuick
import QtQuick.Effects
import qs
// A picture cut to a Blob shape. New pictures fade in over the old one.
Item {
    id: s
    property string source: ""
    property int lobes: 12
    property real depth: 0.05
    property real turn: 0
    property int decode: 512
    property bool flip: false
    readonly property bool ready: a.status === Image.Ready || b.status === Image.Ready
    onSourceChanged: { let n = flip ? a : b; n.source = source; if (source === "" || n.status === Image.Ready) flip = !flip; }
    component Pic: Image {
        anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: s.decode; sourceSize.height: s.decode
        onStatusChanged: if (status === Image.Ready && (s.flip ? this === a : this === b)) s.flip = !s.flip
    }
    Item {
        id: pics
        anchors.fill: parent; visible: false; layer.enabled: true
        Rectangle { anchors.fill: parent; color: Theme.accentSoft }
        Pic { id: a; opacity: s.flip ? 0 : 1; Behavior on opacity { NumberAnimation { duration: 700 } } }
        Pic { id: b; opacity: s.flip ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 700 } } }
    }
    Blob { id: cut; anchors.fill: parent; lobes: s.lobes; depth: s.depth; turn: s.turn; color: "white"; visible: false; layer.enabled: true; layer.smooth: true }
    MultiEffect { anchors.fill: parent; source: pics; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
}
