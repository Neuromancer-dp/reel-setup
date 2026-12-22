import QtQuick
import QtQuick.Controls.Basic
import Framecraft
// One folder view. Mouse first: click, drag, rubber band, right-click. Arrow keys work too
FocusScope {
    id: pane
    required property var win
    readonly property var self: pane
    property bool current: true
    property alias model: files
    property string startPath
    property var back: []
    property var ahead: []
    property int cur: -1
    property int anchor: -1
    property int hoverAt: -1
    property int dropAt: -1
    property var waiting: []             // select these when they show up
    property string scope: "here"
    property bool paneList: Conf.all.view === "list"
    readonly property string path: files.path
    readonly property bool real: !path.includes("://")
    readonly property bool front: path === "pc://"
    readonly property bool trash: path === "trash://"
    readonly property bool writable: real && writeOk
    property bool writeOk: true
    readonly property int zoom: Conf.all.zoom || 96
    readonly property var view: paneList ? listView : gridView
    readonly property string title: titleOf(path)
    signal activated()
    // the keyboard always comes back here, not to a rename box that has gone
    function grab() { keys.forceActiveFocus(); }
    Item { id: keys; focus: true }
    function titleOf(p) { return p === "pc://" ? "This PC" : p === "trash://" ? "Trash" : p === "recent://" ? "Recent" : p === Sys.home ? "Home" : p === "/" ? "System" : p.split("/").pop(); }

    FolderModel { id: files; showHidden: Conf.all.hidden || false; onLoaded: pane.settle(); onPathChanged: pane.sorted() }
    Component.onCompleted: go(startPath || "pc://", true)

    function sorted() {
        const s = (Conf.all.sorts || {})[path] || (path === "trash://" || path === "recent://" || path === Sys.home + "/Downloads" ? { k: "date", d: true } : { k: "name", d: false });
        files.sortKey = s.k; files.descending = s.d;
    }
    function sortBy(k, flip) {
        const d = flip && files.sortKey === k ? !files.descending : k === "date" || k === "size";
        files.sortKey = k; files.descending = d;
        const all = Object.assign({}, Conf.all.sorts || {}); all[path] = { k: k, d: d }; Conf.set("sorts", all);
    }
    function go(p, silent) {
        if (!p.includes("://") && !Sys.isDir(p)) { if (Sys.exists(p)) { const d = p.slice(0, p.lastIndexOf("/")) || "/"; waiting = [p]; if (d !== path) go(d, silent); else settle(); return; } win.toast("That folder isn't there", true); if (silent && !path) go(Sys.home, true); return; }
        if (p === path && !files.searching) { files.refresh(); return; }
        if (!silent && path && p !== path) { back = back.concat([{ p: path, y: view.contentY }]).slice(-60); ahead = []; }
        search.close();
        if (front) scope = "here";
        const from = path;
        endRename(false);
        cur = -1; anchor = -1; hoverAt = -1;
        writeOk = p.includes("://") || Sys.canWrite(p);
        if (from.startsWith(p === "/" ? "/" : p + "/")) waiting = [p + (p === "/" ? "" : "/") + from.slice(p === "/" ? 1 : p.length + 1).split("/")[0]];   // going up: point at where you were
        files.path = p;
        view.contentY = view.originY;
    }
    property real wantY: -1
    function goBack() { if (files.searching || files.filter) { search.close(); return; } if (!back.length) return; const b = back[back.length - 1], h = back.slice(0, -1), f = ahead.concat([{ p: path }]); go(b.p, true); wantY = b.y; back = h; ahead = f; }
    function goAhead() { if (!ahead.length) return; const a = ahead[ahead.length - 1], f = ahead.slice(0, -1), h = back.concat([{ p: path, y: view.contentY }]); go(a.p, true); back = h; ahead = f; }
    function up() { if (front) return; if (path.includes("://") || path === "/") go("pc://"); else go(path.slice(0, path.lastIndexOf("/")) || "/"); }
    function settle() {
        if (waiting.length) {
            const rows = waiting.map(p => files.indexOf(p)).filter(i => i >= 0);
            if (rows.length) { files.selectPaths(waiting); cur = anchor = Math.min(...rows); reveal(cur); waiting = []; if (renameNext) { renameNext = false; Qt.callLater(rename); } }
            else if (!files.loading) waiting = [];
        } else if (wantY >= 0) view.contentY = Math.max(view.originY, Math.min(wantY, view.originY + view.contentHeight - view.height));
        wantY = -1;
        if (cur >= files.count) cur = files.count - 1;
    }
    property bool renameNext: false
    function reveal(i) { if (i >= 0) view.positionViewAtIndex(i, GridView.Contain); }
    function chosen() { return files.selected(); }
    function pick(i, how) {           // how: "" only this, "add", "range"
        if (how === "add") { files.toggle(i); anchor = i; } else if (how === "range") files.selectRange(anchor < 0 ? i : anchor, i, false); else { files.selectOnly(i); anchor = i; }
        cur = i; reveal(i);
    }
    function openAt(i, tab) {
        const f = files.at(i); if (!f.path) return;
        if (trash) { win.toast("Restore it first to open it"); return; }
        if (f.isDir) { if (tab) win.newTab(f.path); else go(f.path); return; }
        if (f.kind === "archive") { win.openArchive(f, pane); return; }
        if (win.openDoc(f.path)) return;
        if (!Desk.open([f.path])) win.openWith([f.path]);
    }
    function openChosen() { const s = chosen(); if (s.length === 1) { openAt(files.indexOf(s[0])); return; } const fs = s.filter(p => !Sys.isDir(p)); s.filter(p => Sys.isDir(p)).slice(0, 12).forEach(p => win.newTab(p)); if (fs.length) Desk.open(fs); }
    function rename() {
        const s = chosen(); if (!s.length || !real && !files.searching) return;
        if (s.length > 1) { win.renameMany(s); return; }
        const i = files.indexOf(s[0]); reveal(i); renamer.begin(i);
    }
    function endRename(keep) { renamer.end(keep); }
    function make(folder) { if (!writable) return; const p = folder ? Ops.newFolder(path) : Ops.newFile(path, "New file.txt"); if (p) { files.selectPaths([p]); waiting = [p]; renameNext = true; files.refresh(); } }
    function remove(forever) {
        const s = chosen(); if (!s.length) return;
        if (forever || trash) win.ask({ title: s.length === 1 ? "Delete “" + files.at(files.indexOf(s[0])).name + "” for good?" : "Delete " + s.length + " items for good?", text: "This can't be undone.", yes: "Delete", danger: true, run: () => Ops.removeForever(s) });
        else Ops.trash(s);
    }
    function paste() {
        if (!writable) { win.toast("You can't put things in here", true); return; }
        const c = Sys.clip();
        if (c.paths && c.paths.length) { if (c.cut) { Ops.move(c.paths, path); Sys.putText(""); } else Ops.copy(c.paths, path); win.expect(pane); }
        else { const p = Sys.pastePicture(path); if (p) { waiting = [p]; files.refresh(); } }
    }
    function restore(all) { const s = all ? Array.from({ length: files.count }, (_, i) => files.at(i)) : chosen().map(p => files.at(files.indexOf(p))); if (s.length) Ops.restore(s.map(x => x.path), s.map(x => x.where)); }
    // where things dropped here should land, and how
    function take(urls, dir, inside) {
        const ps = Sys.local(urls).filter(p => p !== dir); if (!ps.length) return;
        if (dir === "trash://") { Ops.trash(ps); return; }
        const mod = Sys.modifiers(), mv = mod & Qt.ControlModifier ? false : mod & Qt.ShiftModifier ? true : inside && Sys.sameDrive(ps[0], dir);
        if (mv && ps.every(p => p.slice(0, p.lastIndexOf("/")) === dir)) return;
        if (mv) Ops.move(ps, dir); else Ops.copy(ps, dir);
        if (dir === path) win.expect(pane);
    }

    // ---- keyboard, as an extra
    property string typed: ""
    property bool keyed: false
    Timer { id: typedOff; interval: 900; onTriggered: pane.typed = "" }
    Keys.onPressed: (e) => {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier, alt = e.modifiers & Qt.AltModifier;
        const cols = paneList ? 1 : gridView.cols, n = files.count;
        const step = (d) => { if (!n) return; const to = cur < 0 ? 0 : Math.max(0, Math.min(n - 1, cur + d)); if (ctrl) { cur = to; reveal(to); } else pick(to, shift ? "range" : ""); };
        e.accepted = true; keyed = true;
        if (ctrl || e.key === Qt.Key_Return || e.key === Qt.Key_Escape) typed = "";
        if (alt) { if (e.key === Qt.Key_Left) goBack(); else if (e.key === Qt.Key_Right) goAhead(); else if (e.key === Qt.Key_Up) up(); else if (e.key === Qt.Key_Return) win.props(chosen()); else e.accepted = false; return; }
        switch (e.key) {
        case Qt.Key_Left: if (!paneList) step(-1); return;
        case Qt.Key_Right: if (!paneList) step(1); return;
        case Qt.Key_Up: step(-cols); return;
        case Qt.Key_Down: step(cols); return;
        case Qt.Key_PageUp: step(-cols * Math.max(1, Math.floor(view.height / (paneList ? 34 : gridView.cellHeight)))); return;
        case Qt.Key_PageDown: step(cols * Math.max(1, Math.floor(view.height / (paneList ? 34 : gridView.cellHeight)))); return;
        case Qt.Key_Home: step(-n); return;
        case Qt.Key_End: step(n); return;
        case Qt.Key_Return: case Qt.Key_Enter: if (shift) { if (cur >= 0) win.newWindow(files.at(cur).path); } else openChosen(); return;
        case Qt.Key_Backspace: goBack(); return;
        case Qt.Key_Delete: remove(shift); return;
        case Qt.Key_F2: rename(); return;
        case Qt.Key_F5: files.refresh(); return;
        case Qt.Key_Space: if (typed === "") { if (ctrl) files.toggle(cur); else if (cur >= 0) win.viewer.show(pane, cur); return; } break;
        case Qt.Key_Escape: if (files.searching || files.filter) search.close(); else files.clear(); return;
        case Qt.Key_Menu: menu.at(cur); return;
        }
        if (ctrl) {
            switch (e.key) {
            case Qt.Key_A: files.selectAll(); return;
            case Qt.Key_C: Sys.put(chosen(), false); return;
            case Qt.Key_X: if (!trash) Sys.put(chosen(), true); return;
            case Qt.Key_V: paste(); return;
            case Qt.Key_D: if (real) { Ops.duplicate(chosen()); win.expect(pane); } return;
            case Qt.Key_Z: Ops.undo(); return;
            case Qt.Key_I: files.invert(); return;
            case Qt.Key_N: if (shift) make(true); else e.accepted = false; return;
            }
            e.accepted = false; return;
        }
        if (e.text.length === 1 && e.text >= " ") { typed += e.text; typedOff.restart(); const i = files.nextStartingWith(typed, typed.length > 1 ? cur : cur + 1); if (i >= 0) pick(i, ""); return; }
        e.accepted = false;
    }

    // ---- search strip
    QtObject {
        id: search
        function run(text) { if (pane.front && pane.scope === "here") pane.scope = "below"; if (pane.scope === "here") { if (files.searching) { files.stopSearch(); files.refresh(); } files.filter = text; } else files.search(text, pane.scope === "inside"); }
        function close() { if (files.searching) { files.stopSearch(); files.refresh(); } files.filter = ""; pane.searchClosed(); }
    }
    property alias finder: search
    signal searchClosed()

    Rectangle {           // which side is active when split
        anchors.fill: parent; radius: Theme.r(18); color: Theme.alpha(Theme.surface, 0.35); border.width: pane.win?.split ? (pane.current ? 2 : 1) : 0; border.color: pane.current ? Theme.accent : Theme.alpha(Theme.line, 0.5)
    }
    // ---- list header
    Item {
        id: header
        visible: pane.paneList && !start.visible; height: visible ? 32 : 0
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8; bottomMargin: 0 }
        component Col: Item {
            id: col
            property string k; property string label; property bool east: false
            height: 32
            Row { spacing: 4; anchors.verticalCenter: parent.verticalCenter; anchors.right: col.east ? parent.right : undefined; Txt { text: col.label; font.pixelSize: Theme.small; weight: 620; color: files.sortKey === col.k ? Theme.accent : Theme.dim } Ico { visible: files.sortKey === col.k; size: 14; cp: files.descending ? 0xF0140 : 0xF0143; color: Theme.accent } }
            MouseArea { anchors.fill: parent; onClicked: pane.sortBy(col.k, true) }
        }
        Col { k: "name"; label: "Name"; x: 46; width: header.width - 46 - cSize.width - cDate.width - 50 }
        Col { id: cSize; k: "size"; label: "Size"; east: true; width: 80; x: header.width - cDate.width - 34 - width }
        Col { id: cDate; k: "date"; label: pane.trash ? "Deleted" : "Changed"; width: header.width > 460 ? 130 : 0; visible: width > 0; x: header.width - width - 14 }
    }
    Item {
        id: area
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 6; topMargin: header.visible ? 0 : 6 }
        clip: true
        GridView {
            id: gridView
            visible: !pane.paneList
            anchors.fill: parent
            readonly property int cols: Math.max(1, Math.floor(width / (pane.zoom + 34)))
            model: visible ? files : null
            cellWidth: Math.floor((width - 10) / cols); cellHeight: pane.zoom + 58
            acceptedButtons: Qt.NoButton; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 200; reuseItems: true; keyNavigationEnabled: false; highlightFollowsCurrentItem: false; currentIndex: -1
            ScrollBar.vertical: Bar {}
            delegate: Item {
                id: g
                required property int index; required property string name; required property string path; required property string kind; required property bool isDir; required property bool isLink; required property double mtime; required property bool selected; required property bool hiddenFile
                width: gridView.cellWidth; height: gridView.cellHeight
                readonly property bool drop: pane.dropAt === index
                Rectangle { anchors.fill: parent; anchors.margins: 3; radius: Theme.r(16); color: g.drop ? Theme.alpha(Theme.accent, 0.4) : g.selected ? Theme.alpha(Theme.accent, 0.24) : pane.hoverAt === g.index ? Theme.hover : "transparent"; border.width: g.drop || pane.cur === g.index && pane.keyed && pane.activeFocus && !g.selected ? 2 : 0; border.color: Theme.accent }
                Item {
                    anchors.fill: parent; opacity: Sys.cut.includes(g.path) ? 0.4 : g.hiddenFile ? 0.65 : 1
                    Pic { id: pc; path: g.path; kind: g.kind; mtime: g.mtime; isLink: g.isLink; hot: g.drop; width: pane.zoom; height: pane.zoom; y: 10; anchors.horizontalCenter: parent.horizontalCenter; ask: pane.zoom > 128 ? 512 : 256 }
                    Txt { id: label; visible: renamer.row !== g.index; anchors { top: pc.bottom; topMargin: 5; left: parent.left; right: parent.right; leftMargin: 9; rightMargin: 9 } height: 36; text: g.name; font.pixelSize: 13; weight: 520; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignTop; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 1.05 }
                }
            }
        }
        ListView {
            id: listView
            visible: pane.paneList
            anchors.fill: parent
            model: visible ? files : null
            acceptedButtons: Qt.NoButton; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 200; reuseItems: true; keyNavigationEnabled: false; highlightFollowsCurrentItem: false; currentIndex: -1
            ScrollBar.vertical: Bar {}
            delegate: Item {
                id: l
                required property int index; required property string name; required property string path; required property string kind; required property bool isDir; required property bool isLink; required property double mtime; required property bool selected; required property bool hiddenFile; required property string sizeText; required property string when; required property string where
                width: listView.width; height: 34
                readonly property bool drop: pane.dropAt === index
                Rectangle { anchors.fill: parent; anchors.leftMargin: 2; anchors.rightMargin: 12; anchors.topMargin: 1; anchors.bottomMargin: 1; radius: Theme.r(10); color: l.drop ? Theme.alpha(Theme.accent, 0.4) : l.selected ? Theme.alpha(Theme.accent, 0.24) : pane.hoverAt === l.index ? Theme.hover : "transparent"; border.width: l.drop || pane.cur === l.index && pane.keyed && pane.activeFocus && !l.selected ? 2 : 0; border.color: Theme.accent }
                Item {
                    anchors.fill: parent; opacity: Sys.cut.includes(l.path) ? 0.4 : l.hiddenFile ? 0.65 : 1
                    Pic { path: l.path; kind: l.kind; mtime: l.mtime; width: 26; height: 26; x: 12; anchors.verticalCenter: parent.verticalCenter; ask: 64 }
                    Txt { id: nm; visible: renamer.row !== l.index; x: 48; height: parent.height; width: Math.min(implicitWidth, cSize.x + 40 - 48 - (sub.visible ? 60 : 0)); text: l.name; weight: 500 }
                    Txt { id: sub; visible: l.where !== "" && nm.visible; anchors.left: nm.right; anchors.leftMargin: 12; height: parent.height; width: Math.max(0, cSize.x + 30 - x); text: l.where.replace(Sys.home, "~"); elide: Text.ElideMiddle; font.pixelSize: Theme.small; color: Theme.faint }
                    Txt { x: cSize.x + 2; width: cSize.width; height: parent.height; horizontalAlignment: Text.AlignRight; text: l.sizeText; font.pixelSize: Theme.small; color: Theme.dim }
                    Txt { visible: cDate.visible; x: cDate.x + 2; width: cDate.width; height: parent.height; text: l.when; font.pixelSize: Theme.small; color: Theme.dim }
                }
            }
        }

        // One mouse area for the whole view, so selecting and dragging behave the same everywhere
        MouseArea {
            id: mouse
            anchors.fill: parent
            anchors.rightMargin: view.contentHeight > view.height ? 13 : 0
            readonly property var view: pane.view
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton
            property point from; property int hit: -1; property bool band: false; property bool moved: false; property bool wasSel: false; property var keep: []
            function find(x, y) {
                const i = view.indexAt(x + view.contentX, y + view.contentY);
                if (i < 0 || pane.paneList) return i;
                const c = view.itemAtIndex(i), cx = x + view.contentX - (c ? c.x : 0), side = Math.max(4, (view.cellWidth - pane.zoom) / 2 - 16);
                return cx > side && cx < view.cellWidth - side ? i : -1;
            }
            function how(m) { return m.modifiers & Qt.ShiftModifier ? "range" : m.modifiers & Qt.ControlModifier ? "add" : ""; }
            onPressed: (m) => {
                pane.keyed = false; pane.endRename(true); pane.grab(); pane.activated();
                if (m.button === Qt.BackButton) { pane.goBack(); return; }
                if (m.button === Qt.ForwardButton) { pane.goAhead(); return; }
                from = Qt.point(m.x, m.y + view.contentY); hit = find(m.x, m.y); moved = false; band = false;
                if (m.button === Qt.MiddleButton) return;
                wasSel = hit >= 0 && files.at(hit).selected;
                if (hit >= 0) { if (!wasSel || how(m)) pane.pick(hit, how(m)); else pane.cur = hit; }
                else { keep = m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier) ? files.selected() : []; if (!keep.length) files.clear(); if (m.button === Qt.LeftButton) band = true; }
                if (m.button === Qt.RightButton) menu.at(hit);
            }
            onPositionChanged: (m) => {
                if (!pressed) { pane.hoverAt = find(m.x, m.y); return; }
                if (!(m.buttons & Qt.LeftButton) || m.buttons & Qt.RightButton) return;
                if (!moved && Math.abs(m.x - from.x) + Math.abs(m.y + view.contentY - from.y) < 9) return;
                moved = true;
                if (band) { bandTo(m.x, m.y); return; }
                if (hit >= 0 && !Sys.dragging && !pane.trash) {
                    const c = view.itemAtIndex(hit), all = pane.chosen(); pane.hoverAt = -1; hit = -1;
                    Sys.badge = Theme.accent; Sys.badgeInk = Theme.inkAccent;
                    if (!c || !c.grabToImage(r => Qt.callLater(() => Sys.drag(mouse, all, r.image)))) Sys.drag(mouse, all, null);
                }
            }
            onReleased: (m) => {
                if (m.button === Qt.MiddleButton && hit >= 0 && files.at(hit).isDir) win.newTab(files.at(hit).path, true);
                else if (m.button === Qt.LeftButton && !moved && hit >= 0 && wasSel && !how(m)) pane.pick(hit, "");
                band = false; scroll.stop();
            }
            onCanceled: { band = false; scroll.stop(); }
            onExited: pane.hoverAt = -1
            onDoubleClicked: (m) => { if (m.button === Qt.LeftButton && hit < 0) hit = find(m.x, m.y); if (m.button === Qt.LeftButton && hit >= 0 && !how(m)) { const h = hit; hit = -1; pane.openAt(h); } }
            onWheel: (w) => { if (w.modifiers & Qt.ControlModifier) win.zoomBy(w.angleDelta.y > 0 ? 1 : -1); else { w.accepted = false; Qt.callLater(() => { if (mouse.containsMouse) pane.hoverAt = mouse.find(mouse.mouseX, mouse.mouseY); }); } }
            function bandTo(x, y) {
                const y2 = y + view.contentY, a = Math.min(from.y, y2), b = Math.max(from.y, y2), l = Math.min(from.x, x), r = Math.max(from.x, x), rows = [];
                rubber.x = Math.max(0, l); rubber.width = Math.min(width, r) - rubber.x; rubber.from = a; rubber.height = b - a;
                const oy = view.originY;
                if (pane.paneList) for (let i = Math.max(0, Math.floor((a - oy) / 34)); i <= (b - oy) / 34 && i < files.count; ++i) rows.push(i);
                else { const w = view.cellWidth, h = view.cellHeight, n = Math.max(1, Math.floor(view.width / w)); for (let q = Math.max(0, Math.floor((a - oy) / h)); q <= (b - oy) / h; ++q) for (let c = 0; c < n; ++c) { const i = q * n + c, cx = c * w, cy = oy + q * h; if (i < files.count && r > cx + 14 && l < cx + w - 14 && b > cy + 10 && a < cy + h - 12) rows.push(i); } }
                files.selectRows(rows, keep);
                scroll.speed = y < 24 ? y - 24 : y > height - 24 ? y - height + 24 : 0; scroll.running = scroll.speed !== 0;
            }
            Timer { id: scroll; property real speed: 0; interval: 16; repeat: true; onTriggered: { const v = mouse.view; v.contentY = Math.max(v.originY, Math.min(v.originY + Math.max(0, v.contentHeight - v.height), v.contentY + speed * 0.4)); if (mouse.band) mouse.bandTo(mouse.mouseX, mouse.mouseY); } }
        }
        Rectangle { id: rubber; property real from; visible: mouse.band && mouse.moved; y: from - pane.view.contentY; color: Theme.alpha(Theme.accent, 0.16); border.width: 1; border.color: Theme.accent; radius: Theme.r(6) }

        DropArea {
            anchors.fill: parent
            keys: ["text/uri-list"]
            property int over: -1
            onPositionChanged: (d) => { const i = mouse.find(d.x, d.y), f = i >= 0 ? files.at(i) : null; pane.dropAt = f && f.isDir && !f.selected ? i : -1; edge.speed = d.y < 36 ? -10 : d.y > height - 36 ? 10 : 0; }
            onExited: { pane.dropAt = -1; edge.speed = 0; }
            onDropped: (d) => { const f = pane.dropAt >= 0 ? files.at(pane.dropAt) : null, inside = Sys.dragging, urls = Array.from(d.urls), dir = f ? f.path : pane.path; pane.dropAt = -1; edge.speed = 0; d.accept(Qt.CopyAction); if (f || pane.writable || pane.trash) Qt.callLater(() => pane.take(urls, dir, inside)); }
            Rectangle { anchors.fill: parent; radius: Theme.r(14); color: "transparent"; border.width: 2; border.color: Theme.accent; visible: parent.containsDrag && pane.dropAt < 0 && pane.writable }
            Timer { id: edge; property real speed: 0; interval: 16; repeat: true; running: speed !== 0; onTriggered: { const v = pane.view; v.contentY = Math.max(v.originY, Math.min(v.originY + Math.max(0, v.contentHeight - v.height), v.contentY + speed)); } }
        }

        Start { id: start; anchors.fill: parent; visible: pane.front && !files.searching && !files.filter; pane: pane.self; win: pane.win }
        // ---- renaming in place
        Rectangle {
            id: renamer
            property int row: -1; property string path; property string was
            readonly property var cell: row >= 0 ? pane.view.itemAtIndex(row) : null
            visible: row >= 0
            x: !cell ? 0 : pane.paneList ? 42 : cell.x + 4; y: !cell ? 0 : cell.y - pane.view.contentY + (pane.paneList ? 2 : pane.zoom + 12)
            width: !cell ? 0 : pane.paneList ? Math.min(420, cSize.x - 20) : cell.width - 8; height: 30
            radius: Theme.r(9); color: Theme.solidCard; border.width: 2; border.color: Theme.accent
            function begin(i) { const f = files.at(i); if (!f.path) return; path = f.path; was = f.name; row = i; edit.text = f.name; edit.forceActiveFocus(); const d = f.isDir ? -1 : f.name.lastIndexOf("."); if (d > 0) edit.select(0, d); else edit.selectAll(); }
            function end(keep) {
                if (row < 0) return;
                const p = path, n = edit.text, had = edit.activeFocus; row = -1;
                if (had) pane.grab();
                if (!keep || n === was) return;
                const e = Ops.rename(p, n);
                if (e) win.toast(e, true); else { pane.waiting = [p.slice(0, p.lastIndexOf("/") + 1) + n]; if (files.searching) files.search(files.searching, pane.scope === "inside"); else files.refresh(); }
            }
            TextInput { id: edit; anchors { fill: parent; leftMargin: 8; rightMargin: 8 } verticalAlignment: Text.AlignVCenter; horizontalAlignment: pane.paneList ? Text.AlignLeft : Text.AlignHCenter; clip: true; color: Theme.text; selectionColor: Theme.accent; selectedTextColor: Theme.inkAccent; font.family: Theme.font; font.pixelSize: 13; selectByMouse: true; Keys.onReturnPressed: renamer.end(true); Keys.onEnterPressed: renamer.end(true); Keys.onEscapePressed: renamer.end(false); onActiveFocusChanged: if (!activeFocus) renamer.end(true) }
        }
        // ---- nothing here
        Column {
            anchors.centerIn: parent; spacing: 10; visible: files.count === 0 && !files.loading && !start.visible; width: parent.width - 40
            Ico { anchors.horizontalCenter: parent.horizontalCenter; size: 46; color: Theme.alpha(Theme.faint, 0.6); cp: files.error ? 0xF05D6 : files.searching || files.filter ? 0xF0349 : pane.trash ? 0xF01B4 : 0xF024B }
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.dim; weight: 550; text: files.error || (files.searching || files.filter ? "Nothing matches" + (pane.scope === "here" ? " in this folder" : "") : pane.trash ? "The trash is empty" : pane.path === "recent://" ? "Nothing opened recently" : "This folder is empty") }
            Btn { anchors.horizontalCenter: parent.horizontalCenter; visible: files.filter !== "" && pane.scope === "here"; label: "Look in subfolders too"; onClicked: { const t = files.filter; pane.scope = "below"; files.filter = ""; files.search(t, false); } }
        }
        Txt { visible: files.loading && files.count === 0 && slow.done && !start.visible; anchors.centerIn: parent; text: files.searching ? "Searching…" : "Opening…"; color: Theme.dim; Timer { id: slow; property bool done: false; interval: 300; running: files.loading; onTriggered: done = true; onRunningChanged: if (running) done = false } }
    }
    PaneMenu { id: menu; pane: self; win: pane.win }
    property alias menu: menu
}
