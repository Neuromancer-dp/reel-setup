import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.parts
Item {
    id: w
    property bool live: true
    implicitWidth: 280; implicitHeight: 280
    property var list: []
    property int at: 0
    readonly property string dir: Ui.cfg.photoDir || Ui.cfg.wallpaperDir
    onDirChanged: scan.running = true
    function next() { if (list.length) at = (at + 1) % list.length; }
    Process {
        id: scan; running: true
        command: ["sh", "-c", 'find -L "$1" -maxdepth 3 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \\) | shuf -n 300', "sh", w.dir]
        stdout: StdioCollector { onStreamFinished: { w.list = text.trim().split("\n").filter(x => x !== ""); w.at = 0; } }
    }
    Timer { running: w.live && w.list.length > 1; interval: Ui.cfg.photoEvery * 60000; repeat: true; onTriggered: w.next() }
    readonly property var shape: ({ flower: [8, 0.07], clover: [4, 0.13], cookie: [12, 0.04], round: [0, 0] })[Ui.cfg.photoShape] || [8, 0.07]
    property real spin: 0
    Behavior on spin { NumberAnimation { duration: 900; easing.type: Easing.OutBack } }
    onAtChanged: spin += 360 / Math.max(1, shape[0])
    ShapedPic { anchors.fill: parent; source: w.list.length ? Ui.fileUrl(w.list[w.at]) : ""; lobes: w.shape[0]; depth: w.shape[1]; turn: w.spin; decode: 560 }
    Txt { anchors.centerIn: parent; visible: w.list.length === 0; text: "No photos in that folder"; color: Theme.inkSoft }
    MouseArea { anchors.fill: parent; onDoubleClicked: w.next() }
}
