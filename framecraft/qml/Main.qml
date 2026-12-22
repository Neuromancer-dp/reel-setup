import QtQuick
import QtQuick.Controls.Basic
import Framecraft
Window {
    id: win
    readonly property var me: win
    property var start: []
    property string mode: ""                 // "music": the window is the music player
    property var tabs: []                 // {id}
    property int tab: 0
    property int nextId: 1
    property var viewer: view
    readonly property var tabItem: { tabs; return pages.count > tab ? pages.itemAt(tab) : null; }
    property var pane: null
    readonly property bool split: tabItem ? tabItem.two : false
    property var expecting: null
    readonly property bool sideOn: (Conf.all.side ?? true) && width > 640
    readonly property bool previewOn: (Conf.all.preview ?? true) && width > (split ? 1500 : 1150) && !(pane && pane.front && !pane.model.searching)
    width: 1180; height: 760; minimumWidth: 380; minimumHeight: 320
    visible: true; color: "transparent"
    title: docs.item && docs.item.visible ? docs.item.title : view.f ? view.f.name : pane ? pane.title : "Files"
    Component.onCompleted: { const s = start.length ? start : [""]; s.forEach((p, i) => newTab(p, i > 0)); const f = s.find(p => p && !p.includes("://") && !Sys.isDir(p) && Sys.exists(p)); if (f) Qt.callLater(() => openDoc(f)); if (mode === "music") Qt.callLater(openMusic); }
    onClosing: (c) => { if (docs.item && docs.item.visible && docs.item.dirty) { c.accepted = false; docs.item.closeWindow = true; docs.item.close(); } }

    // PDFs (and later videos, music, notes) open over the folder, from parts that load the first time they're needed
    readonly property var apps: ({ pdf: ["Framecraft.Pdf", "PdfView"], image: ["Framecraft.Media", "Gallery"], video: ["Framecraft.Media", "Gallery"], audio: ["Framecraft.Media", "MusicView"] })
    readonly property bool docOpen: docs.item !== null && docs.item.visible
    function openDoc(p) {
        const kind = Sys.kind(p), m = apps[kind]; if (!m) return false;
        if (!docs.item || docs.which !== m[1]) {
            if (docs.item && docs.item.visible && docs.item.dirty) return false;
            const c = Qt.createComponent(m[0], m[1]);
            if (c.status !== Component.Ready) { console.warn(c.errorString()); return false; }
            docs.which = m[1]; docs.sourceComponent = c;
        }
        view.close(); docs.item.open(p); return true;
    }

    function openMusic() {
        if (!docs.item || docs.which !== "MusicView") { const c = Qt.createComponent("Framecraft.Media", "MusicView"); if (c.status !== Component.Ready) { console.warn(c.errorString()); return; } docs.which = "MusicView"; docs.sourceComponent = c; }
        docs.item.standalone = true; view.close(); docs.item.open("music:");
    }
    function newTab(p, quiet) { const id = nextId++; tabs = tabs.concat([{ id: id, p: p || (pane && pane.real && start.length === 0 && tabs.length ? pane.path : "") }]); list.append({ key: id, from: tabs[tabs.length - 1].p }); if (!quiet) goTab(tabs.length - 1); }
    function goTab(i) { tab = i; const t = pages.itemAt(i); if (t) { pane = t.active; pane.grab(); } }
    function closeTab(i) { if (tabs.length === 1) { win.close(); return; } const was = tab; list.remove(i); tabs = tabs.filter((_, k) => k !== i); goTab(Math.min(was > i ? was - 1 : was, tabs.length - 1)); }
    function beside(p) { tabItem.openTwo(p); }
    function toggleSplit() { if (split) tabItem.closeTwo(); else beside(pane.path); }
    function newWindow(p) { Sys.newWindow(p || ""); }
    function toast(t, bad) { toasts.show(t, bad || false, false); }
    function ask(q) { sheets.ask(q); }
    function openWith(p) { sheets.openWith(p); }
    function renameMany(p) { sheets.renameMany(p); }
    function props(p) { sheets.props(p); }
    function expect(p) { expecting = p; }
    function pinned(p) { return (Conf.all.pins || []).includes(p); }
    function pin(p) { const l = Conf.all.pins || []; Conf.set("pins", l.includes(p) ? l.filter(x => x !== p) : l.concat([p])); }
    function emptyTrash() { ask({ title: "Empty the trash?", text: "Everything in it is deleted for good.", yes: "Empty trash", danger: true, run: () => Ops.emptyTrash() }); }
    function run(p) { ask({ title: "Run “" + p.split("/").pop() + "”?", text: "Only run programs you trust.", yes: "Run", run: () => Sys.execute(p) }); }
    function openArchive(f, p) { ask({ title: "Extract “" + f.name + "” here?", text: "It gets its own folder next to the archive.", yes: "Extract", run: () => { expect(p); Ops.extract(f.path, f.path.slice(0, f.path.lastIndexOf("/"))); } }); }
    function zoomBy(d) { const z = [56, 72, 96, 128, 168, 216], i = z.findIndex(x => x >= pane.zoom); if (Conf.all.view === "list") { if (d > 0) { Conf.set("view", "grid"); Conf.set("zoom", z[0]); } return; } if (d < 0 && i <= 0) { Conf.set("view", "list"); return; } Conf.set("zoom", z[Math.max(0, Math.min(5, i + d))]); }
    function find() { search.input.forceActiveFocus(); search.input.selectAll(); }

    Connections { target: Ops
        function onFinished(title, errors, results, undoable) {
            if (win.expecting && results.length) { win.expecting.waiting = results; win.expecting.model.refresh(); }
            win.expecting = null;
            if (!win.active && Qt.application.state === Qt.ApplicationActive) return;
            if (errors.length) toasts.show(errors.slice(0, 3).join("\n") + (errors.length > 3 ? "\nand " + (errors.length - 3) + " more" : ""), true, undoable);
            else toasts.show(title.replace(/^(Mov|Duplicat)ing /, "$1ed ").replace(/^Copying /, "Copied ").replace(/^(Compress|Extract)ing /, "$1ed "), false, undoable);
        }
    }
    Connections { target: Sys; function onSay(t, bad) { if (win.active) win.toast(t, bad); } }
    Connections { target: Desk; function onMessage(t, bad) { if (win.active) win.toast(t, bad); } function onMounted(p) { if (win.active) win.pane.go(p); } }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl+T"]; onActivated: win.newTab(win.pane.real ? win.pane.path : "") }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl+W"]; onActivated: win.closeTab(win.tab) }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl+N"]; onActivated: win.newWindow(win.pane.real ? win.pane.path : "") }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl+Tab"]; onActivated: win.goTab((win.tab + 1) % win.tabs.length) }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl+Shift+Tab"]; onActivated: win.goTab((win.tab + win.tabs.length - 1) % win.tabs.length) }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl+F"]; onActivated: win.find() }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl+L"]; onActivated: crumbs.edit() }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl+H"]; onActivated: Conf.set("hidden", !Conf.all.hidden) }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl++", "Ctrl+="]; onActivated: win.zoomBy(1) }
    Shortcut { enabled: !win.docOpen; sequences: ["Ctrl+-"]; onActivated: win.zoomBy(-1) }

    Rectangle { anchors.fill: parent; color: Theme.alpha(Theme.surface, Math.min(1, Theme.glass + 0.16)) }
    Side { id: side; win: me; visible: win.sideOn; width: 200; anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 12; rightMargin: 0 } }
    Item {
        id: main
        anchors { left: win.sideOn ? side.right : parent.left; right: win.previewOn ? prev.left : parent.right; top: parent.top; bottom: parent.bottom; margins: 12 }
        Item {
            id: bar
            width: parent.width; height: 36; z: 5
            Row { id: nav; spacing: 4
                Btn { plain: true; icon: 0xF004D; tip: "Back"; enabled: win.pane !== null && win.pane.back.length > 0; onClicked: win.pane.goBack() }
                Btn { plain: true; icon: 0xF0054; tip: "Forward"; enabled: win.pane !== null && win.pane.ahead.length > 0; onClicked: win.pane.goAhead() }
                Btn { plain: true; icon: 0xF005D; tip: "Up one folder"; enabled: win.pane !== null && !win.pane.front; onClicked: win.pane.up() }
            }
            Crumbs { id: crumbs; win: me; anchors { left: nav.right; leftMargin: 6; right: search.left; rightMargin: 8 } }
            Field { id: search; icon: 0xF0349; hint: "Search"; clearable: true; width: main.width > 760 ? 210 : 130; anchors { right: tools.left; rightMargin: 6 }
                onEdited: later.restart()
                onAccepted: { later.stop(); fire(); win.pane.grab(); if (win.pane.model.count) win.pane.pick(0, ""); }
                function fire() { if (win.pane) win.pane.finder.run(text); }
                Timer { id: later; interval: win.pane && win.pane.scope === "here" ? 40 : 280; onTriggered: search.fire() }
                Keys.onEscapePressed: { win.pane.finder.close(); win.pane.grab(); }
                Keys.onDownPressed: { win.pane.grab(); if (win.pane.model.count) win.pane.pick(0, ""); }
                Connections { target: win.pane; function onSearchClosed() { search.text = ""; } }
                Connections { target: win; function onPaneChanged() { search.text = win.pane ? win.pane.model.searching || win.pane.model.filter : ""; } }
            }
            Row { id: tools; anchors.right: parent.right; spacing: 4
                Btn { plain: true; icon: win.pane && win.pane.paneList ? 0xF0570 : 0xF0572; tip: win.pane && win.pane.paneList ? "Show as pictures" : "Show as a list"; onClicked: Conf.set("view", Conf.all.view === "list" ? "grid" : "list") }
                Btn { plain: true; icon: 0xF04BA; tip: "Sort"; onClicked: sortMenu.popup(this, 0, height + 6) }
                Btn { plain: !win.split; on: win.split; visible: main.width > 560; icon: 0xF0728; tip: win.split ? "Close the second side" : "Two folders side by side"; onClicked: win.toggleSplit() }
                Btn { plain: true; visible: win.width > (win.split ? 1500 : 1150); icon: 0xF10AB; tip: "Preview"; opacity: win.previewOn ? 1 : 0.55; onClicked: Conf.set("preview", !(Conf.all.preview ?? true)) }
                Btn { plain: true; icon: 0xF01D9; tip: "More"; onClicked: more.popup(this, width - 250, height + 6) }
            }
        }
        Row {
            id: chips
            readonly property bool on: search.text !== "" || search.input.activeFocus
            anchors { top: bar.bottom; topMargin: on ? 8 : 0; right: parent.right }
            height: on ? 30 : 0; visible: on; spacing: 6
            Repeater { model: [{ k: "here", t: "This folder" }, { k: "below", t: "Subfolders too" }, { k: "inside", t: "Inside files" }]
                Btn { required property var modelData; implicitHeight: 30; label: modelData.t; on: win.pane !== null && win.pane.scope === modelData.k; onClicked: { win.pane.scope = modelData.k; if (search.text) search.fire(); search.input.forceActiveFocus(); } } }
        }
        ListView {
            id: strip
            visible: win.tabs.length > 1; height: visible ? 34 : 0; width: parent.width; spacing: 6; orientation: ListView.Horizontal; clip: true
            anchors { top: chips.bottom; topMargin: visible ? 8 : 0 }
            model: visible ? win.tabs : []
            delegate: Rectangle { id: tb; required property int index; readonly property var pg: { pages.count; return pages.itemAt(index); }; readonly property bool on: win.tab === index
                width: Math.max(90, Math.min(200, (strip.width - 6 * win.tabs.length) / win.tabs.length)); height: 34; radius: Theme.r(12); color: td.containsDrag ? Theme.alpha(Theme.accent, 0.45) : on ? Theme.cardHi : tm.containsMouse ? Theme.hover : Theme.alpha(Theme.card, 0.35)
                Txt { x: 14; height: parent.height; width: parent.width - 46; text: tb.pg && tb.pg.active ? tb.pg.active.title : ""; weight: tb.on ? 640 : 500; color: tb.on ? Theme.text : Theme.dim }
                MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton; onClicked: (m) => m.button === Qt.MiddleButton ? win.closeTab(tb.index) : win.goTab(tb.index) }
                Btn { plain: true; implicitHeight: 24; icon: 0xF0156; iconSize: 13; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } onClicked: win.closeTab(tb.index) }
                DropArea { id: td; anchors.fill: parent; keys: ["text/uri-list"]; onEntered: hold.start(); onExited: hold.stop(); onDropped: (d) => { hold.stop(); const u = Array.from(d.urls), i = Sys.dragging, p = tb.pg.active; d.accept(Qt.CopyAction); Qt.callLater(() => p.take(u, p.path, i)); } Timer { id: hold; interval: 600; onTriggered: win.goTab(tb.index) } }
            }
        }
        Item {
            id: stage
            anchors { top: strip.bottom; topMargin: 8; left: parent.left; right: parent.right; bottom: foot.top; bottomMargin: 6 }
            ListModel { id: list }
            Repeater {
                id: pages
                model: list
                Item {
                    id: page
                    required property int index; required property string from
                    property var active: one
                    readonly property bool two: second.active
                    readonly property alias one: one
                    anchors.fill: parent; visible: win.tab === index
                    function openTwo(p) { second.first = p; if (second.active) second.item.go(p); else second.active = true; use(second.item); second.item.grab(); }
                    function closeTwo() { if (active === second.item) one.go(second.item.path); second.active = false; use(one); one.grab(); }
                    function use(p) { active = p; if (win.tab === index) win.pane = p; }
                    Pane { id: one; win: me; startPath: page.from; current: page.active === one; width: page.two ? (page.width - 8) / 2 : page.width; height: page.height; onActivated: page.use(one) }
                    Loader { id: second; property string first; active: false; x: one.width + 8; width: (page.width - 8) / 2; height: page.height
                        sourceComponent: Pane { win: me; startPath: second.first; current: page.active === this; onActivated: page.use(this) } }
                }
            }
        }
        Item {
            id: foot
            width: parent.width; height: 30; anchors.bottom: parent.bottom
            readonly property var m: win.pane ? win.pane.model : null
            Txt { height: parent.height; x: 6; width: parent.width - east.width - 20; font.pixelSize: 13; color: Theme.dim; text: !foot.m || win.pane.front && !foot.m.searching ? "" : (foot.m.selectedCount ? foot.m.selectedCount + " selected" + (foot.m.selectedSize ? ", " + foot.m.selectedSize : "") : foot.m.count.toLocaleString(Qt.locale(), "f", 0) + (foot.m.count === 1 ? " item" : " items")) + (foot.m.searching && foot.m.loading ? ", still searching…" : foot.free ? "  ·  " + foot.free : "") }
            property string free: { Ops.jobs; return win.pane ? Sys.freeSpace(win.pane.path) : ""; }
            Row { id: east; anchors.right: parent.right; height: parent.height; spacing: 8
                Rectangle { visible: Ops.jobs.length > 0; width: 200; height: 30; radius: Theme.r(15); color: Theme.card; clip: true
                    readonly property var j: Ops.jobs[0] || {}
                    Rectangle { height: parent.height; radius: parent.radius; width: parent.width * Math.max(0.08, parent.j.progress >= 0 ? parent.j.progress : 0.5); color: Theme.alpha(Theme.accent, 0.4); Behavior on width { NumberAnimation { duration: 120 } } }
                    Txt { anchors.fill: parent; leftPadding: 14; rightPadding: 12; font.pixelSize: 12; weight: 600; text: (parent.j.title || "") + (Ops.jobs.length > 1 ? " +" + (Ops.jobs.length - 1) : "") }
                    MouseArea { anchors.fill: parent; onClicked: jobs.open() } }
                Btn { visible: win.pane !== null && win.pane.trash; implicitHeight: 30; label: "Put all back"; enabled: foot.m !== null && foot.m.count > 0; onClicked: win.pane.restore(true) }
                Btn { visible: win.pane !== null && win.pane.trash; implicitHeight: 30; label: "Empty trash"; on: enabled; tint: Theme.bad; enabled: foot.m !== null && foot.m.count > 0; onClicked: win.emptyTrash() }
                Item { visible: win.pane !== null && !win.pane.paneList && !win.pane.front && main.width > 520; width: 110; height: parent.height
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Theme.card }
                    Rectangle { x: (parent.width - 16) * ((win.pane ? win.pane.zoom : 56) - 56) / 160; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: Theme.r(8); color: Theme.accent }
                    MouseArea { anchors.fill: parent; function set(x) { Conf.set("zoom", Math.round((56 + Math.max(0, Math.min(1, (x - 8) / (width - 16))) * 160) / 8) * 8); } onPressed: (m) => set(m.x); onPositionChanged: (m) => set(m.x) } }
            }
            Popup { id: jobs; x: parent.width - width; y: -height - 8; width: 340; padding: 14; background: Rectangle { color: Theme.solidCard; radius: Theme.r(20); border.width: 1; border.color: Theme.alpha(Theme.line, 0.6) }
                onOpened: if (!Ops.jobs.length) close()
                contentItem: Column { spacing: 14; Txt { visible: !Ops.jobs.length; text: "All done"; color: Theme.dim }
                    Repeater { model: Ops.jobs; Item { id: jb; required property var modelData; width: 312; height: 50; Txt { width: parent.width - 40; text: jb.modelData.title; weight: 620 } Txt { y: 19; width: parent.width - 40; font.pixelSize: 12; color: Theme.dim; elide: Text.ElideMiddle; text: jb.modelData.detail + (jb.modelData.left ? "  ·  " + jb.modelData.left : "") } Rectangle { y: 42; width: parent.width; height: 5; radius: 3; color: Theme.card; Rectangle { height: 5; radius: 3; color: Theme.accent; width: parent.width * (jb.modelData.progress >= 0 ? jb.modelData.progress : 0.5) } } Btn { anchors.right: parent.right; plain: true; implicitHeight: 32; icon: 0xF0156; tip: "Stop"; onClicked: Ops.cancel(jb.modelData.id) } } } } }
        }
    }
    Rectangle { id: prev; visible: win.previewOn; width: Math.max(260, Math.min(340, win.width * 0.24)); radius: Theme.r(22); color: Theme.alpha(Theme.surface, 0.4); anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 12 } Preview { anchors.fill: parent; win: me; visible: win.previewOn } }
    Pop { id: sortMenu
        Instantiator { model: [{ k: "name", t: "Name" }, { k: "date", t: "Newest first" }, { k: "size", t: "Biggest first" }, { k: "kind", t: "Kind" }]; delegate: Act { required property var modelData; text: modelData.t; checkable: true; checked: win.pane !== null && win.pane.model.sortKey === modelData.k; onTriggered: win.pane.sortBy(modelData.k, false) } onObjectAdded: (i, o) => sortMenu.insertItem(i, o); onObjectRemoved: (i, o) => sortMenu.removeItem(o) }
        Sep {}
        Act { text: "Turn the order around"; cp: 0xF04BA; onTriggered: win.pane.sortBy(win.pane.model.sortKey, true) }
    }
    Pop { id: more
        Act { text: "New folder"; cp: 0xF0257; keys: "Ctrl Shift N"; enabled: win.pane !== null && win.pane.writable; onTriggered: win.pane.make(true) }
        Act { text: "New tab"; cp: 0xF0415; keys: "Ctrl T"; onTriggered: win.newTab(win.pane.real ? win.pane.path : "") }
        Act { text: "New window"; cp: 0xF03CC; keys: "Ctrl N"; onTriggered: win.newWindow(win.pane.real ? win.pane.path : "") }
        Sep {}
        Act { text: "Hidden files"; checkable: true; checked: Conf.all.hidden || false; keys: "Ctrl H"; onTriggered: Conf.set("hidden", !Conf.all.hidden) }
        Act { text: "Sidebar"; checkable: true; checked: Conf.all.side ?? true; onTriggered: Conf.set("side", !(Conf.all.side ?? true)) }
        Act { text: "Undo " + Ops.undoLabel.toLowerCase(); cp: 0xF054C; keys: "Ctrl Z"; enabled: Ops.undoLabel !== ""; onTriggered: Ops.undo() }
    }
    Viewer { id: view; win: me; anchors.fill: parent; z: 20 }
    Loader { id: docs; property string which; anchors.fill: parent; z: 22
        onLoaded: { item.win = me; item.closed.connect(() => { if (win.pane) win.pane.grab(); }); } }
    Rectangle {
        id: toasts
        property string text; property bool bad: false; property bool undo: false; property bool on: false
        function show(t, b, u) { text = t; bad = b; undo = u; on = true; off.interval = b ? 7000 : u ? 5000 : 2600; off.restart(); }
        z: 30; anchors.horizontalCenter: parent.horizontalCenter; y: on ? win.height - height - 56 : win.height + 10
        width: Math.min(win.width - 40, tr.width + 36); height: Math.max(46, tt.implicitHeight + 22); radius: Theme.r(23); color: bad ? Theme.bad : Theme.cardHi; visible: y < win.height
        Behavior on y { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        Timer { id: off; onTriggered: toasts.on = false }
        Row { id: tr; anchors.centerIn: parent; spacing: 14
            Txt { id: tt; width: Math.min(implicitWidth, win.width - 190); anchors.verticalCenter: parent.verticalCenter; text: toasts.text; weight: 560; wrapMode: Text.Wrap; color: toasts.bad ? Theme.inkBad : Theme.text }
            Btn { visible: toasts.undo; implicitHeight: 30; label: "Undo"; on: true; anchors.verticalCenter: parent.verticalCenter; onClicked: { toasts.on = false; Ops.undo(); } } }
    }
    Sheets { id: sheets; win: me }
}
