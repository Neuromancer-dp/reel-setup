import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.parts

// Wallpaper. A second, blurred copy sits behind the workspaces in the overview.
PanelWindow {
    id: win
    property bool overview: false
    WlrLayershell.namespace: overview ? "reel-overview" : "reel-wall"
    WlrLayershell.layer: WlrLayer.Background
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: Theme.bg
    mask: Region {}

    property string shown: overview ? (Theme.wallpaper ? Ui.fileUrl(Theme.stateDir + "/blur.jpg") + "?" + encodeURIComponent(Theme.wallpaper) : "") : Ui.fileUrl(Theme.picture)
    property bool useA: true
    property real progress: 1

    onShownChanged: swap()
    Component.onCompleted: swap()
    function swap() {
        if (shown === "") return;
        let next = useA ? b : a;
        next.source = "";
        next.source = shown;
        if (next.status === Image.Ready) begin(next);
    }
    function begin(img) {
        let first = (useA ? a : b).source == "";
        useA = img === a;
        if (first || overview) { finish(); return; }
        progress = 0;
        anim.restart();
    }
    function finish() { progress = 1; (useA ? b : a).source = ""; }

    component Pic: Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(win.width, win.height)
        asynchronous: true
        cache: false
        layer.enabled: win.progress < 1
        onStatusChanged: if (status === Image.Ready && (win.useA ? this === b : this === a)) win.begin(this)
    }
    Pic { id: a; visible: win.progress === 1 && win.useA }
    Pic { id: b; visible: win.progress === 1 && !win.useA }

    ShaderEffect {
        anchors.fill: parent
        visible: win.progress < 1
        property var before: win.useA ? b : a
        property var after: win.useA ? a : b
        property real progress: win.progress
        property real aspect: width / Math.max(1, height)
        property vector2d origin: Qt.vector2d(Ui.revealFrom.x, Ui.revealFrom.y)
        property color glow: Theme.accent
        fragmentShader: Qt.resolvedUrl("shaders/reveal.frag.qsb")
    }
    NumberAnimation { id: anim; target: win; property: "progress"; from: 0; to: 1; duration: 1100; easing.type: Easing.InOutCubic; onFinished: win.finish() }

    // Overview: clock and date beside the workspaces
    Loader {
        active: win.overview
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 64; bottomMargin: 84 }
        sourceComponent: Column {
            spacing: -8
            Txt { text: Qt.formatDateTime(Ui.now, Ui.clockFmt); font.pixelSize: 128; weight: 750; round: 100; color: Theme.text }
            Txt { text: Qt.formatDateTime(Ui.now, "dddd, d MMMM"); font.pixelSize: 28; weight: 500; color: Theme.accent; leftPadding: 8 }
        }
    }
}
