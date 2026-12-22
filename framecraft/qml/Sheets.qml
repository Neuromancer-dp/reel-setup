import QtQuick
import QtQuick.Controls.Basic
import Framecraft
Item {
    id: root
    required property var win
    function ask(q) { yes.q = q; yes.open(); }
    function openWith(paths) { ow.paths = paths; ow.all = Desk.allApps(); ow.best = Desk.appsFor(paths[0]).map(a => a.id); find.text = ""; always.on = false; ow.open(); find.input.forceActiveFocus(); }
    function renameMany(paths) { rm.paths = paths; rfind.text = ""; rwith.text = ""; rm.mode = 0; rm.fail = ""; rm.open(); pat.input.forceActiveFocus(); }
    function props(paths) { if (!paths.length) return; pr.paths = paths; pr.info = {}; pr.size = ""; pr.open(); if (paths.length === 1) Sys.peek(paths[0]); Sys.measure(paths); }
    Sheet { id: yes; property var q: ({}); title: q.title || ""
        Txt { visible: text !== ""; width: parent.width; text: yes.q.text || ""; color: Theme.dim; wrapMode: Text.Wrap }
        buttons: [ Btn { label: "Cancel"; onClicked: yes.close() }, Btn { label: yes.q.yes || "OK"; on: true; tint: yes.q.danger ? Theme.bad : Theme.accent; focus: true; onClicked: { yes.close(); yes.q.run(); } } ]
    }
    // ---- two things with the same name
    Sheet { id: cl; property var q: Ops.questions.length ? Ops.questions[0] : null; property bool all: false; wide: 500; closePolicy: Popup.NoAutoClose
        visible: q !== null
        onQChanged: all = false
        title: q ? "“" + q.name + "” is already in " + (q.dir === Sys.home ? "Home" : q.dir.split("/").pop() || "System") : ""
        Repeater { model: cl.q ? [{ t: "Coming in", i: cl.q.sourceInfo, p: cl.q.source }, { t: "Already there", i: cl.q.targetInfo, p: cl.q.target }] : []
            Row { required property var modelData; spacing: 14; Pic { width: 54; height: 54; path: modelData.p; kind: Sys.kind(modelData.p) } Column { anchors.verticalCenter: parent.verticalCenter; Txt { text: modelData.t; weight: 620 } Txt { text: modelData.i; color: Theme.dim; font.pixelSize: 13 } } } }
        Check { text: "Do the same for the rest"; on: cl.all; onToggled: cl.all = !cl.all }
        Txt { visible: cl.q !== null && !cl.q.folders; width: parent.width; text: "A replaced file goes to the trash, so you can get it back."; font.pixelSize: Theme.small; color: Theme.faint; wrapMode: Text.Wrap }
        buttons: [ Btn { label: "Stop"; plain: true; onClicked: Ops.answer(cl.q.id, "cancel", false) }, Btn { label: "Skip"; onClicked: Ops.answer(cl.q.id, "skip", cl.all) }, Btn { label: "Keep both"; onClicked: Ops.answer(cl.q.id, "keep", cl.all) }, Btn { label: cl.q && cl.q.folders ? "Merge" : "Replace"; on: true; onClicked: Ops.answer(cl.q.id, cl.q.folders ? "merge" : "replace", cl.all) } ]
    }
    component Check: MouseArea { id: ch; property string text; property bool on; signal toggled(); width: cr.width; height: 26; onClicked: toggled(); Row { id: cr; spacing: 9; height: parent.height; Rectangle { width: 20; height: 20; radius: Theme.r(6); anchors.verticalCenter: parent.verticalCenter; color: ch.on ? Theme.accent : "transparent"; border.width: 2; border.color: ch.on ? Theme.accent : Theme.faint; Ico { anchors.centerIn: parent; visible: ch.on; cp: 0xF012C; size: 14; color: Theme.inkAccent } } Txt { text: ch.text; height: parent.height } } }
    // ---- open with
    Sheet { id: ow; property var paths: []; property var all: []; property var best: []; wide: 460
        title: "Open with"
        function use(a) { Desk.openWith(a.id, paths); if (always.on) Desk.makeDefault(a.id, paths[0]); close(); }
        Field { id: find; width: parent.width; icon: 0xF0349; hint: "Find an app"; onAccepted: if (lv.model.length) ow.use(lv.model[0]) }
        ListView { id: lv; width: parent.width; height: Math.min(340, root.win.height - 300); clip: true; acceptedButtons: Qt.NoButton; boundsBehavior: Flickable.StopAtBounds; ScrollBar.vertical: Bar {}
            model: { const t = find.text.toLowerCase(), l = ow.all.filter(a => a.name.toLowerCase().includes(t)); return ow.best.map(id => l.find(a => a.id === id)).filter(a => a).concat(l.filter(a => !ow.best.includes(a.id))); }
            delegate: Rectangle { id: ar; required property var modelData; required property int index; width: lv.width - 14; height: 40; radius: Theme.r(12); color: am.containsMouse ? Theme.cardHi : "transparent"; Image { x: 10; width: 24; height: 24; anchors.verticalCenter: parent.verticalCenter; sourceSize: Qt.size(48, 48); source: ar.modelData.icon ? "image://icon/" + encodeURIComponent(ar.modelData.icon) : ""; asynchronous: true } Txt { x: 46; height: parent.height; width: parent.width - 150; text: ar.modelData.name; weight: 520 } Txt { anchors { right: parent.right; rightMargin: 12 } height: parent.height; visible: ow.best.includes(ar.modelData.id); text: ar.index === 0 && ow.best[0] === ar.modelData.id ? "Usual app" : "Suggested"; font.pixelSize: Theme.small; color: Theme.accent } MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: ow.use(ar.modelData) } }
        }
        Check { id: always; text: "Always use it for this kind of file"; onToggled: on = !on }
        buttons: [ Btn { label: "Cancel"; onClicked: ow.close() } ]
    }
    // ---- rename several
    Sheet { id: rm; property var paths: []; property int mode: 0; property string fail; wide: 540
        title: "Rename " + paths.length + " items"
        readonly property var names: paths.map((p, i) => { const n = p.split("/").pop(), d = Sys.isDir(p) ? -1 : n.lastIndexOf("."), e = d > 0 ? n.slice(d) : "", b = d > 0 ? n.slice(0, d) : n; if (mode === 1) return rfind.text ? b.split(rfind.text).join(rwith.text) + e : n; const w = Math.max(2, String(paths.length).length), num = String(i + 1).padStart(w, "0"); const t = pat.text || "#"; return (t.includes("#") ? t : t + " #").replace(/#+/g, num).replace(/\*/g, b) + e; })
        function go() { fail = Ops.renameMany(paths, names); if (!fail) { const ns = names, ps = paths; root.win.pane.waiting = ps.map((p, i) => p.slice(0, p.lastIndexOf("/") + 1) + ns[i]); root.win.pane.model.refresh(); close(); } }
        Row { spacing: 8; Btn { label: "Number them"; on: rm.mode === 0; onClicked: rm.mode = 0 } Btn { label: "Swap words"; on: rm.mode === 1; onClicked: rm.mode = 1 } }
        Field { id: pat; visible: rm.mode === 0; width: parent.width; text: "* #"; hint: "Name"; onAccepted: rm.go() }
        Txt { visible: rm.mode === 0; width: parent.width; text: "# is the number, * is the old name"; font.pixelSize: Theme.small; color: Theme.faint }
        Row { visible: rm.mode === 1; spacing: 8; width: parent.width; Field { id: rfind; width: (parent.width - 8) / 2; hint: "Find" } Field { id: rwith; width: (parent.width - 8) / 2; hint: "Swap for"; onAccepted: rm.go() } }
        Rectangle { width: parent.width; height: Math.min(210, lst.contentHeight + 16); radius: Theme.r(14); color: Theme.alpha(Theme.bg, 0.35)
            ListView { id: lst; anchors.fill: parent; anchors.margins: 8; clip: true; acceptedButtons: Qt.NoButton; model: rm.names; ScrollBar.vertical: Bar {} delegate: Row { required property var modelData; required property int index; height: 26; spacing: 8; Txt { width: (lst.width - 50) / 2; height: 26; font.pixelSize: 13; color: Theme.faint; text: (rm.paths[index] || "").split("/").pop(); elide: Text.ElideMiddle } Ico { cp: 0xF0054; size: 13; height: 26; color: Theme.faint } Txt { width: (lst.width - 50) / 2; height: 26; font.pixelSize: 13; text: modelData; elide: Text.ElideMiddle } } } }
        Txt { visible: rm.fail !== ""; width: parent.width; text: rm.fail; color: Theme.bad; wrapMode: Text.Wrap }
        buttons: [ Btn { label: "Cancel"; onClicked: rm.close() }, Btn { label: "Rename"; on: true; onClicked: rm.go() } ]
    }
    // ---- details
    Sheet { id: pr; property var paths: []; property var info: ({}); property string size; wide: 480
        readonly property bool one: paths.length === 1
        title: one ? paths[0].split("/").pop() || "System" : paths.length + " items"
        onClosed: Sys.stopMeasuring()
        Connections { target: Sys; enabled: pr.visible; function onPeeked(p, i) { if (pr.one && p === pr.paths[0]) pr.info = i; } function onMeasured(p, b, f, d, done) { if (p.length === pr.paths.length && p[0] === pr.paths[0]) pr.size = Sys.sizeText(b) + " (" + b.toLocaleString(Qt.locale(), "f", 0) + " bytes)" + (pr.one && !pr.info.dir ? "" : ", " + f.toLocaleString(Qt.locale(), "f", 0) + " files, " + Math.max(0, d - (pr.one ? 1 : 0)) + " folders") + (done ? "" : "…"); } }
        Fact { k: "Location"; val: pr.paths.length ? pr.paths[0].slice(0, pr.paths[0].lastIndexOf("/")).replace(Sys.home, "~") || "/" : "" }
        Fact { visible: pr.one; k: "Kind"; val: pr.info.type || "" }
        Fact { k: "Total size"; val: pr.size || "Counting…" }
        Repeater { model: (pr.info.rows || []).filter(r => r.k !== "Size"); Fact { required property var modelData; k: modelData.k; val: modelData.v } }
        Fact { visible: pr.one; k: "Permissions"; val: pr.info.perm || "" }
        Check { visible: pr.one && pr.info.dir === false; text: "Can be run as a program"; on: pr.info.runs || false; onToggled: { const e = Sys.makeRunnable(pr.paths[0], !on); if (e) root.win.toast(e, true); Sys.peek(pr.paths[0]); } }
        buttons: [ Btn { label: "Close"; on: true; focus: true; onClicked: pr.close() } ]
    }
}
