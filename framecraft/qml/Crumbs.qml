import QtQuick
import QtQuick.Controls.Basic
import Framecraft
// Where you are. Click a part to go there, click the empty space to type
Rectangle {
    id: c
    required property var win
    readonly property var pane: win.pane
    readonly property string path: pane ? pane.path : ""
    property bool editing: false
    readonly property var parts: {
        const pc = { n: "", p: "pc://", ic: 0xF0379 };
        if (path === "pc://") return [{ n: "This PC", p: path }];
        if (path.includes("://")) return [pc, { n: pane.title, p: path }];
        let base = "/", out = [pc, { n: "System", p: "/" }], rest = path;
        if (path === Sys.home || path.startsWith(Sys.home + "/")) { base = Sys.home + "/"; out = [pc, { n: "Home", p: Sys.home }]; rest = path.slice(Sys.home.length); }
        let at = base.replace(/\/$/, "");
        for (const s of rest.split("/")) if (s) { at += "/" + s; out.push({ n: s, p: at }); }
        return out;
    }
    height: 36; radius: Theme.r(18); color: Theme.card
    border.width: editing ? 2 : 0; border.color: Theme.accent
    function edit() { editing = true; input.text = path.includes("://") ? "" : path.replace(Sys.home, "~"); input.forceActiveFocus(); input.selectAll(); }
    function stop() { if (!editing) return; editing = false; if (pane) pane.grab(); }
    MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: c.edit() }
    Flickable {
        id: fl
        visible: !c.editing
        anchors { fill: parent; leftMargin: 6; rightMargin: 12 }
        contentWidth: row.width; clip: true; interactive: false
        onContentWidthChanged: contentX = Math.max(0, contentWidth - width)
        onWidthChanged: contentX = Math.max(0, contentWidth - width)
        Row {
            id: row
            height: fl.height
            Repeater {
                model: c.parts
                Row {
                    id: seg
                    required property var modelData; required property int index
                    readonly property bool last: index === c.parts.length - 1
                    height: row.height
                    Ico { visible: seg.index > 0; cp: 0xF0142; size: 15; height: parent.height; color: Theme.faint }
                    Rectangle {
                        height: 28; anchors.verticalCenter: parent.verticalCenter; width: seg.modelData.ic ? 34 : Math.min(t.implicitWidth, 220) + 18; radius: Theme.r(14)
                        color: d.containsDrag ? Theme.alpha(Theme.accent, 0.45) : ma.containsMouse ? Theme.cardHi : "transparent"
                        Ico { visible: !!seg.modelData.ic; anchors.centerIn: parent; cp: seg.modelData.ic || 0; size: 16; color: Theme.dim }
                        Txt { id: t; anchors.fill: parent; leftPadding: 9; rightPadding: 9; text: seg.modelData.n; heading: seg.last; weight: seg.last ? 680 : 500; color: seg.last ? Theme.text : Theme.dim; elide: Text.ElideMiddle }
                        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: if (seg.last) c.edit(); else c.pane.go(seg.modelData.p) }
                        DropArea { id: d; anchors.fill: parent; enabled: !seg.modelData.p.includes("://"); keys: ["text/uri-list"]; onDropped: (e) => { const u = Array.from(e.urls), i = Sys.dragging, to = seg.modelData.p; e.accept(Qt.CopyAction); Qt.callLater(() => c.pane.take(u, to, i)); } }
                    }
                }
            }
        }
    }
    TextInput {
        id: input
        visible: c.editing
        anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
        verticalAlignment: Text.AlignVCenter; clip: true; selectByMouse: true
        color: Theme.text; selectionColor: Theme.accent; selectedTextColor: Theme.inkAccent; font.family: Theme.font; font.pixelSize: Theme.body
        property var hints: []
        onTextEdited: hints = Sys.complete(text)
        onAccepted: { const p = Sys.clean(text, c.path); hints = []; c.stop(); c.pane.go(p); }
        onActiveFocusChanged: if (!activeFocus) { hints = []; c.editing = false; }
        Keys.onEscapePressed: c.stop()
        Keys.onTabPressed: if (hints.length) { text = hints[0] + "/"; hints = Sys.complete(text); }
    }
    Rectangle {
        visible: c.editing && input.hints.length > 0
        y: c.height + 6; width: Math.min(parent.width, 460); height: hc.height + 12; radius: Theme.r(16); color: Theme.solidCard; border.width: 1; border.color: Theme.alpha(Theme.line, 0.7)
        Column { id: hc; x: 6; y: 6; width: parent.width - 12
            Repeater { model: input.hints; Rectangle { id: h; required property string modelData; width: hc.width; height: 32; radius: Theme.r(10); color: hm.containsMouse ? Theme.accent : "transparent"; Txt { anchors.fill: parent; leftPadding: 10; text: h.modelData.replace(Sys.home, "~"); elide: Text.ElideLeft; color: hm.containsMouse ? Theme.inkAccent : Theme.text } MouseArea { id: hm; anchors.fill: parent; hoverEnabled: true; onPressed: { const p = h.modelData; c.stop(); c.pane.go(p); } } } }
        }
    }
}
