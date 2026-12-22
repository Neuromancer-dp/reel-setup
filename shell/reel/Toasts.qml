import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import qs
import qs.parts

PanelWindow {
    id: win
    visible: Notes.popups.length > 0 || list.count > 0
    screen: Quickshell.screens.find(s => s.name === Niri.focusedOutput) || Quickshell.screens[0]
    WlrLayershell.namespace: "reel-toasts"
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; right: !Ui.cfg.toastLeft; left: Ui.cfg.toastLeft }
    margins { top: 6; right: 6; left: 6 }
    implicitWidth: 400; implicitHeight: 700
    color: "transparent"
    mask: Region { item: hit }
    Item { id: hit; width: parent.width; height: Math.min(parent.height, list.contentHeight + 12) }
    ListView {
        id: list
        anchors { fill: parent; margins: 8 }
        spacing: 8
        interactive: false
        model: ScriptModel { values: Notes.popups }
        add: Transition {
            NumberAnimation { property: "x"; from: Ui.cfg.toastLeft ? -420 : 420; duration: 480; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring }
        }
        remove: Transition { ParallelAnimation { NumberAnimation { property: "x"; to: Ui.cfg.toastLeft ? -420 : 420; duration: 220; easing.type: Easing.InCubic } NumberAnimation { property: "opacity"; to: 0; duration: 220 } } }
        displaced: Transition { NumberAnimation { properties: "x,y"; duration: 320; easing.type: Easing.OutCubic } }
        delegate: Note {
            id: d
            required property var modelData
            note: modelData
            width: list.width
            color: Theme.alpha(Theme.solidCard, 0.94)
            border.width: 1; border.color: Theme.alpha(Theme.text, 0.08)
            onClosed: Notes.hide(note)
            Timer {
                running: !d.hovered && !!d.note && d.note.urgency !== NotificationUrgency.Critical
                interval: d.note && d.note.expireTimeout > 0 ? Math.max(3000, Math.min(15000, d.note.expireTimeout)) : Ui.cfg.toastSecs * 1000
                onTriggered: Notes.hide(d.note)
            }
        }
    }
}
