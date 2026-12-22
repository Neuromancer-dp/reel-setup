import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.parts
// Petals over the wallpaper, under the widgets. Only while some desktop is in view.
PanelWindow {
    id: win
    property bool run: true
    WlrLayershell.namespace: "reel-petals"
    WlrLayershell.layer: WlrLayer.Bottom
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"; mask: Region {}
    Fall { anchors.fill: parent; running: win.run }
}
