import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Framecraft
import Framecraft.Pdf
// Saved signatures: drag one onto a page, or click it and then click the page
Rectangle {
    id: d
    required property var view
    color: Theme.alpha(Theme.surface, 0.97)
    Rectangle { width: 1; height: parent.height; color: Theme.alpha(Theme.line, 0.6) }
    Column {
        id: top
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
        spacing: 12
        Txt { text: "Signatures"; heading: true; font.pixelSize: 17; weight: 680 }
        Txt { width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 12; color: Theme.dim
            text: d.view.signInto ? "Pick one for the signature box." : "Drag one onto the page, or click it and then click where it goes." }
        Row { spacing: 6
            Btn { implicitHeight: 34; icon: 0xF021F; label: "Picture"; onClicked: pick.open() }
            Btn { implicitHeight: 34; icon: 0xF0F49; label: "Draw"; onClicked: pad.open() }
            Btn { implicitHeight: 34; icon: 0xF0284; label: "Type"; onClicked: typed.open() }
        }
    }
    GridView {
        id: grid
        anchors { left: parent.left; right: parent.right; top: top.bottom; bottom: stamps.top; margins: 16; topMargin: 14 }
        clip: true; cellWidth: width; cellHeight: 104; boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Bar {}
        model: Signatures.list
        delegate: Item {
            id: card
            required property var modelData
            width: grid.cellWidth; height: grid.cellHeight
            Rectangle {
                anchors { fill: parent; bottomMargin: 10 } radius: Theme.r(16)
                color: "white"; border.width: d.view.placing === card.modelData.file ? 3 : cm.containsMouse ? 2 : 0; border.color: Theme.accent
                Image { anchors { fill: parent; margins: 12 } source: card.modelData.url; fillMode: Image.PreserveAspectFit; sourceSize.height: 160; asynchronous: true; mipmap: true }
                Btn { visible: cm.containsMouse; anchors { right: parent.right; top: parent.top; margins: 4 } implicitHeight: 26; icon: 0xF0A7A; iconSize: 14; tip: "Remove"; onClicked: Signatures.remove(card.modelData.file) }
            }
            MouseArea {
                id: cm; anchors { fill: parent; bottomMargin: 10; rightMargin: 34 } hoverEnabled: true; cursorShape: Qt.OpenHandCursor
                property bool dragging: false; property point from
                onPressed: (m) => { from = Qt.point(m.x, m.y); dragging = false; }
                onPositionChanged: (m) => {
                    if (!pressed) return;
                    const p = mapToItem(d.view, m.x, m.y), k = d.view.k, w = 140 * k, h = Math.min(70 * k, w * card.modelData.h / Math.max(1, card.modelData.w));
                    if (!dragging && Math.hypot(m.x - from.x, m.y - from.y) > 8) { dragging = true; d.view.dragSign(card.modelData.file, h < 70 * k ? w : h * card.modelData.w / card.modelData.h, h, p.x, p.y); }
                    if (dragging) d.view.moveSign(p.x, p.y);
                }
                onReleased: { if (dragging) { dragging = false; d.view.dropSign(); } }
                onClicked: { if (dragging) return; if (d.view.signInto) { d.view.useSignInBox(card.modelData.file); return; } d.view.placing = d.view.placing === card.modelData.file ? "" : card.modelData.file; d.view.forceActiveFocus(); }
            }
        }
        Txt { visible: grid.count === 0; anchors.centerIn: parent; width: parent.width - 20; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Theme.faint
            text: "No signatures yet. A photo of one on white paper works well: the paper is taken away." }
    }
    // little stamps
    Column {
        id: stamps
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
        spacing: 8
        Txt { text: "Quick"; font.pixelSize: 12; weight: 620; color: Theme.dim }
        Flow { width: parent.width; spacing: 6
            Repeater { model: [new Date().toLocaleDateString(Qt.locale(), "d MMMM yyyy"), new Date().toLocaleDateString(Qt.locale(), "dd/MM/yyyy"), "✓", "✗", "N/A"]
                Btn { required property string modelData; implicitHeight: 32; label: modelData; on: d.view.placingText === modelData
                    onClicked: { d.view.placing = ""; d.view.placingText = d.view.placingText === modelData ? "" : modelData; d.view.forceActiveFocus(); } } }
        }
    }

    FileDialog { id: pick; title: "A picture of a signature"; nameFilters: ["Pictures (*.png *.jpg *.jpeg *.webp *.heic *.bmp *.tif *.tiff)"]
        currentFolder: "file://" + Sys.home + "/Pictures"
        onAccepted: { const f = Signatures.fromPicture(Sys.local([selectedFile])[0] || ""); d.view.toast(f ? "Signature added" : "That picture couldn't be used", !f); } }

    // ---- draw one
    Sheet { id: pad; title: "Draw a signature"; wide: 620
        property var strokes: []; property var now: []; property color ink: "#1c2a7a"
        onOpened: { strokes = []; now = []; cv.requestPaint(); }
        Rectangle { width: parent.width; height: 220; radius: Theme.r(16); color: "white"
            Rectangle { x: 30; width: parent.width - 60; y: parent.height - 56; height: 1; color: "#d0d4da" }
            Txt { x: 30; y: parent.height - 50; text: "Sign above the line"; font.pixelSize: 11; color: "#a0a6ae" }
            Canvas { id: cv; anchors.fill: parent
                onPaint: { const c = getContext("2d"); c.reset(); c.strokeStyle = pad.ink; c.lineWidth = 3.2; c.lineCap = "round"; c.lineJoin = "round";
                    for (const s of pad.strokes.concat([pad.now])) { if (s.length < 2) continue; c.beginPath(); c.moveTo(s[0], s[1]); for (let i = 2; i + 3 < s.length; i += 2) c.quadraticCurveTo(s[i], s[i + 1], (s[i] + s[i + 2]) / 2, (s[i + 1] + s[i + 3]) / 2); c.lineTo(s[s.length - 2], s[s.length - 1]); c.stroke(); } } }
            MouseArea { anchors.fill: parent; cursorShape: Qt.CrossCursor
                onPressed: (m) => { pad.now = [m.x, m.y]; }
                onPositionChanged: (m) => { pad.now.push(m.x, m.y); cv.requestPaint(); }
                onReleased: { pad.strokes = pad.strokes.concat([pad.now.length === 2 ? pad.now.concat(pad.now) : pad.now]); pad.now = []; cv.requestPaint(); } }
        }
        Row { spacing: 8
            Repeater { model: ["#1c2a7a", "#111111", "#0b6b3a"]
                Rectangle { required property string modelData; width: 28; height: 28; radius: 14; color: modelData; border.width: pad.ink === Qt.color(modelData) ? 3 : 1; border.color: pad.ink === Qt.color(modelData) ? Theme.text : Theme.alpha(Theme.text, 0.3)
                    MouseArea { anchors.fill: parent; onClicked: { pad.ink = parent.modelData; cv.requestPaint(); } } } }
            Item { width: 12; height: 1 }
            Btn { implicitHeight: 30; label: "Start again"; onClicked: { pad.strokes = []; cv.requestPaint(); } }
        }
        buttons: [ Btn { label: "Cancel"; onClicked: pad.close() },
                   Btn { label: "Save"; on: true; enabled: pad.strokes.length > 0; onClicked: { const f = Signatures.fromStrokes(pad.strokes, cv.width, cv.height, pad.ink, 3.2); pad.close(); if (f) d.view.placing = f; } } ]
    }
    // ---- type one
    Sheet { id: typed; title: "Type a signature or initials"; wide: 560
        property string face: Signatures.fonts[0]; property color ink: "#1c2a7a"
        onOpened: { name.text = ""; name.input.forceActiveFocus(); }
        Field { id: name; width: parent.width; hint: "Name or initials" }
        Grid { columns: 2; spacing: 8; width: parent.width
            Repeater { model: Signatures.fonts
                Rectangle { required property string modelData; width: (typed.availableWidth - 8) / 2; height: 70; radius: Theme.r(14); color: "white"; border.width: typed.face === modelData ? 3 : 0; border.color: Theme.accent
                    Text { anchors.centerIn: parent; width: parent.width - 20; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: name.text || "Your name"; font.family: parent.modelData; font.pixelSize: 30; color: typed.ink }
                    MouseArea { anchors.fill: parent; onClicked: typed.face = parent.modelData } } }
        }
        Row { spacing: 8
            Repeater { model: ["#1c2a7a", "#111111", "#0b6b3a"]
                Rectangle { required property string modelData; width: 28; height: 28; radius: 14; color: modelData; border.width: typed.ink === Qt.color(modelData) ? 3 : 1; border.color: typed.ink === Qt.color(modelData) ? Theme.text : Theme.alpha(Theme.text, 0.3)
                    MouseArea { anchors.fill: parent; onClicked: typed.ink = parent.modelData } } } }
        buttons: [ Btn { label: "Cancel"; onClicked: typed.close() },
                   Btn { label: "Save"; on: true; enabled: name.text.trim() !== ""; onClicked: { const f = Signatures.fromText(name.text.trim(), typed.face, typed.ink); typed.close(); if (f) d.view.placing = f; } } ]
    }
}
