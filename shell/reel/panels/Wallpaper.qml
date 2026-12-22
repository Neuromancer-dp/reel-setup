import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.parts

// Film-like carousel. Enter or click sets the wallpaper and recolours everything.
FocusScope {
    id: root
    property var all: []
    readonly property var shown: { let s = field.text.trim().toLowerCase(); return s === "" ? all : all.filter(w => w[0].toLowerCase().split("/").pop().indexOf(s) >= 0); }
    function opened() { field.text = ""; list.forceActiveFocus(); lister.running = true; jump(); }
    function jump() { let i = all.findIndex(w => w[0] === Theme.wallpaper); if (i >= 0) { list.currentIndex = i; list.positionViewAtIndex(i, ListView.Center); } }
    function use(i) {
        let w = shown[i]; if (!w) return;
        let it = list.itemAtIndex(i), p = it ? it.mapToItem(null, it.width / 2, it.height / 2) : null;
        let win = root.Window.window;
        Ui.setWallpaper(w[0], p && win ? p.x / win.width : 0.5, p && win ? p.y / win.height : 0.8);
    }
    Process {
        id: lister
        command: [Quickshell.shellPath("scripts/wall.py"), "thumbs", Ui.cfg.wallpaperDir]
        stdout: StdioCollector { onStreamFinished: { try { let l = JSON.parse(text); if (l.length !== root.all.length) { root.all = l; root.jump(); } } catch (e) {} } }
    }
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: foot.top; bottomMargin: 12 }
        orientation: ListView.Horizontal
        model: root.shown
        spacing: 12
        clip: true
        preferredHighlightBegin: width / 2 - 210; preferredHighlightEnd: width / 2 + 210
        highlightRangeMode: ListView.ApplyRange
        highlightMoveDuration: 280
        cacheBuffer: 800
        Keys.onReturnPressed: root.use(currentIndex)
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_R) { let i = Math.floor(Math.random() * count); currentIndex = i; e.accepted = true; }
            else if (e.key === Qt.Key_Slash) { field.input.forceActiveFocus(); e.accepted = true; }
        }
        WheelHandler { onWheel: (e) => { if ((e.angleDelta.y || e.angleDelta.x) < 0) list.incrementCurrentIndex(); else list.decrementCurrentIndex(); } acceptedDevices: PointerDevice.Mouse }
        delegate: Item {
            id: d
            required property var modelData
            required property int index
            readonly property bool sel: ListView.isCurrentItem
            readonly property bool used: modelData[0] === Theme.wallpaper
            width: sel ? 420 : 170; height: list.height
            Behavior on width { NumberAnimation { duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
            Rounded { anchors.fill: parent; radius: Theme.r(d.sel ? 30 : 22); decode: 640; source: Ui.fileUrl(d.modelData[1])
                Behavior on radius { NumberAnimation { duration: 300 } } }
            Rectangle { anchors.fill: parent; radius: Theme.r(d.sel ? 30 : 22); color: "transparent"; border.width: 3; border.color: Theme.accent; visible: d.sel }
            Rectangle { visible: d.used; anchors { right: parent.right; top: parent.top; margins: 14 } width: 30; height: 30; radius: Theme.r(15); color: Theme.accent; Ico { anchors.centerIn: parent; cp: 0xF012C; size: 17; color: Theme.inkAccent } }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (d.sel) root.use(d.index); else list.currentIndex = d.index; list.forceActiveFocus(); } }
        }
    }
    Item {
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 48
        Field { id: field; width: 300; hint: "Find by name"; onAccepted: list.forceActiveFocus(); Keys.onDownPressed: list.forceActiveFocus(); Keys.onUpPressed: list.forceActiveFocus() }
        Txt { anchors.centerIn: parent; color: Theme.dim; text: Ui.changingWall ? "Mixing colours…" : root.all.length === 0 ? "Making previews…" : root.shown.length + " wallpapers" }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 8
            Btn { icon: 0xF049D; label: "Shuffle"; onClicked: { list.currentIndex = Math.floor(Math.random() * list.count); list.forceActiveFocus(); } }
            Btn { icon: 0xF012C; label: "Use this"; on: true; onClicked: root.use(list.currentIndex) }
        }
    }
}
