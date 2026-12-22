import QtQuick
import qs
import qs.parts
Rectangle {
    id: w
    property bool preview: false
    readonly property bool typing: hov.hovered || ed.activeFocus
    implicitWidth: 270; implicitHeight: 250; radius: Theme.r(26); bottomRightRadius: 70; color: Theme.warm
    HoverHandler { id: hov }
    Txt { x: 22; y: 14; text: "Note"; font.pixelSize: 13; weight: 750; color: Theme.inkWarm; opacity: 0.6 }
    Flickable {
        anchors { fill: parent; margins: 20; topMargin: 40; bottomMargin: 26 } contentHeight: ed.height; clip: true; interactive: contentHeight > height
        TextEdit {
            id: ed
            width: parent.width; height: Math.max(implicitHeight, 180); wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText; selectByMouse: true
            readOnly: w.preview
            font.family: Theme.font; font.pixelSize: 18; font.weight: 560; color: Theme.inkWarm; selectionColor: Theme.bg; selectedTextColor: Theme.warm
            Component.onCompleted: text = Ui.cfg.noteText
            Connections { target: Ui.cfg; function onNoteTextChanged() { if (!ed.activeFocus && ed.text !== Ui.cfg.noteText) ed.text = Ui.cfg.noteText; } }
            onTextChanged: if (activeFocus) save.restart()
            onActiveFocusChanged: if (!activeFocus && !w.preview) Ui.cfg.noteText = text
            Keys.onEscapePressed: focus = false
            Timer { id: save; interval: 900; onTriggered: Ui.cfg.noteText = ed.text }
            Txt { visible: ed.text === "" && !ed.activeFocus; text: "Click to write"; font.pixelSize: 18; color: Theme.inkWarm; opacity: 0.55 }
        }
    }
}
