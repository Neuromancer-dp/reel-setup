import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Framecraft
import Framecraft.Media
// One picture: look, zoom, crop, change the colours, draw on it, save
FocusScope {
    id: ip
    required property var gal
    property alias doc: pd
    property string tool: "view"            // view crop look pen highlight arrow line box oval text blur pixelate
    property real zoom: 1                    // 1 fits the screen
    property var draft: null                 // a mark being made, in fractions of the picture
    property var after: null
    readonly property var pen: Object.assign({ color: "#ff3b30", width: 5, size: 0.05 }, Conf.all.pic || {})
    readonly property bool marking: ["pen", "highlight", "arrow", "line", "box", "oval", "text", "blur", "pixelate"].includes(tool)
    readonly property real ratio: pd.shown.height > 0 ? pd.shown.width / pd.shown.height : 1
    readonly property real fitW: Math.max(1, Math.min(stage.width - 48, (stage.height - 48) * ratio))
    readonly property real fitH: fitW / ratio
    readonly property real pw: fitW * zoom
    readonly property real ph: fitH * zoom
    readonly property real actual: pd.size.width > 0 ? pd.size.width / fitW / (Screen.devicePixelRatio || 1) : 1   // zoom where one picture pixel is one screen pixel

    function open(p) { pd.open(p); tool = "view"; zoom = 1; draft = null; }
    function setPen(k, val) { const p = Object.assign({}, Conf.all.pic || {}); p[k] = val; Conf.set("pic", p); }
    function use(t) { if (editor.visible) editor.commit(); tool = tool === t && t !== "view" ? "view" : t; draft = null; if (tool === "crop") crop.reset(); forceActiveFocus(); }
    function zoomTo(z, cx, cy) {
        z = Math.max(1, Math.min(Math.max(8, actual * 4), z)); if (Math.abs(z - zoom) < 1e-4) return;
        cx = cx ?? fl.width / 2; cy = cy ?? fl.height / 2;
        const fx = (fl.contentX + cx - holder.x) / pw, fy = (fl.contentY + cy - holder.y) / ph;
        zoom = z;
        Qt.callLater(() => { fl.contentX = Math.max(0, Math.min(fx * pw + holder.x - cx, fl.contentWidth - fl.width)); fl.contentY = Math.max(0, Math.min(fy * ph + holder.y - cy, fl.contentHeight - fl.height)); });
    }
    function save() {
        if (editor.visible) editor.commit();
        if (!pd.dirty) return;
        if (!pd.writable) { exporter.show(); return; }
        pd.save();
    }
    function saveThen(f) { after = f; save(); }
    function rotate(a) { pd.push({ t: "rotate", a: a }); }
    function flip(h) { pd.push({ t: "flip", h: h }); }
    function frac(m) { return [Math.max(0, Math.min(1, m.x / pw)), Math.max(0, Math.min(1, m.y / ph))]; }

    PicDoc {
        id: pd
        onDone: (what, file, ok, why) => {
            if (!ok) { ip.gal.toast(why || "It didn't work", true); ip.after = null; return; }
            ip.gal.toast(what === "save" ? "Saved" : "Saved “" + file.split("/").pop() + "”");
            if (what === "export" && file.slice(0, file.lastIndexOf("/")) === pd.path.slice(0, pd.path.lastIndexOf("/"))) ip.gal.list = pd.siblings(pd.path);
            if (ip.after) { const a = ip.after; ip.after = null; a(); }
        }
        onOpened: if (ready) ip.zoom = 1
    }

    Keys.onPressed: (e) => {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier; e.accepted = true;
        if (ctrl && e.key === Qt.Key_Z) shift ? pd.redo() : pd.undo();
        else if (ctrl && e.key === Qt.Key_Y) pd.redo();
        else if (ctrl && e.key === Qt.Key_S) shift ? exporter.show() : save();
        else if (ctrl && e.key === Qt.Key_C) { pd.copy(); gal.toast("Copied the picture"); }
        else if (e.key === Qt.Key_Escape) { if (draft) draft = null; else if (tool !== "view") use("view"); else gal.close(); }
        else if (tool === "crop" && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) crop.apply();
        else if (e.key === Qt.Key_Left && zoom === 1) gal.step(-1);
        else if (e.key === Qt.Key_Right && zoom === 1) gal.step(1);
        else if (e.key === Qt.Key_Left) fl.contentX = Math.max(0, fl.contentX - 120);
        else if (e.key === Qt.Key_Right) fl.contentX = Math.min(fl.contentWidth - fl.width, fl.contentX + 120);
        else if (e.key === Qt.Key_Up) fl.contentY = Math.max(0, fl.contentY - 120);
        else if (e.key === Qt.Key_Down) fl.contentY = Math.min(fl.contentHeight - fl.height, fl.contentY + 120);
        else if (e.key === Qt.Key_PageDown) gal.step(1);
        else if (e.key === Qt.Key_PageUp) gal.step(-1);
        else if (e.key === Qt.Key_Home) gal.show(gal.list[0]);
        else if (e.key === Qt.Key_End) gal.show(gal.list[gal.list.length - 1]);
        else if (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) zoomTo(zoom * 1.4);
        else if (e.key === Qt.Key_Minus) zoomTo(zoom / 1.4);
        else if (e.key === Qt.Key_0) zoomTo(1);
        else if (e.key === Qt.Key_1) zoomTo(actual);
        else if (e.key === Qt.Key_Delete) trash.open();
        else if (e.key === Qt.Key_Backspace) gal.close();
        else if (!ctrl && e.key === Qt.Key_C) use("crop");
        else if (!ctrl && e.key === Qt.Key_A) use("look");
        else if (!ctrl && e.key === Qt.Key_D) use("pen");
        else if (!ctrl && e.key === Qt.Key_T) use("text");
        else if (!ctrl && e.key === Qt.Key_B) use("blur");
        else if (!ctrl && e.key === Qt.Key_R) rotate(shift ? -90 : 90);
        else e.accepted = false;
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton | Qt.ForwardButton; onClicked: (m) => m.button === Qt.BackButton ? ip.gal.close() : null }

    // ---- the picture
    Item {
        id: stage
        anchors { top: head.bottom; bottom: parent.bottom; bottomMargin: ip.tool === "crop" ? 64 : 0; left: parent.left; right: side.left }
        Flickable {
            id: fl
            anchors.fill: parent; clip: true
            contentWidth: Math.max(width, ip.pw + 48); contentHeight: Math.max(height, ip.ph + 48)
            interactive: ip.zoom > 1 && ip.tool === "view"; boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: Bar {}
            ScrollBar.horizontal: Bar { orientation: Qt.Horizontal }
            Item {
                id: holder
                x: (fl.contentWidth - ip.pw) / 2; y: (fl.contentHeight - ip.ph) / 2; width: ip.pw; height: ip.ph
                // see-through parts show as a quiet check
                Image { anchors.fill: parent; visible: pd.ready; fillMode: Image.Tile; source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16'><rect width='16' height='16' fill='%23d8d8d8'/><rect width='8' height='8' fill='%23f2f2f2'/><rect x='8' y='8' width='8' height='8' fill='%23f2f2f2'/></svg>"; opacity: 0.9; z: -1 }
                PicView { id: view; anchors.fill: parent; doc: pd; opacity: pd.ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.fast } } }
                AnimatedImage {   // moving GIFs and WebPs move, until something is changed
                    id: moving; anchors.fill: parent; visible: frameCount > 1 && !pd.dirty && ip.tool === "view"
                    source: pd.ready && /\.(gif|webp|apng)$/i.test(pd.path) ? "file://" + pd.path.split("/").map(encodeURIComponent).join("/") : ""; cache: false
                }
                // drawing
                MouseArea {
                    id: drawArea
                    anchors.fill: parent; enabled: ip.marking; hoverEnabled: true
                    cursorShape: ip.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                    onPressed: (m) => {
                        if (editor.visible) { editor.commit(); return; }
                        const f = ip.frac(m);
                        if (ip.tool === "text") { editor.at = f; editor.show(); return; }
                        if (ip.tool === "pen" || ip.tool === "highlight") ip.draft = { kind: ip.tool, pts: [f] };
                        else ip.draft = { kind: ip.tool, a: f, b: f };
                    }
                    onPositionChanged: (m) => {
                        if (!ip.draft || !pressed) return; const f = ip.frac(m), d = Object.assign({}, ip.draft);
                        if (d.pts) { const last = d.pts[d.pts.length - 1]; if (Math.hypot((f[0] - last[0]) * ip.pw, (f[1] - last[1]) * ip.ph) < 2) return; d.pts = d.pts.concat([f]); }
                        else { d.b = f; if (m.modifiers & Qt.ShiftModifier && (d.kind === "box" || d.kind === "oval")) { const s = Math.max(Math.abs(f[0] - d.a[0]) * ip.pw, Math.abs(f[1] - d.a[1]) * ip.ph); d.b = [d.a[0] + Math.sign(f[0] - d.a[0]) * s / ip.pw, d.a[1] + Math.sign(f[1] - d.a[1]) * s / ip.ph]; } }
                        ip.draft = d;
                    }
                    onReleased: {
                        const d = ip.draft; ip.draft = null; if (!d) return;
                        const o = { t: "mark", kind: d.kind, color: ip.pen.color, width: ip.pen.width };
                        if (d.pts) o.pts = d.pts;
                        else {
                            if (Math.abs(d.a[0] - d.b[0]) * ip.pw < 4 && Math.abs(d.a[1] - d.b[1]) * ip.ph < 4) return;
                            o.a = d.a; o.b = d.b; o.x = Math.min(d.a[0], d.b[0]); o.y = Math.min(d.a[1], d.b[1]); o.w = Math.abs(d.a[0] - d.b[0]); o.h = Math.abs(d.a[1] - d.b[1]);
                        }
                        pd.push(o);
                    }
                }
                Canvas {
                    id: ink
                    anchors.fill: parent; visible: ip.draft !== null
                    property var d: ip.draft
                    onDChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"); c.reset(); const d = ip.draft; if (!d) return;
                        const unit = Math.hypot(width, height) / 1000, w = ip.pen.width * unit;
                        c.strokeStyle = ip.pen.color; c.fillStyle = ip.pen.color; c.lineCap = "round"; c.lineJoin = "round"; c.lineWidth = w;
                        const P = (f) => [f[0] * width, f[1] * height];
                        if (d.pts) {
                            if (d.kind === "highlight") { c.globalAlpha = 0.42; c.lineWidth = w * 4; c.lineCap = "butt"; }
                            c.beginPath(); const s = P(d.pts[0]); c.moveTo(s[0], s[1]); for (const p of d.pts) { const q = P(p); c.lineTo(q[0], q[1]); } c.stroke(); return;
                        }
                        const a = P(d.a), b = P(d.b), x = Math.min(a[0], b[0]), y = Math.min(a[1], b[1]), rw = Math.abs(a[0] - b[0]), rh = Math.abs(a[1] - b[1]);
                        if (d.kind === "blur" || d.kind === "pixelate") { c.fillStyle = Qt.rgba(1, 1, 1, 0.25); c.fillRect(x, y, rw, rh); c.lineWidth = 1.5; c.strokeStyle = "white"; c.setLineDash([5, 4]); c.strokeRect(x, y, rw, rh); return; }
                        if (d.kind === "box") { c.strokeRect(x, y, rw, rh); return; }
                        if (d.kind === "oval") { c.beginPath(); c.ellipse(x, y, rw, rh); c.stroke(); return; }
                        c.beginPath(); c.moveTo(a[0], a[1]); c.lineTo(b[0], b[1]); c.stroke();
                        if (d.kind === "arrow") { const ang = Math.atan2(b[1] - a[1], b[0] - a[0]), len = Math.min(w * 4.5, Math.hypot(b[0] - a[0], b[1] - a[1]) * 0.6); c.beginPath(); c.moveTo(b[0], b[1]); c.lineTo(b[0] - Math.cos(ang - 0.45) * len, b[1] - Math.sin(ang - 0.45) * len); c.lineTo(b[0] - Math.cos(ang + 0.45) * len, b[1] - Math.sin(ang + 0.45) * len); c.closePath(); c.fill(); }
                    }
                }
                // typing words onto the picture
                TextArea {
                    id: editor
                    property var at: [0, 0]
                    visible: false; z: 5
                    x: at[0] * ip.pw - leftPadding; y: at[1] * ip.ph - topPadding
                    width: Math.max(80, Math.min(implicitWidth, ip.pw - x)); padding: 2
                    font.family: Theme.font; font.weight: Font.Bold; font.pixelSize: Math.max(8, ip.pen.size * ip.ph)
                    color: ip.pen.color; placeholderText: "Type, then click outside"; placeholderTextColor: Theme.alpha(ip.pen.color, 0.6)
                    background: Rectangle { color: "transparent"; border.width: 1; border.color: Theme.alpha(Theme.accent, 0.8); radius: 4 }
                    function show() { text = ""; visible = true; forceActiveFocus(); }
                    function commit() { const t = text.trim(); visible = false; if (t) pd.push({ t: "mark", kind: "text", at: at, text: text.replace(/\s+$/, ""), color: ip.pen.color, size: ip.pen.size }); ip.forceActiveFocus(); }
                    Keys.onEscapePressed: { text = ""; commit(); }
                    Keys.onReturnPressed: (e) => { if (e.modifiers & Qt.ShiftModifier) e.accepted = false; else commit(); }
                }
                Crop { id: crop; anchors.fill: parent; visible: ip.tool === "crop"; pane: ip }
            }
            WheelHandler { enabled: !ip.marking || true; onWheel: (w) => ip.zoomTo(ip.zoom * (w.angleDelta.y > 0 ? 1.18 : 1 / 1.18), point.position.x - fl.contentX, point.position.y - fl.contentY) }
            TapHandler { enabled: ip.tool === "view"; onDoubleTapped: (ev, b) => ip.zoomTo(ip.zoom > 1.01 ? 1 : Math.max(2, ip.actual), ev.position.x - fl.contentX, ev.position.y - fl.contentY) }
        }
        // the next and the one before, at the sides
        Repeater {
            model: [-1, 1]
            Item {
                required property int modelData
                width: 90; height: parent.height; x: modelData < 0 ? 0 : stage.width - width
                visible: ip.tool === "view" && ip.gal.list.length > 1
                HoverHandler { id: edgeHover }
                Btn {
                    anchors.centerIn: parent; implicitHeight: 48; icon: parent.modelData < 0 ? 0xF0141 : 0xF0142; iconSize: 26
                    enabled: parent.modelData < 0 ? ip.gal.at > 0 : ip.gal.at < ip.gal.list.length - 1
                    opacity: edgeHover.hovered && enabled ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                    color: Theme.alpha(Theme.solidCard, 0.85)
                    onClicked: ip.gal.step(parent.modelData)
                }
            }
        }
        Column {
            anchors.centerIn: parent; spacing: 12; width: 360; visible: !pd.ready && pd.error !== ""
            Ico { cp: 0xF0976; size: 46; color: Theme.dim; anchors.horizontalCenter: parent.horizontalCenter }
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; heading: true; font.pixelSize: 18; weight: 650; text: "This picture can't be shown" }
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.dim; wrapMode: Text.Wrap; text: pd.error }
            Btn { anchors.horizontalCenter: parent.horizontalCenter; label: "Open in another app"; onClicked: ip.gal.win.openWith([pd.path]) }
        }
        BusyIndicator { anchors.centerIn: parent; running: pd.busy && !pd.ready; visible: running; width: 40; height: 40 }

        // zoom, bottom left
        Rectangle {
            anchors { left: parent.left; bottom: parent.bottom; margins: 16 } visible: pd.ready && ip.tool !== "crop"
            height: 40; radius: Theme.r(20); width: zr.width + 8; color: Theme.alpha(Theme.solidCard, 0.92)
            Row { id: zr; anchors.centerIn: parent; spacing: 2
                Btn { plain: true; implicitHeight: 32; icon: 0xF0374; tip: "Smaller (−)"; onClicked: ip.zoomTo(ip.zoom / 1.4) }
                Txt { width: 52; height: 32; horizontalAlignment: Text.AlignHCenter; font.pixelSize: Theme.small; text: Math.round(ip.zoom / ip.actual * 100) + "%"
                    MouseArea { anchors.fill: parent; onClicked: ip.zoomTo(ip.actual) } }
                Btn { plain: true; implicitHeight: 32; icon: 0xF0415; tip: "Bigger (+)"; onClicked: ip.zoomTo(ip.zoom * 1.4) }
                Btn { plain: ip.zoom !== 1; on: ip.zoom === 1; implicitHeight: 32; icon: 0xF0293; tip: "Fit (0)"; onClicked: ip.zoomTo(1) }
            }
        }
        // where in the folder, bottom middle
        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 16 }
            visible: ip.gal.list.length > 1 && ip.tool === "view"; height: 32; radius: 16; width: wt.implicitWidth + 24; color: Theme.alpha(Theme.solidCard, 0.85)
            Txt { id: wt; anchors.centerIn: parent; font.pixelSize: Theme.small; color: Theme.dim; text: (ip.gal.at + 1) + " of " + ip.gal.list.length }
        }
        // the pen's colour and size, while drawing
        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 6 }
            visible: ip.marking && ip.tool !== "blur" && ip.tool !== "pixelate"
            height: 44; radius: 22; width: pr.width + 16; color: Theme.alpha(Theme.solidCard, 0.94)
            Row { id: pr; anchors.centerIn: parent; spacing: 6
                Repeater { model: ["#ff3b30", "#ffcc00", "#34c759", "#0a84ff", "#bf5af2", "#ffffff", "#111111"]
                    Rectangle { required property string modelData; width: 26; height: 26; radius: 13; color: modelData; anchors.verticalCenter: parent.verticalCenter
                        border.width: ip.pen.color === modelData ? 3 : 1; border.color: ip.pen.color === modelData ? Theme.accent : Theme.alpha(Theme.line, 0.8)
                        MouseArea { anchors.fill: parent; onClicked: ip.setPen("color", parent.modelData) } } }
                Rectangle { width: 1; height: 22; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                Repeater { model: ip.tool === "text" ? [0.03, 0.05, 0.08, 0.12] : [2.5, 5, 9, 15]
                    Btn { required property real modelData; required property int index
                        readonly property bool chosen: ip.tool === "text" ? Math.abs(ip.pen.size - modelData) < 1e-4 : Math.abs(ip.pen.width - modelData) < 1e-4
                        implicitHeight: 32; plain: !chosen; on: chosen; tip: ["Thin", "Normal", "Thick", "Bold"][index]
                        Rectangle { visible: ip.tool !== "text"; anchors.centerIn: parent; width: 4 + parent.index * 4; height: width; radius: width / 2; color: parent.chosen ? Theme.inkAccent : Theme.text }
                        Txt { visible: ip.tool === "text"; anchors.centerIn: parent; text: "A"; weight: 700; font.pixelSize: 10 + parent.index * 3; color: parent.chosen ? Theme.inkAccent : Theme.text }
                        onClicked: ip.setPen(ip.tool === "text" ? "size" : "width", modelData) } }
            }
        }
    }

    // ---- colours, at the side
    Rectangle {
        id: side
        anchors { top: head.bottom; bottom: parent.bottom; right: parent.right }
        width: ip.tool === "look" ? 300 : 0; clip: true; color: Theme.alpha(Theme.surface, 0.6)
        Behavior on width { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        Looks { id: looks; x: 18; y: 8; width: 264; doc: pd }
    }

    // ---- top bar
    Item {
        id: head
        width: parent.width; height: 58; z: 5
        Btn { id: bk; x: 12; anchors.verticalCenter: parent.verticalCenter; plain: true; icon: 0xF004D; tip: "Back (Esc)"; onClicked: ip.gal.close() }
        Column {
            anchors { left: bk.right; leftMargin: 10; right: tools.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            Txt { width: parent.width; text: pd.name; heading: true; weight: 650; font.pixelSize: 15; elide: Text.ElideMiddle }
            Txt { width: parent.width; font.pixelSize: Theme.small; color: pd.dirty ? Theme.accent : Theme.dim
                text: !pd.ready ? "" : pd.size.width + " × " + pd.size.height + (pd.dirty ? "  ·  Not saved yet" : "") }
        }
        Rectangle {
            id: tools
            visible: pd.ready
            anchors.centerIn: parent; anchors.horizontalCenterOffset: ip.width < 1100 ? -50 : 0
            height: 44; radius: Theme.r(22); width: tr.width + 12; color: Theme.alpha(Theme.cardHi, 0.45)
            Row { id: tr; anchors.centerIn: parent; spacing: 2
                Tool { t: "crop"; icon: 0xF019E; tip: "Crop and turn (C)" }
                Tool { t: "look"; icon: 0xF062E; tip: "Light and colour (A)" }
                Rectangle { width: 1; height: 22; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                Tool { t: ip.tool === "highlight" ? "highlight" : "pen"; icon: ip.tool === "highlight" ? 0xF0652 : 0xF0F49; tip: "Draw (D)"; menu: penMenu }
                Tool { readonly property bool mine: ["arrow", "line", "box", "oval"].includes(ip.tool); t: mine ? ip.tool : "arrow"; icon: ({ arrow: 0xF005C, line: 0xF0374, box: 0xF0763, oval: 0xF0766 })[t]; tip: "Arrows and shapes"; menu: shapeMenu }
                Tool { t: "text"; icon: 0xF0284; tip: "Words (T)" }
                Tool { t: ip.tool === "pixelate" ? "pixelate" : "blur"; icon: ip.tool === "pixelate" ? 0xF013A : 0xF00B5; tip: "Hide something (B)"; menu: hideMenu }
            }
        }
        Row {
            spacing: 4
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            Btn { plain: true; icon: 0xF0465; tip: "Turn left"; visible: pd.ready; onClicked: ip.rotate(-90) }
            Btn { plain: true; icon: 0xF054C; tip: "Undo (Ctrl Z)"; enabled: pd.canUndo; visible: pd.ready; onClicked: pd.undo() }
            Btn { plain: true; icon: 0xF044E; tip: "Redo (Ctrl Shift Z)"; enabled: pd.canRedo; visible: pd.ready; onClicked: pd.redo() }
            Btn { plain: true; icon: 0xF01D9; tip: "More"; onClicked: more.popup(this, width - 260, height + 6) }
            Btn { visible: pd.ready; label: "Save"; icon: 0xF0193; on: pd.dirty; enabled: pd.dirty && !pd.busy; onClicked: ip.save() }
        }
    }
    component Tool: Btn {
        property string t; property var menu: null
        implicitHeight: 36; plain: ip.tool !== t; on: ip.tool === t
        onClicked: { if (menu && ip.tool === t) menu.popup(this, 0, height + 8); else ip.use(t); }
        Rectangle { visible: parent.menu !== null; width: 5; height: 5; radius: 3; color: parent.on ? Theme.inkAccent : Theme.faint; anchors { right: parent.right; bottom: parent.bottom; margins: 5 } }
    }
    Pop { id: penMenu
        Act { text: "Pen"; cp: 0xF0F49; onTriggered: ip.use("pen") }
        Act { text: "Highlighter"; cp: 0xF0652; onTriggered: ip.use("highlight") }
    }
    Pop { id: shapeMenu
        Act { text: "Arrow"; cp: 0xF005C; onTriggered: ip.use("arrow") }
        Act { text: "Line"; cp: 0xF0374; onTriggered: ip.use("line") }
        Act { text: "Box"; cp: 0xF0763; onTriggered: ip.use("box") }
        Act { text: "Circle"; cp: 0xF0766; onTriggered: ip.use("oval") }
    }
    Pop { id: hideMenu
        Act { text: "Blur"; cp: 0xF00B5; onTriggered: ip.use("blur") }
        Act { text: "Pixelate"; cp: 0xF013A; onTriggered: ip.use("pixelate") }
    }
    Pop { id: more; implicitWidth: 270
        Act { text: "Save a copy as…"; cp: 0xF102E; keys: "Ctrl Shift S"; enabled: pd.ready; onTriggered: exporter.show() }
        Act { text: "Copy the picture"; cp: 0xF018F; keys: "Ctrl C"; enabled: pd.ready; onTriggered: { pd.copy(); ip.gal.toast("Copied the picture"); } }
        Sep {}
        Act { text: "Turn right"; cp: 0xF0467; keys: "R"; enabled: pd.ready; onTriggered: ip.rotate(90) }
        Act { text: "Flip sideways"; cp: 0xF10E7; enabled: pd.ready; onTriggered: ip.flip(true) }
        Act { text: "Flip upside down"; cp: 0xF10E8; enabled: pd.ready; onTriggered: ip.flip(false) }
        Act { text: "Undo all changes"; cp: 0xF006F; enabled: pd.canUndo; onTriggered: pd.revert() }
        Sep {}
        Act { text: "Open in another app"; cp: 0xF03CC; onTriggered: ip.gal.win.openWith([pd.path]) }
        Act { text: "Move to trash"; cp: 0xF0A7A; keys: "Delete"; danger: true; onTriggered: trash.open() }
    }
    Sheet {
        id: trash; title: "Move “" + pd.name + "” to the trash?"
        Txt { width: parent.width; wrapMode: Text.Wrap; color: Theme.dim; text: "It can be brought back from the trash." }
        buttons: [
            Btn { label: "Cancel"; onClicked: trash.close() },
            Btn { label: "Move to trash"; on: true; tint: Theme.bad; onClicked: { trash.close(); const p = pd.path; pd.revert(); Ops.trash([p]); ip.gal.gone(p); } }
        ]
    }
    PicExport { id: exporter; doc: pd }
}
