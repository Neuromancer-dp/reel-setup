import QtQuick
import QtQuick.Controls.Basic
import Framecraft
import Framecraft.Pdf
// One page and everything that can be done on it
Item {
    id: leaf
    required property int index
    required property var view
    required property var list
    readonly property var v: view
    readonly property var doc: view.doc
    readonly property real k: v.k
    readonly property size pt: { doc.rev; return doc.sizes[index] || Qt.size(612, 792); }
    readonly property var mk: { doc.rev; return doc.marks(index); }
    readonly property var lines: { doc.rev; return v.tool === "edit" || v.tool === "select" && pick.text !== "" ? doc.lines(index) : []; }
    readonly property var fields: { doc.rev; return doc.fields(index); }
    readonly property var links: { doc.rev; return doc.links(index); }
    readonly property var hits: doc.found.filter(h => h.page === index)
    property var pick: ({ text: "", quads: [] })      // words chosen with the mouse
    property var hoverLine: null
    width: list.contentWidth; height: pt.height * k

    function lineAt(x, y) { for (const l of lines) if (x >= l.x - 2 && x <= l.x + l.w + 2 && y >= l.y - 1 && y <= l.y + l.h + 1) return l; return null; }
    function markAt(x, y) { for (let i = mk.length - 1; i >= 0; --i) { const m = mk[i]; if (x >= m.x - 3 && x <= m.x + m.w + 3 && y >= m.y - 3 && y <= m.y + m.h + 3) return m; } return null; }
    function linkAt(x, y) { for (const l of links) if (x >= l.x && x <= l.x + l.w && y >= l.y && y <= l.y + l.h) return l; return null; }
    function placeSign(file, cx, cy, w) {
        const s = Signatures.sizeOf(file); if (!s.width) return;
        w = w || 140; let h = w * s.height / s.width; if (h > 70) { w = w * 70 / h; h = 70; }
        if (v.signInto && v.signInto.page === index) { const r = v.signInto; const f = Math.min(r.w / w, r.h / h); w *= f; h *= f; cx = r.x + r.w / 2; cy = r.y + r.h / 2; v.signInto = null; }
        const i = doc.addImage(index, cx - w / 2, cy - h / 2, w, h, file);
        if (i >= 0) { v.use("select"); Qt.callLater(() => { const m = leaf.mk.find(x => x.i === i); if (m) v.sel = Object.assign({ page: index }, m); }); }
    }

    Rectangle { x: paper.x + 2; y: 3; width: paper.width; height: paper.height; radius: 3; color: Qt.rgba(0, 0, 0, 0.28) }
    Rectangle {
        id: paper
        x: Math.max(32, (leaf.width - width) / 2); width: leaf.pt.width * leaf.k; height: leaf.height; color: "white"; radius: 2
        PdfPage { id: pg; anchors.fill: parent; doc: leaf.doc; page: leaf.index
            view: Qt.rect(leaf.list.contentX - leaf.x - paper.x, leaf.list.contentY - leaf.y, leaf.list.width, leaf.list.height) }
        Txt { visible: !pg.drawn; anchors.centerIn: parent; color: "#9aa0aa"; text: "Page " + (leaf.index + 1) }

        // black-outs that haven't been done yet: dark, so it's clear what will go
        Repeater { model: leaf.mk.filter(m => m.type === "Redact")
            Rectangle { required property var modelData; x: modelData.x * leaf.k; y: modelData.y * leaf.k; width: modelData.w * leaf.k; height: modelData.h * leaf.k; color: Qt.rgba(0, 0, 0, 0.62); border.width: 1; border.color: "black" } }
        // found words
        Repeater { model: leaf.hits
            Rectangle { required property var modelData; x: modelData.x * leaf.k - 1; y: modelData.y * leaf.k - 1; width: modelData.w * leaf.k + 2; height: modelData.h * leaf.k + 2; radius: 2
                readonly property bool now: leaf.v.hit >= 0 && leaf.v.hits[leaf.v.hit] === modelData
                color: now ? Qt.rgba(1, 0.45, 0, 0.45) : Qt.rgba(1, 0.85, 0, 0.35); border.width: now ? 2 : 0; border.color: "#ff7a00" } }
        // chosen words
        Repeater { model: leaf.pick.quads
            Rectangle { required property var modelData; x: modelData.x * leaf.k; y: modelData.y * leaf.k; width: modelData.w * leaf.k; height: modelData.h * leaf.k; color: Qt.rgba(0.2, 0.45, 1, 0.3) } }
        // lines that can be changed
        Repeater { model: leaf.v.tool === "edit" ? leaf.lines : []
            Rectangle { required property var modelData; readonly property bool on: leaf.hoverLine === modelData
                x: modelData.x * leaf.k - 3; y: modelData.y * leaf.k - 2; width: modelData.w * leaf.k + 6; height: modelData.h * leaf.k + 4; radius: 4
                color: on ? Theme.alpha(Theme.accent, 0.16) : "transparent"; border.width: 1; border.color: Theme.alpha(Theme.accent, on ? 0.9 : 0.22) } }

        // the mouse, for whichever tool
        MouseArea {
            id: ma
            anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
            property string mode: ""
            property real ax: 0; property real ay: 0
            property var live: null
            property var stroke: []
            cursorShape: leaf.v.placing || leaf.v.placingText ? Qt.CrossCursor : mode === "move" ? Qt.ClosedHandCursor : leaf.v.tool === "edit" ? (leaf.hoverLine ? Qt.IBeamCursor : Qt.ArrowCursor) : leaf.v.tool === "select" ? (overLink ? Qt.PointingHandCursor : overMark ? Qt.OpenHandCursor : Qt.IBeamCursor) : ["highlight", "underline", "strike"].includes(leaf.v.tool) ? Qt.IBeamCursor : Qt.CrossCursor
            property bool overLink: false; property bool overMark: false
            function at(m) { return Qt.point(m.x / leaf.k, m.y / leaf.k); }
            function near(p, x, y) { return Math.abs(p.x - x) * leaf.k < 12 && Math.abs(p.y - y) * leaf.k < 12; }
            onPressed: (m) => {
                const p = at(m); ax = p.x; ay = p.y; live = null; mode = "";
                if (leaf.v.editor) { leaf.v.finishEdit(); if (leaf.v.tool === "text" || leaf.v.tool === "edit") return; }
                leaf.v.takeKeys();
                if (m.button === Qt.RightButton) { const mm = leaf.markAt(p.x, p.y); if (mm) leaf.v.sel = Object.assign({ page: leaf.index }, mm); ctx.at = p; ctx.mark = mm; ctx.popup(); return; }
                if (leaf.v.placing) { leaf.placeSign(leaf.v.placing, p.x, p.y); leaf.v.placing = ""; return; }
                if (leaf.v.placingText) { const t = leaf.v.placingText, z = leaf.v.pen.size; leaf.doc.addText(leaf.index, p.x - 2, p.y - z * 0.7, t.length * z * 0.62 + 10, z * 1.4, t, z, leaf.v.pen.text); leaf.v.placingText = ""; return; }
                leaf.pick = { text: "", quads: [] };
                switch (leaf.v.tool) {
                case "select": {
                    const s = leaf.v.sel;
                    if (s && s.page === leaf.index && s.moves && near(p, s.x + s.w, s.y + s.h)) { mode = "resize"; return; }
                    const mm = leaf.markAt(p.x, p.y);
                    if (mm) { leaf.v.sel = Object.assign({ page: leaf.index }, mm); mode = mm.moves ? "move" : ""; return; }
                    const l = leaf.linkAt(p.x, p.y);
                    if (l) { if (l.page !== undefined && l.page >= 0) leaf.v.goPage(l.page); else if (l.uri) Qt.openUrlExternally(l.uri); return; }
                    leaf.v.sel = null; mode = "text"; return;
                }
                case "edit": {
                    const l = leaf.lineAt(p.x, p.y); if (l) { leaf.v.editing = { page: leaf.index, line: l }; return; }
                    const mm = leaf.markAt(p.x, p.y); if (mm && mm.type === "FreeText") { leaf.v.editing = { page: leaf.index, mark: mm }; return; }
                    return;
                }
                case "highlight": case "underline": case "strike": mode = "text"; return;
                case "draw": mode = "ink"; stroke = [p.x, p.y]; ink.requestPaint(); return;
                case "text": { const mm = leaf.markAt(p.x, p.y); if (mm && mm.type === "FreeText") leaf.v.editing = { page: leaf.index, mark: mm }; else leaf.v.editing = { page: leaf.index, x: p.x, y: p.y - leaf.v.pen.size * 0.7 }; return; }
                case "note": leaf.v.askNote(leaf.index, p.x, p.y); return;
                default: mode = "box"; return;
                }
            }
            onPositionChanged: (m) => {
                const p = at(m);
                if (!pressed) {
                    if (leaf.v.tool === "edit") leaf.hoverLine = leaf.lineAt(p.x, p.y);
                    else if (leaf.v.tool === "select") { overLink = leaf.linkAt(p.x, p.y) !== null; overMark = leaf.markAt(p.x, p.y) !== null; }
                    return;
                }
                const s = leaf.v.sel;
                switch (mode) {
                case "move": live = { x: s.x + p.x - ax, y: s.y + p.y - ay, w: s.w, h: s.h }; break;
                case "resize": { let w = Math.max(8, s.w + p.x - ax), h = Math.max(6, s.h + p.y - ay); if (s.type === "Stamp" || s.type === "Ink") h = w * s.h / s.w; live = { x: s.x, y: s.y, w: w, h: h }; break; }
                case "text": later.to = p; if (!later.running) later.start(); break;
                case "ink": stroke.push(p.x, p.y); ink.requestPaint(); break;
                case "box": live = { x: ax, y: ay, w: p.x - ax, h: p.y - ay }; break;
                }
            }
            Timer { id: later; interval: 30; property point to; onTriggered: leaf.pick = leaf.doc.select(leaf.index, ma.ax, ma.ay, to.x, to.y, 0) }
            onReleased: (m) => {
                const p = at(m), t = leaf.v.tool, s = leaf.v.sel, md = mode; mode = "";
                if (md === "move" || md === "resize") { if (live && (Math.abs(live.x - s.x) + Math.abs(live.y - s.y) + Math.abs(live.w - s.w) + Math.abs(live.h - s.h)) > 0.5) { leaf.doc.moveMark(leaf.index, s.i, live.x, live.y, live.w, live.h); leaf.reselect(s.i); } live = null; }
                else if (md === "text") {
                    later.stop();
                    if (Math.abs(p.x - ax) + Math.abs(p.y - ay) < 1) { leaf.pick = { text: "", quads: [] }; return; }
                    if (t === "select") { leaf.pick = leaf.doc.select(leaf.index, ax, ay, p.x, p.y, 0); return; }
                    leaf.pick = { text: "", quads: [] };
                    leaf.doc.markText(leaf.index, ax, ay, p.x, p.y, { highlight: 0, underline: 1, strike: 2 }[t], t === "highlight" ? leaf.v.pen.mark : leaf.v.pen.shape);
                }
                else if (md === "ink") { if (stroke.length >= 4) leaf.doc.addInk(leaf.index, [stroke], leaf.v.pen.ink, leaf.v.pen.width); stroke = []; ink.requestPaint(); }
                else if (md === "box") {
                    const r = live; live = null; if (!r || Math.abs(r.w) * leaf.k < 4 && Math.abs(r.h) * leaf.k < 4) return;
                    const kind = { cover: 0, box: 1, oval: 2, blackout: 3, line: 4, arrow: 5 }[t], line = kind >= 4;
                    const x = line ? r.x : Math.min(r.x, r.x + r.w), y = line ? r.y : Math.min(r.y, r.y + r.h), w = line ? r.w : Math.abs(r.w), h = line ? r.h : Math.abs(r.h);
                    leaf.doc.addBox(leaf.index, x, y, w, h, kind, kind === 0 ? "white" : kind === 3 ? "black" : leaf.v.pen.shape, 2);
                }
            }
            onDoubleClicked: (m) => {
                const p = at(m); if (leaf.v.tool !== "select") return;
                const mm = leaf.markAt(p.x, p.y);
                if (mm && mm.type === "FreeText") { leaf.v.editing = { page: leaf.index, mark: mm }; return; }
                const l = leaf.lineAt(p.x, p.y) || (leaf.doc.lines(leaf.index).find(l => p.x >= l.x && p.x <= l.x + l.w && p.y >= l.y && p.y <= l.y + l.h));
                if (l && Sys.modifiers() & Qt.ControlModifier) { leaf.v.editing = { page: leaf.index, line: l }; return; }
                leaf.pick = leaf.doc.select(leaf.index, p.x, p.y, p.x, p.y, 1);
            }
            onExited: leaf.hoverLine = null
        }
        // drawing as it happens
        Canvas { id: ink; anchors.fill: parent; visible: ma.mode === "ink"
            onPaint: { const c = getContext("2d"); c.reset(); const s = ma.stroke; if (s.length < 2) return; c.strokeStyle = leaf.v.pen.ink; c.lineWidth = leaf.v.pen.width * leaf.k; c.lineCap = "round"; c.lineJoin = "round"; c.beginPath(); c.moveTo(s[0] * leaf.k, s[1] * leaf.k); for (let i = 2; i < s.length; i += 2) c.lineTo(s[i] * leaf.k, s[i + 1] * leaf.k); c.stroke(); } }
        // a shape as it's dragged out
        Item { visible: ma.mode === "box" && ma.live !== null
            readonly property var r: ma.live || { x: 0, y: 0, w: 0, h: 0 }
            readonly property bool line: ["line", "arrow"].includes(leaf.v.tool)
            Rectangle { visible: !parent.line; x: Math.min(parent.r.x, parent.r.x + parent.r.w) * leaf.k; y: Math.min(parent.r.y, parent.r.y + parent.r.h) * leaf.k; width: Math.abs(parent.r.w) * leaf.k; height: Math.abs(parent.r.h) * leaf.k
                radius: leaf.v.tool === "oval" ? Math.min(width, height) / 2 : 0
                color: leaf.v.tool === "cover" ? "white" : leaf.v.tool === "blackout" ? Qt.rgba(0, 0, 0, 0.7) : "transparent"; border.width: 2; border.color: leaf.v.tool === "cover" ? "#bbbbbb" : leaf.v.tool === "blackout" ? "black" : leaf.v.pen.shape }
            Rectangle { visible: parent.line; x: parent.r.x * leaf.k; y: parent.r.y * leaf.k - 1; height: 2; color: leaf.v.pen.shape; width: Math.hypot(parent.r.w, parent.r.h) * leaf.k; transformOrigin: Item.Left; rotation: Math.atan2(parent.r.h, parent.r.w) * 180 / Math.PI }
        }

        // form fields that can be filled in
        Repeater { model: leaf.v.tool === "select" || leaf.v.tool === "edit" ? leaf.fields : []
            Item { id: fd; required property var modelData; x: modelData.x * leaf.k; y: modelData.y * leaf.k; width: modelData.w * leaf.k; height: modelData.h * leaf.k
                Rectangle { anchors.fill: parent; color: fin.activeFocus ? "white" : Theme.alpha(Theme.accent, 0.13); border.width: fin.activeFocus ? 2 : 1; border.color: Theme.alpha(Theme.accent, fin.activeFocus ? 1 : 0.4); radius: 2 }
                TextInput { id: fin; visible: fd.modelData.type === "text"; anchors { fill: parent; leftMargin: 3; rightMargin: 3 } verticalAlignment: TextInput.AlignVCenter; clip: true
                    font.family: "Liberation Sans"; font.pixelSize: Math.max(8, Math.min(fd.height * 0.66, 12 * leaf.k)); color: activeFocus ? "#111" : "transparent"; selectByMouse: true; selectionColor: Theme.accent
                    text: fd.modelData.value
                    onEditingFinished: if (text !== fd.modelData.value) leaf.doc.setField(leaf.index, fd.modelData.i, text)
                    Keys.onEscapePressed: { text = fd.modelData.value; leaf.v.forceActiveFocus(); } }
                MouseArea { visible: fd.modelData.type !== "text"; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: { const t = fd.modelData.type; if (t === "check" || t === "radio") leaf.doc.setField(leaf.index, fd.modelData.i, ""); else if (t === "choice") { choices.f = fd.modelData; choices.popup(); } else if (t === "sign") { leaf.v.signInto = { page: leaf.index, x: fd.modelData.x, y: fd.modelData.y, w: fd.modelData.w, h: fd.modelData.h }; leaf.v.drawer = true; leaf.v.toast("Pick a signature for this box"); } } }
            } }

        // the chosen mark
        Item {
            id: chosen
            readonly property var s: leaf.v.sel && leaf.v.sel.page === leaf.index ? leaf.v.sel : null
            readonly property var r: ma.live && (ma.mode === "move" || ma.mode === "resize") ? ma.live : s
            visible: s !== null && !(leaf.v.editing && leaf.v.editing.mark)
            x: r ? r.x * leaf.k - 3 : 0; y: r ? r.y * leaf.k - 3 : 0; width: r ? r.w * leaf.k + 6 : 0; height: r ? r.h * leaf.k + 6 : 0
            Rectangle { anchors.fill: parent; color: "transparent"; radius: 4; border.width: 2; border.color: Theme.accent }
            Rectangle { visible: chosen.s !== null && chosen.s.moves; width: 14; height: 14; radius: 7; color: Theme.accent; border.width: 2; border.color: "white"; x: parent.width - 8; y: parent.height - 8 }
            // what can be done with it
            Rectangle {
                y: chosen.y > 52 ? -48 : chosen.height + 8; x: Math.max(-chosen.x, Math.min(0, paper.width - chosen.x - width))
                height: 40; width: mr.width + 10; radius: Theme.r(20); color: Theme.solidCard; visible: ma.mode === ""
                Row { id: mr; anchors.centerIn: parent; spacing: 2
                    Btn { visible: chosen.s !== null && chosen.s.type === "FreeText"; plain: true; implicitHeight: 32; icon: 0xF03EB; tip: "Change the words"; onClicked: leaf.v.editing = { page: leaf.index, mark: chosen.s } }
                    Btn { visible: chosen.s !== null && chosen.s.type === "FreeText"; plain: true; implicitHeight: 32; label: "A−"; onClicked: { const i = chosen.s.i; leaf.doc.setMark(leaf.index, i, chosen.s.text, Math.max(5, chosen.s.size - 2), chosen.s.color); leaf.reselect(i); } }
                    Btn { visible: chosen.s !== null && chosen.s.type === "FreeText"; plain: true; implicitHeight: 32; label: "A+"; onClicked: { const i = chosen.s.i; leaf.doc.setMark(leaf.index, i, chosen.s.text, chosen.s.size + 2, chosen.s.color); leaf.reselect(i); } }
                    Repeater { model: chosen.s !== null && chosen.s.type === "FreeText" ? ["#111111", "#1c2a7a", "#d12b2b", "#1e8a3c"] : []
                        Rectangle { required property string modelData; width: 22; height: 22; radius: 11; color: modelData; anchors.verticalCenter: parent.verticalCenter; border.width: 1; border.color: Theme.alpha(Theme.text, 0.3)
                            MouseArea { anchors.fill: parent; onClicked: { const i = chosen.s.i; leaf.doc.setMark(leaf.index, i, chosen.s.text, chosen.s.size, parent.modelData); leaf.reselect(i); } } } }
                    Btn { visible: chosen.s !== null && chosen.s.type === "Redact"; implicitHeight: 32; label: "Black out now"; on: true; tint: Theme.bad; onClicked: leaf.v.askBlackOut() }
                    Btn { visible: chosen.s !== null && chosen.s.type === "Text"; plain: true; implicitHeight: 32; icon: 0xF0188; tip: chosen.s ? chosen.s.text : ""; onClicked: {} }
                    Btn { plain: true; implicitHeight: 32; icon: 0xF0A7A; tip: "Take it off (Delete)"; onClicked: { leaf.doc.removeMark(leaf.index, chosen.s.i); leaf.v.sel = null; } }
                }
            }
        }
        // chosen words: what to do with them
        Rectangle {
            readonly property var q: leaf.pick.quads.length ? leaf.pick.quads[leaf.pick.quads.length - 1] : null
            visible: q !== null && ma.mode === "" && leaf.v.tool === "select"
            x: q ? Math.max(0, Math.min(q.x * leaf.k, paper.width - width)) : 0; y: q ? (q.y + q.h) * leaf.k + 8 : 0
            height: 40; width: wr.width + 10; radius: Theme.r(20); color: Theme.solidCard
            Row { id: wr; anchors.centerIn: parent; spacing: 2
                Btn { plain: true; implicitHeight: 32; icon: 0xF018F; tip: "Copy"; onClicked: { Sys.putText(leaf.pick.text); leaf.v.toast("Copied"); leaf.pick = { text: "", quads: [] }; } }
                Btn { plain: true; implicitHeight: 32; icon: 0xF0652; tip: "Highlight"; onClicked: leaf.markPick(0) }
                Btn { plain: true; implicitHeight: 32; icon: 0xF0287; tip: "Underline"; onClicked: leaf.markPick(1) }
                Btn { plain: true; implicitHeight: 32; icon: 0xF0280; tip: "Strike through"; onClicked: leaf.markPick(2) }
                Btn { plain: true; implicitHeight: 32; icon: 0xF06D1; tip: "Black out"; onClicked: leaf.markPick(3) }
                Btn { visible: leaf.pick.quads.length === 1; plain: true; implicitHeight: 32; icon: 0xF03EB; tip: "Change these words"; onClicked: { const q = leaf.pick.quads[0], l = leaf.doc.lines(leaf.index).find(l => q.y + q.h / 2 >= l.y && q.y + q.h / 2 <= l.y + l.h && q.x + q.w / 2 >= l.x && q.x + q.w / 2 <= l.x + l.w); leaf.pick = { text: "", quads: [] }; if (l) leaf.v.editing = { page: leaf.index, line: l }; } }
            }
        }
        // a signature can be dropped anywhere on the page
        DropArea { anchors.fill: parent; keys: ["framecraft/signature"]
            onDropped: (d) => { const g = d.source; leaf.placeSign(g.file, d.x / leaf.k, d.y / leaf.k, g.width / leaf.k); d.accept(); } }
        // what's about to be placed follows the mouse
        Image { visible: leaf.v.placing !== "" && ma.containsMouse; opacity: 0.6; source: leaf.v.placing ? "file://" + leaf.v.placing : ""; fillMode: Image.PreserveAspectFit
            width: 140 * leaf.k; height: 70 * leaf.k; x: ma.mouseX - width / 2; y: ma.mouseY - height / 2 }
        Txt { visible: leaf.v.placingText !== "" && ma.containsMouse; opacity: 0.6; color: leaf.v.pen.text; font.family: "Liberation Sans"; font.pixelSize: leaf.v.pen.size * leaf.k; text: leaf.v.placingText; x: ma.mouseX; y: ma.mouseY - height / 2 }

        // changing words in place, or writing new ones
        Loader { active: leaf.v.editing !== null && leaf.v.editing.page === leaf.index; sourceComponent: editor; anchors.fill: parent }
    }
    function reselect(i) { Qt.callLater(() => { const m = leaf.mk.find(x => x.i === i); if (m) v.sel = Object.assign({ page: index }, m); }); }
    function markPick(kind) {
        const q = pick.quads; if (!q.length) return; const a = q[0], b = q[q.length - 1];
        doc.markText(index, a.x + 0.5, a.y + a.h / 2, b.x + b.w - 0.5, b.y + b.h / 2, kind, kind === 0 ? v.pen.mark : kind === 3 ? "black" : v.pen.shape);
        pick = { text: "", quads: [] };
    }
    Component { id: editor
        Item {
            id: ed
            readonly property var e: leaf.v.editing
            readonly property bool isLine: !!e.line
            readonly property bool isMark: !!e.mark
            readonly property var l: e.line || null
            property bool done: false
            readonly property real size: isLine ? l.size : isMark ? (e.mark.size || 12) : leaf.v.pen.size
            readonly property color ink: isLine ? l.color : isMark ? (e.mark.color || "#111") : leaf.v.pen.text
            readonly property string family: isLine ? (l.mono ? "Liberation Mono" : l.serif ? "Liberation Serif" : "Liberation Sans") : "Liberation Sans"
            readonly property real ex: isLine ? l.x : isMark ? e.mark.x + 2 : e.x
            readonly property real ey: isLine ? l.y : isMark ? e.mark.y + 1 : e.y
            function commit() {
                if (done) return; done = true; const t = box.text;
                if (isLine) { if (t !== l.text && !leaf.doc.editLine(leaf.index, l.i, t)) leaf.v.askCover(leaf.index, l, t); }
                else if (isMark) { if (t !== e.mark.text) { if (t.trim()) leaf.doc.setMark(leaf.index, e.mark.i, t, size, ink); else leaf.doc.removeMark(leaf.index, e.mark.i); } }
                else if (t.trim()) { const ls = t.split("\n"); const w = Math.max(...ls.map(s => fm.advanceWidth(s))) / leaf.k + size * 0.8; leaf.doc.addText(leaf.index, ex - 2, ey - 1, w, ls.length * size * 1.25 + size * 0.4, t, size, ink); }
                if (leaf.v.editing === e) leaf.v.editing = null;
            }
            function cancel() { done = true; leaf.v.editing = null; }
            Component.onCompleted: leaf.v.editor = ed
            Component.onDestruction: if (leaf.v.editor === ed) leaf.v.editor = null
            FontMetrics { id: fm; font: box.font }
            Rectangle { x: ed.ex * leaf.k - 4; y: ed.ey * leaf.k - 3; width: Math.max(box.contentWidth, ed.isLine ? ed.l.w * leaf.k : 60) + 10; height: Math.max(box.contentHeight, ed.isLine ? ed.l.h * leaf.k : 0) + 6
                color: "white"; radius: 3; border.width: 2; border.color: Theme.accent }
            TextEdit {
                id: box
                x: ed.ex * leaf.k; y: ed.ey * leaf.k
                text: ed.isLine ? ed.l.text : ed.isMark ? ed.e.mark.text : ""
                font.family: ed.family; font.pixelSize: ed.size * leaf.k; font.bold: ed.isLine && ed.l.bold; font.italic: ed.isLine && ed.l.italic
                color: ed.ink; selectionColor: Theme.alpha(Theme.accent, 0.5); selectedTextColor: color; selectByMouse: true; persistentSelection: false
                Component.onCompleted: { forceActiveFocus(); if (ed.isLine) selectAll(); else cursorPosition = text.length; }
                onActiveFocusChanged: if (!activeFocus) ed.commit()
                Keys.onPressed: (k) => {
                    if (k.key === Qt.Key_Escape) { ed.cancel(); leaf.v.forceActiveFocus(); k.accepted = true; }
                    else if ((k.key === Qt.Key_Return || k.key === Qt.Key_Enter) && (ed.isLine || k.modifiers & Qt.ControlModifier)) { ed.commit(); leaf.v.forceActiveFocus(); k.accepted = true; }
                }
                Txt { visible: box.text === "" && !ed.isLine; text: "Type here"; color: "#9aa0aa"; font.pixelSize: box.font.pixelSize; font.family: box.font.family }
            }
            // size and colour for new words
            Rectangle {
                visible: !ed.isLine; x: Math.max(0, ed.ex * leaf.k - 4); y: ed.ey * leaf.k > 52 ? ed.ey * leaf.k - 50 : ed.ey * leaf.k + box.contentHeight + 12
                height: 40; width: er.width + 10; radius: Theme.r(20); color: Theme.solidCard
                Row { id: er; anchors.centerIn: parent; spacing: 2
                    Btn { plain: true; implicitHeight: 32; label: "A−"; onClicked: leaf.v.setPen("size", Math.max(5, leaf.v.pen.size - 2)) }
                    Txt { width: 26; height: 32; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; text: Math.round(ed.size) }
                    Btn { plain: true; implicitHeight: 32; label: "A+"; onClicked: leaf.v.setPen("size", leaf.v.pen.size + 2) }
                    Repeater { model: ["#111111", "#1c2a7a", "#d12b2b", "#1e8a3c"]
                        Rectangle { required property string modelData; width: 22; height: 22; radius: 11; color: modelData; anchors.verticalCenter: parent.verticalCenter; border.width: leaf.v.pen.text === modelData ? 3 : 1; border.color: leaf.v.pen.text === modelData ? Theme.text : Theme.alpha(Theme.text, 0.3)
                            MouseArea { anchors.fill: parent; onClicked: leaf.v.setPen("text", parent.modelData) } } }
                    Btn { implicitHeight: 32; label: "Done"; on: true; onClicked: { ed.commit(); leaf.v.forceActiveFocus(); } }
                }
            }
        }
    }
    Pop { id: ctx; property point at; property var mark: null
        Act { shown: ctx.mark !== null; text: "Take it off"; cp: 0xF0A7A; onTriggered: { leaf.doc.removeMark(leaf.index, ctx.mark.i); leaf.v.sel = null; } }
        Act { shown: ctx.mark !== null && ctx.mark.type === "FreeText"; text: "Change the words"; cp: 0xF03EB; onTriggered: leaf.v.editing = { page: leaf.index, mark: ctx.mark } }
        Act { shown: ctx.mark === null; text: "Add words here"; cp: 0xF0284; onTriggered: leaf.v.editing = { page: leaf.index, x: ctx.at.x, y: ctx.at.y - leaf.v.pen.size * 0.7 } }
        Act { shown: ctx.mark === null; text: "Add a sticky note here"; cp: 0xF0188; onTriggered: leaf.v.askNote(leaf.index, ctx.at.x, ctx.at.y) }
        Act { shown: ctx.mark === null; text: "Put today's date here"; cp: 0xF00F0; onTriggered: { leaf.v.placingText = ""; const z = leaf.v.pen.size, t = new Date().toLocaleDateString(Qt.locale(), "d MMMM yyyy"); leaf.doc.addText(leaf.index, ctx.at.x - 2, ctx.at.y - z * 0.7, t.length * z * 0.62 + 10, z * 1.4, t, z, leaf.v.pen.text); } }
        Act { shown: ctx.mark === null; text: "Change the words here"; cp: 0xF03EB; onTriggered: { const l = leaf.doc.lines(leaf.index).find(l => ctx.at.x >= l.x - 2 && ctx.at.x <= l.x + l.w + 2 && ctx.at.y >= l.y - 1 && ctx.at.y <= l.y + l.h + 1); if (l) leaf.v.editing = { page: leaf.index, line: l }; else leaf.v.toast("There are no words there that can be changed"); } }
        Sep {}
        Act { text: "Copy the words on this page"; cp: 0xF018F; onTriggered: { Sys.putText(leaf.doc.copyText(leaf.index)); leaf.v.toast("Copied"); } }
    }
    Pop { id: choices; property var f: null
        Instantiator { model: choices.f ? choices.f.options : []; delegate: Act { required property string modelData; text: modelData; checkable: true; checked: choices.f && choices.f.value === modelData; onTriggered: leaf.doc.setField(leaf.index, choices.f.i, modelData) }
            onObjectAdded: (i, o) => choices.insertItem(i, o); onObjectRemoved: (i, o) => choices.removeItem(o) }
    }
}
