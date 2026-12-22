import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Framecraft
import Framecraft.Pdf
// A PDF, over the folder it came from. Esc goes back.
FocusScope {
    id: v
    property var win: null
    readonly property var self: v
    property bool closeWindow: false         // the window closes too once this is put away
    property alias doc: doc
    property string tool: "select"           // select edit highlight underline strike draw text note box oval line arrow cover blackout
    property real k: 1                       // pixels per point
    property bool fit: true
    property var sel: null                   // the chosen mark
    property var editing: null               // {page, line} or {page, mark} or {page, x, y} for new words
    property string placing: ""              // a signature waiting for a click
    property string placingText: ""          // a date or tick waiting for a click
    property bool drawer: false
    property bool organise: false
    property bool finding: false
    property int hit: -1
    readonly property var hits: doc.found.filter(h => h.first)
    property var after: null                 // what to do once saved
    property var editor: null                // the words being typed right now
    property var signInto: null              // a form's signature box waiting for a signature
    readonly property bool dirty: doc.dirty
    readonly property string title: doc.name
    readonly property var pen: Object.assign({ ink: "#1c2a7a", text: "#111111", mark: "#ffd400", shape: "#d12b2b", width: 1.6, size: 12 }, Conf.all.pdf || {})
    readonly property real maxW: { doc.rev; let m = 1; for (const s of doc.sizes) m = Math.max(m, s.width); return m; }
    readonly property real fitK: Math.max(0.2, Math.min(1.75, (lv.width - 64) / maxW))   // fills the width, but never huge on a wide screen
    readonly property int cur: { lv.contentY; lv.height; const i = lv.indexAt(lv.width / 2 + lv.contentX, lv.contentY + lv.height / 3); return i < 0 ? last : (last = i); }
    property int last: 0
    signal closed()
    onFitKChanged: if (fit) k = fitK
    visible: opacity > 0
    opacity: 0
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }

    function open(p) { pw.text = ""; wrong.visible = false; doc.open(p); tool = "select"; sel = null; editing = null; organise = false; finding = false; fit = true; k = fitK; opacity = 1; forceActiveFocus(); lv.positionViewAtBeginning(); }
    function takeKeys() { findField.input.focus = false; pw.input.focus = false; forceActiveFocus(); }
    function finishEdit() { if (editor) editor.commit(); }
    function close(force) {
        if (editing) { finishEdit(); return; }
        if (doc.dirty && !force) { leave.open(); return; }
        doc.stopFinding(); opacity = 0; closed(); later.restart();
        if (closeWindow) Qt.callLater(() => win.close());
    }
    function setPen(key, val) { const p = Object.assign({}, Conf.all.pdf || {}); p[key] = val; Conf.set("pdf", p); }
    function use(t) { finishEdit(); tool = t; sel = null; editing = null; placing = ""; placingText = ""; forceActiveFocus(); }
    function zoomTo(z, cx, cy) {
        z = Math.max(0.2, Math.min(8, z)); if (Math.abs(z - k) < 1e-4) return;
        cx = cx ?? lv.width / 2; cy = cy ?? lv.height / 2;
        const ax = (lv.contentX + cx) / k, ay = lv.contentY + cy, i = Math.max(0, lv.indexAt(lv.width / 2 + lv.contentX, ay)), it = lv.itemAtIndex(i), off = it ? (ay - it.y) / k : 0;
        fit = false; k = z;
        Qt.callLater(() => { lv.positionViewAtIndex(i, ListView.Beginning); lv.contentY += off * k - cy; lv.contentX = Math.max(0, Math.min(ax * k - cx, lv.contentWidth - lv.width)); lv.returnToBounds(); });
    }
    function fitWidth() { fit = true; k = fitK; }
    function goPage(n, y) {
        n = Math.max(0, Math.min(doc.pages - 1, n)); lv.positionViewAtIndex(n, ListView.Beginning);
        if (y !== undefined) Qt.callLater(() => { const it = lv.itemAtIndex(n); if (it) { lv.contentY = it.y + y * k - lv.height / 3; lv.returnToBounds(); } });
        else lv.contentY -= 12;
    }
    function save() {
        finishEdit();
        if (!doc.dirty) return;
        if (doc.waitingBlackOuts > 0) { blacks.thenSave = true; blacks.open(); return; }
        if (!doc.writable) { exporter.show("pdf"); return; }
        doc.save();
    }
    function nextHit(d) { const n = hits.length; if (!n) return; hit = ((hit < 0 ? (d > 0 ? -1 : 0) : hit) + d + n) % n; const h = hits[hit]; goPage(h.page, h.y); }
    function toast(t, bad) { win.toast(t, bad); }
    function askBlackOut() { blacks.open(); }
    function exportPages(l) { exporter.only = l; exporter.show("pdf"); }
    function useSignInBox(file) {
        const r = signInto; signInto = null; const s = Signatures.sizeOf(file); if (!r || !s.width) return;
        let w = r.w, h = w * s.height / s.width; if (h > r.h) { h = r.h; w = h * s.width / s.height; }
        doc.addImage(r.page, r.x + (r.w - w) / 2, r.y + (r.h - h) / 2, w, h, file);
    }
    onOrganiseChanged: if (organise) org.forceActiveFocus(); else forceActiveFocus()

    // once it has faded out, the file and its pictures are let go (unless saving is still going on)
    Timer { id: later; interval: 400; onTriggered: if (!v.visible && !doc.jobs.length) doc.release(); else if (!v.visible) restart(); }
    PdfDoc { id: doc
        onFailed: (why) => { if (v.visible && doc.ready) v.toast(why, true); }
        onDone: (what, file, ok, why) => {
            if (!ok) { v.toast(why || "It didn't work", true); v.after = null; return; }
            v.toast(what === "save" ? "Saved" : "Saved “" + file.split("/").pop() + "”");
            if (v.after) { const a = v.after; v.after = null; a(); }
        }
        onFoundOn: (p) => { if (v.hit < 0) v.nextHit(1); }
        onChanged: (p) => { if (v.sel && (p === -1 || p === v.sel.page)) v.sel = null; }
    }
    Keys.onPressed: (e) => {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier; e.accepted = true;
        if (ctrl && e.key === Qt.Key_Z) shift ? doc.redo() : doc.undo();
        else if (ctrl && e.key === Qt.Key_Y) doc.redo();
        else if (ctrl && e.key === Qt.Key_S) shift ? exporter.show("pdf") : v.save();
        else if (ctrl && e.key === Qt.Key_F) { finding = true; findField.input.forceActiveFocus(); findField.input.selectAll(); }
        else if (ctrl && (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal)) zoomTo(k * 1.25);
        else if (ctrl && e.key === Qt.Key_Minus) zoomTo(k / 1.25);
        else if (ctrl && e.key === Qt.Key_0) fitWidth();
        else if (e.key === Qt.Key_Escape) { if (placing || placingText) { placing = ""; placingText = ""; } else if (sel) sel = null; else if (organise) organise = false; else if (drawer) drawer = false; else if (finding) { finding = false; doc.stopFinding(); } else if (tool !== "select") use("select"); else close(); }
        else if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && sel) { doc.removeMark(sel.page, sel.i); sel = null; }
        else if (e.key === Qt.Key_PageDown || e.key === Qt.Key_Right && !ctrl) goPage(cur + 1);
        else if (e.key === Qt.Key_PageUp || e.key === Qt.Key_Left && !ctrl) goPage(cur - 1);
        else if (e.key === Qt.Key_Down) lv.flick(0, -900);
        else if (e.key === Qt.Key_Up) lv.flick(0, 900);
        else if (e.key === Qt.Key_Home) goPage(0);
        else if (e.key === Qt.Key_End) goPage(doc.pages - 1);
        else if (e.key === Qt.Key_Backspace && !sel) close();
        else e.accepted = false;
    }

    Rectangle { anchors.fill: parent; color: Theme.bg }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton; onClicked: v.close() }

    // ---- the pages
    ListView {
        id: lv
        visible: doc.ready && !v.organise
        anchors { top: head.bottom; bottom: parent.bottom; left: parent.left; right: drawerBox.left }
        clip: true; spacing: 16; cacheBuffer: 1200; reuseItems: false
        topMargin: 8; bottomMargin: 80
        model: doc.ready ? doc.pages : 0
        contentWidth: Math.max(width, v.maxW * v.k + 64)
        flickableDirection: Flickable.AutoFlickIfNeeded; boundsBehavior: Flickable.StopAtBounds
        interactive: false
        ScrollBar.vertical: Bar {}
        ScrollBar.horizontal: Bar { orientation: Qt.Horizontal }
        delegate: PdfLeaf { view: self; list: lv }
        WheelHandler { acceptedModifiers: Qt.ControlModifier; onWheel: (w) => v.zoomTo(v.k * (w.angleDelta.y > 0 ? 1.15 : 1 / 1.15), point.position.x, point.position.y) }
        WheelHandler { acceptedModifiers: Qt.NoModifier; onWheel: (w) => { lv.contentY = Math.max(-lv.topMargin, Math.min(lv.contentY - (w.pixelDelta.y || w.angleDelta.y * 1.1), lv.contentHeight - lv.height + lv.bottomMargin + lv.originY)); lv.contentX = Math.max(0, Math.min(lv.contentX - (w.pixelDelta.x || w.angleDelta.x), lv.contentWidth - lv.width)); } }
        WheelHandler { acceptedModifiers: Qt.ShiftModifier; onWheel: (w) => lv.contentX = Math.max(0, Math.min(lv.contentX - w.angleDelta.y, lv.contentWidth - lv.width)) }
    }
    Organise { id: org; view: v; visible: v.organise; anchors { top: head.bottom; bottom: parent.bottom; left: parent.left; right: parent.right } }

    // locked, or not readable
    Column {
        anchors.centerIn: parent; spacing: 14; width: 340; visible: doc.locked
        Ico { cp: 0xF033E; size: 46; color: Theme.dim; anchors.horizontalCenter: parent.horizontalCenter }
        Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; heading: true; font.pixelSize: 18; weight: 650; text: "This PDF has a password" }
        Field { id: pw; width: parent.width; hint: "Password"; input.echoMode: TextInput.Password; onAccepted: { if (!doc.unlock(text)) { wrong.visible = true; input.selectAll(); } else { text = ""; input.focus = false; v.fitWidth(); v.forceActiveFocus(); } } }
        Txt { id: wrong; visible: false; width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.bad; text: "That isn't it" }
        onVisibleChanged: if (visible) Qt.callLater(() => pw.input.forceActiveFocus())
    }
    Column {
        anchors.centerIn: parent; spacing: 14; width: 380; visible: !doc.ready && !doc.locked && doc.error !== ""
        Ico { cp: 0xF0226; size: 46; color: Theme.dim; anchors.horizontalCenter: parent.horizontalCenter }
        Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; heading: true; font.pixelSize: 18; weight: 650; text: "This PDF can't be opened" }
        Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.dim; wrapMode: Text.Wrap; text: doc.error }
        Btn { anchors.horizontalCenter: parent.horizontalCenter; label: "Open in another app"; onClicked: v.win.openWith([doc.path]) }
    }

    // ---- top bar
    Item {
        id: head
        width: parent.width; height: 58; z: 5
        Btn { id: bk; x: 12; anchors.verticalCenter: parent.verticalCenter; plain: true; icon: 0xF004D; tip: "Back (Esc)"; onClicked: v.close() }
        Column {
            anchors { left: bk.right; leftMargin: 10; right: tools.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            Txt { width: parent.width; text: doc.name; heading: true; weight: 650; font.pixelSize: 15; elide: Text.ElideMiddle }
            Txt { width: parent.width; font.pixelSize: Theme.small; color: doc.dirty ? Theme.accent : Theme.dim; elide: Text.ElideRight
                text: !doc.ready ? "" : (doc.pages === 1 ? "1 page" : "Page " + (v.cur + 1) + " of " + doc.pages) + (doc.dirty ? "  ·  Not saved yet" : "") }
        }
        // the tools, in one calm pill
        Rectangle {
            id: tools
            visible: doc.ready && !v.organise
            anchors.centerIn: parent; anchors.horizontalCenterOffset: v.width < 1180 ? -60 : 0
            height: 44; radius: Theme.r(22); width: tr.width + 12; color: Theme.alpha(Theme.cardHi, 0.45)
            Row { id: tr; anchors.centerIn: parent; spacing: 2
                Tool { t: "select"; icon: 0xF01BF; tip: "Select and move (V)" }
                Tool { t: "edit"; icon: 0xF03EB; tip: "Change words in the PDF (E)" }
                Tool { t: v.tool === "underline" || v.tool === "strike" ? v.tool : "highlight"; icon: v.tool === "underline" ? 0xF0287 : v.tool === "strike" ? 0xF0280 : 0xF0652; tip: "Highlight (H)"; menu: markMenu }
                Tool { t: "draw"; icon: 0xF0F49; tip: "Draw (D)" }
                Tool { t: "text"; icon: 0xF0284; tip: "Add words (T)" }
                Tool { t: ["box", "oval", "line", "arrow", "cover"].includes(v.tool) ? v.tool : "box"; icon: ({ box: 0xF0763, oval: 0xF0766, line: 0xF0374, arrow: 0xF005C, cover: 0xF01FE })[["box", "oval", "line", "arrow", "cover"].includes(v.tool) ? v.tool : "box"]; tip: "Shapes"; menu: shapeMenu }
                Tool { t: "note"; icon: 0xF0188; tip: "Sticky note" }
                Tool { t: "blackout"; icon: 0xF06D1; tip: "Black out, for good" }
                Rectangle { width: 1; height: 22; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                Btn { plain: !v.drawer; on: v.drawer; implicitHeight: 36; icon: 0xF0DFC; tip: "Signatures"; onClicked: v.drawer = !v.drawer }
            }
        }
        Row {
            id: acts; spacing: 4
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            Btn { plain: true; icon: 0xF054C; tip: "Undo (Ctrl Z)"; enabled: doc.canUndo; visible: doc.ready; onClicked: doc.undo() }
            Btn { plain: true; icon: 0xF044E; tip: "Redo (Ctrl Shift Z)"; enabled: doc.canRedo; visible: doc.ready; onClicked: doc.redo() }
            Btn { plain: !v.finding; on: v.finding; icon: 0xF0349; tip: "Find (Ctrl F)"; visible: doc.ready && !v.organise; onClicked: { v.finding = !v.finding; if (v.finding) findField.input.forceActiveFocus(); else { doc.stopFinding(); findField.input.focus = false; v.forceActiveFocus(); } } }
            Btn { plain: !v.organise; on: v.organise; icon: 0xF11D9; tip: "Pages: turn, move, take out, add"; visible: doc.ready; onClicked: { v.organise = !v.organise; v.sel = null; } }
            Btn { plain: true; icon: 0xF01D9; tip: "More"; onClicked: more.popup(this, width - 260, height + 6) }
            Btn { visible: doc.ready; label: "Save"; icon: 0xF0193; on: doc.dirty; enabled: doc.dirty && !doc.jobs.length; onClicked: v.save() }
        }
    }
    component Tool: Btn {
        property string t; property var menu: null
        implicitHeight: 36; plain: v.tool !== t; on: v.tool === t
        onClicked: (m) => { if (menu && v.tool === t) menu.popup(this, 0, height + 8); else v.use(t); }
        Rectangle { visible: parent.menu !== null; width: 5; height: 5; radius: 3; color: parent.on ? Theme.inkAccent : Theme.faint; anchors { right: parent.right; bottom: parent.bottom; margins: 5 } }
    }
    Shortcut { sequences: ["V"]; enabled: v.visible && !v.editing && !findField.input.activeFocus; onActivated: v.use("select") }
    Shortcut { sequences: ["E"]; enabled: v.visible && !v.editing && !findField.input.activeFocus; onActivated: v.use("edit") }
    Shortcut { sequences: ["H"]; enabled: v.visible && !v.editing && !findField.input.activeFocus; onActivated: v.use("highlight") }
    Shortcut { sequences: ["D"]; enabled: v.visible && !v.editing && !findField.input.activeFocus; onActivated: v.use("draw") }
    Shortcut { sequences: ["T"]; enabled: v.visible && !v.editing && !findField.input.activeFocus; onActivated: v.use("text") }

    Pop { id: markMenu
        Act { text: "Highlight"; cp: 0xF0652; onTriggered: v.use("highlight") }
        Act { text: "Underline"; cp: 0xF0287; onTriggered: v.use("underline") }
        Act { text: "Strike through"; cp: 0xF0280; onTriggered: v.use("strike") }
        Sep {}
        Colours { key: "mark"; list: ["#ffd400", "#7ce38b", "#ff8ad8", "#7cc8ff", "#ff9d4d"] }
    }
    Pop { id: shapeMenu
        Act { text: "Box"; cp: 0xF0763; onTriggered: v.use("box") }
        Act { text: "Circle"; cp: 0xF0766; onTriggered: v.use("oval") }
        Act { text: "Line"; cp: 0xF0374; onTriggered: v.use("line") }
        Act { text: "Arrow"; cp: 0xF005C; onTriggered: v.use("arrow") }
        Act { text: "White-out"; cp: 0xF01FE; onTriggered: v.use("cover") }
        Sep {}
        Colours { key: "shape"; list: ["#d12b2b", "#1c2a7a", "#111111", "#1e8a3c", "#e07b00"] }
    }
    component Colours: MenuItem {
        id: cs; property string key; property var list: []
        height: 44; hoverEnabled: false; background: null
        contentItem: Row { spacing: 8; leftPadding: 10
            Repeater { model: cs.list
                Rectangle { required property string modelData; width: 24; height: 24; radius: 12; color: modelData; anchors.verticalCenter: parent.verticalCenter
                    border.width: v.pen[cs.key] === modelData ? 3 : 1; border.color: v.pen[cs.key] === modelData ? Theme.text : Theme.alpha(Theme.text, 0.25)
                    MouseArea { anchors.fill: parent; onClicked: v.setPen(cs.key, parent.modelData) } } } }
    }
    Pop { id: more; implicitWidth: 290
        Act { text: "A note on this PDF"; cp: 0xF039D; onTriggered: Notes.openNew(doc.path) }
        Instantiator { model: { Notes.all; return v.visible ? Notes.pinnedTo(doc.path) : []; }
            delegate: Act { required property var modelData; text: "Note: " + modelData.title; cp: 0xF11D7; onTriggered: Notes.open(modelData.path) }
            onObjectAdded: (i, o) => more.insertItem(1 + i, o); onObjectRemoved: (i, o) => more.removeItem(o) }
        Sep {}
        Act { text: "Save a copy…"; cp: 0xF0193; keys: "Ctrl Shift S"; enabled: doc.ready; onTriggered: exporter.show("pdf") }
        Act { text: "Export…"; cp: 0xF0207; enabled: doc.ready; onTriggered: exporter.show("") }
        Act { text: "Make it searchable…"; cp: 0xF0349; enabled: doc.ready; onTriggered: exporter.show("ocr") }
        Act { text: "Make it smaller…"; cp: 0xF0C3D; enabled: doc.ready; onTriggered: exporter.show("smaller") }
        Sep {}
        Act { text: "Copy this page's words"; cp: 0xF018F; enabled: doc.ready; onTriggered: { Sys.putText(doc.copyText(v.cur)); v.toast("Copied"); } }
        Act { text: "Fit to width"; cp: 0xF0293; keys: "Ctrl 0"; enabled: doc.ready; onTriggered: v.fitWidth() }
        Act { text: "Open in another app"; cp: 0xF03CC; onTriggered: v.win.openWith([doc.path]) }
    }

    // ---- find
    Rectangle {
        visible: v.finding && !v.organise; z: 6
        anchors { top: head.bottom; right: drawerBox.left; rightMargin: 16 }
        width: 380; height: 52; radius: Theme.r(18); color: Theme.solidCard
        Row { anchors { fill: parent; margins: 8 } spacing: 6
            Field { id: findField; width: 220; icon: 0xF0349; hint: "Find in this PDF"; clearable: true
                onEdited: findLater.restart()
                onAccepted: { if (findLater.running) { findLater.stop(); v.hit = -1; doc.find(text); } else v.nextHit(Sys.modifiers() & Qt.ShiftModifier ? -1 : 1); }
                Keys.onEscapePressed: { v.finding = false; doc.stopFinding(); input.focus = false; v.forceActiveFocus(); }
                Timer { id: findLater; interval: 300; onTriggered: { v.hit = -1; doc.find(findField.text); } } }
            Txt { width: 52; height: 36; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; color: Theme.dim; text: v.hits.length ? (v.hit + 1) + "/" + v.hits.length + (doc.searching ? "…" : "") : doc.searching ? "…" : findField.text ? "None" : "" }
            Btn { plain: true; icon: 0xF0143; tip: "Previous"; enabled: v.hits.length > 0; onClicked: v.nextHit(-1) }
            Btn { plain: true; icon: 0xF0140; tip: "Next"; enabled: v.hits.length > 0; onClicked: v.nextHit(1) }
        }
    }

    // ---- page and zoom, bottom left
    Rectangle {
        visible: doc.ready && !v.organise && lv.count > 0; z: 6
        anchors { left: parent.left; bottom: parent.bottom; margins: 16 }
        height: 40; radius: Theme.r(20); width: zr.width + 12; color: Theme.alpha(Theme.solidCard, 0.94)
        Row { id: zr; anchors.centerIn: parent; spacing: 2
            Btn { plain: true; implicitHeight: 32; icon: 0xF0374; tip: "Smaller (Ctrl −)"; onClicked: v.zoomTo(v.k / 1.25) }
            Txt { width: 52; height: 32; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 13; weight: 600; text: Math.round(v.k * 100 / 1.333) + "%"
                MouseArea { anchors.fill: parent; onClicked: v.fitWidth() } }
            Btn { plain: true; implicitHeight: 32; icon: 0xF0415; tip: "Bigger (Ctrl +)"; onClicked: v.zoomTo(v.k * 1.25) }
            Btn { plain: !v.fit; on: v.fit; implicitHeight: 32; icon: 0xF0293; tip: "Fit to width"; onClicked: v.fitWidth() }
        }
    }
    // waiting black-outs, and running jobs, bottom right
    Row {
        z: 6; spacing: 8; anchors { right: drawerBox.left; bottom: parent.bottom; margins: 16 }
        Rectangle { visible: doc.waitingBlackOuts > 0; height: 40; radius: Theme.r(20); width: br.width + 24; color: Theme.alpha(Theme.solidCard, 0.94)
            Row { id: br; anchors.centerIn: parent; spacing: 10
                Txt { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13; text: doc.waitingBlackOuts === 1 ? "1 black-out not done yet" : doc.waitingBlackOuts + " black-outs not done yet" }
                Btn { implicitHeight: 30; label: "Black out now"; on: true; tint: Theme.bad; onClicked: blacks.open() } } }
        Repeater { model: doc.jobs
            Rectangle { required property var modelData; width: 230; height: 40; radius: Theme.r(20); color: Theme.solidCard; clip: true
                Rectangle { height: parent.height; radius: parent.radius; width: parent.width * Math.max(0.08, parent.modelData.progress >= 0 ? parent.modelData.progress : 0.5); color: Theme.alpha(Theme.accent, 0.4); Behavior on width { NumberAnimation { duration: 160 } } }
                Txt { anchors.fill: parent; leftPadding: 16; rightPadding: 40; font.pixelSize: 13; weight: 600; text: parent.modelData.title; elide: Text.ElideRight }
                Btn { plain: true; implicitHeight: 30; icon: 0xF0156; tip: "Stop"; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } onClicked: doc.cancelJobs() } } }
    }

    // ---- signatures
    Item { id: drawerBox; width: v.drawer && !v.organise ? 310 : 0; anchors { top: head.bottom; bottom: parent.bottom; right: parent.right } clip: true
        Behavior on width { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        SignDrawer { view: v; width: 310; height: parent.height; x: 0 } }
    // what's being dragged out of the drawer
    Image { id: ghost; property string file; z: 50; visible: file !== ""; opacity: 0.75; fillMode: Image.PreserveAspectFit; source: file ? "file://" + file : ""
        Drag.active: file !== ""; Drag.keys: ["framecraft/signature"]; Drag.hotSpot.x: width / 2; Drag.hotSpot.y: height / 2 }
    function dragSign(file, w, h, x, y) { ghost.file = file; ghost.width = w; ghost.height = h; ghost.x = x - w / 2; ghost.y = y - h / 2; }
    function moveSign(x, y) { ghost.x = x - ghost.width / 2; ghost.y = y - ghost.height / 2; }
    function dropSign() { if (ghost.file) ghost.Drag.drop(); ghost.file = ""; }

    PdfExport { id: exporter; view: v }

    // ---- questions
    Sheet { id: leave; title: "Save the changes to “" + doc.name + "”?"
        Txt { width: parent.width; color: Theme.dim; wrapMode: Text.Wrap; text: doc.writable ? "The old version goes to the trash, so it can be got back." : "This file can't be changed where it is, so it'll be saved as a copy." }
        buttons: [ Btn { label: "Don't save"; tint: Theme.bad; onClicked: { leave.close(); v.close(true); } },
                   Btn { label: "Cancel"; onClicked: { leave.close(); v.closeWindow = false; } },
                   Btn { label: "Save"; on: true; focus: true; onClicked: { leave.close(); v.after = () => v.close(true); v.save(); } } ]
    }
    Sheet { id: blacks; property bool thenSave: false; onClosed: Qt.callLater(() => thenSave = false); title: doc.waitingBlackOuts === 1 ? "Black out 1 place for good?" : "Black out " + doc.waitingBlackOuts + " places for good?"
        Txt { width: parent.width; color: Theme.dim; wrapMode: Text.Wrap; text: "The words, pictures and drawings under the black boxes are taken out of the file, so nobody can copy or uncover them. Undo still works until the window is closed." }
        buttons: [ Btn { label: "Not yet"; onClicked: { blacks.close(); v.after = null; blacks.thenSave = false; } },
                   Btn { label: "Black out"; on: true; tint: Theme.bad; focus: true; onClicked: { const s = blacks.thenSave || v.after; blacks.thenSave = false; blacks.close(); doc.blackOut(); if (s) v.save(); } } ]
    }
    Sheet { id: cover; property var q: ({}); title: "These words can't be changed in place"
        Txt { width: parent.width; color: Theme.dim; wrapMode: Text.Wrap; text: (cover.q.why ? cover.q.why.charAt(0).toUpperCase() + cover.q.why.slice(1) + ". " : "") + "They can be covered with white and written again on top, in a similar font." }
        buttons: [ Btn { label: "Cancel"; onClicked: cover.close() },
                   Btn { label: "Cover and write"; on: true; focus: true; onClicked: { cover.close(); doc.coverLine(cover.q.page, cover.q.line, cover.q.text); } } ]
    }
    function askCover(page, line, text) { cover.q = { page: page, line: line, text: text, why: doc.error }; cover.open(); }
    Sheet { id: noteSheet; property var at: null; title: "Sticky note"
        Rectangle { width: parent.width; height: 130; radius: Theme.r(14); color: Theme.alpha(Theme.bg, 0.4)
            TextEdit { id: noteText; anchors { fill: parent; margins: 12 } wrapMode: TextEdit.Wrap; color: Theme.text; font.family: Theme.font; font.pixelSize: 14; selectionColor: Theme.accent } }
        buttons: [ Btn { label: "Cancel"; onClicked: noteSheet.close() }, Btn { label: "Add note"; on: true; onClicked: { noteSheet.close(); if (noteText.text.trim()) doc.addNote(noteSheet.at.page, noteSheet.at.x, noteSheet.at.y, noteText.text); } } ]
        onOpened: { noteText.text = ""; noteText.forceActiveFocus(); }
    }
    function askNote(page, x, y) { noteSheet.at = { page: page, x: x, y: y }; noteSheet.open(); }
}
