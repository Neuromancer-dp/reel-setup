import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import qs.parts

// One box: apps, open windows, panels, sums.  / files   : emoji   ? Lisa
FocusScope {
    id: root
    property var emoji: []
    property var files: []
    readonly property string q: field.text
    function opened() { field.text = Ui.arg; list.currentIndex = 0; field.input.forceActiveFocus(); }

    readonly property var panels: [
        ["Wallpapers", "wallpaper", 0xF02E9], ["Gallery", "gallery", 0xF02F9], ["Booru", "booru", 0xF03D8], ["Lisa", "lisa", 0xF0674],
        ["Settings", "settings", 0xF0493], ["Themes", "themes", 0xF0E0C], ["Anime mode", "anime", 0xF024A], ["Phone", "phone", 0xF011C], ["Clipboard history", "clipboard", 0xF0147], ["Quick settings", "control", 0xF0493], ["Wi-Fi", "wifi", 0xF05A9],
        ["Bluetooth", "bluetooth", 0xF00AF], ["Sound", "audio", 0xF057E], ["Calendar and notifications", "today", 0xF00ED],
        ["Music", "media", 0xF075A], ["Shortcuts", "help", 0xF030C], ["Power", "power", 0xF0425]]

    function score(name, q) {
        name = name.toLowerCase();
        if (name === q) return 100;
        if (name.startsWith(q)) return 80;
        let i = name.indexOf(q);
        if (i > 0) return /[\s\-_.]/.test(name[i - 1]) ? 65 : 45;
        let j = 0;
        for (let c of name) if (c === q[j]) j++;
        return j === q.length && q.length > 1 ? 18 : 0;
    }
    function calc(t) {
        if (!/^[\d\s+\-*\/().%^,]+$/.test(t) || !/\d\s*[+\-*\/%^]\s*[\d(.\-]/.test(t)) return null;
        try {
            let v = Function("return (" + t.replace(/,/g, "").replace(/\^/g, "**") + ")")();
            return typeof v === "number" && isFinite(v) ? String(Math.round(v * 1e10) / 1e10) : null;
        } catch (e) { return null; }
    }
    readonly property var results: {
        let s = q.trim().toLowerCase(), out = [];
        if (q.startsWith("?")) return [{ kind: "ask", name: q.slice(1).trim() || "Ask Lisa anything", sub: "Lisa", icon: 0xF0674 }];
        if (q.startsWith(":")) {
            let w = s.slice(1).split(/\s+/);
            return emoji.filter(e => w.every(x => e[1].indexOf(x) >= 0)).slice(0, 40).map(e => ({ kind: "emoji", name: e[1], sub: "Copy", glyph: e[0] }));
        }
        if (q.startsWith("/")) return files.map(f => ({ kind: "file", name: f.split("/").filter(x => x).pop(), sub: f.replace(Quickshell.env("HOME"), "~"), icon: f.endsWith("/") ? 0xF024B : 0xF0214, path: f }));
        let use = Ui.cfg.usage;
        for (let e of DesktopEntries.applications.values) {
            if (e.noDisplay) continue;
            let sc = s === "" ? 1 : Math.max(score(e.name, s), 0.7 * score(e.genericName || "", s), (e.keywords || []).some(k => k.toLowerCase().startsWith(s)) ? 30 : 0);
            if (sc > 0) out.push({ kind: "app", name: e.name, sub: e.genericName || e.comment || "", entry: e, sc: sc + Math.min(20, 5 * Math.log2(1 + (use[e.id] || 0))) });
        }
        if (s !== "") {
            for (let w of Object.values(Niri.windows)) {
                let sc = Math.max(score(w.title || "", s), score(w.app_id || "", s));
                if (sc > 0) out.push({ kind: "win", name: w.title || w.app_id, sub: "Open window", win: w, sc: sc + 6 });
            }
            for (let p of panels) { let sc = score(p[0], s); if (sc > 20) out.push({ kind: "panel", name: p[0], sub: "Reel", icon: p[2], id: p[1], sc: sc }); }
        }
        out.sort((a, b) => b.sc - a.sc || a.name.localeCompare(b.name));
        let c = calc(s);
        if (c !== null) out.unshift({ kind: "calc", name: c, sub: "Enter to copy", icon: 0xF00EC });
        return out.slice(0, 50);
    }
    onResultsChanged: list.currentIndex = 0
    onQChanged: {
        if (q.startsWith(":") && emoji.length === 0) emojiFile.reload();
        if (q.startsWith("/") && q.length > 2) fileTimer.restart(); else files = [];
    }
    FileView { id: emojiFile; path: Quickshell.shellPath("scripts/emoji.json"); onLoaded: root.emoji = JSON.parse(text()) }
    Timer { id: fileTimer; interval: 160; onTriggered: { fd.running = false; fd.command = ["fd", "--fixed-strings", "--max-results", "300", "--color", "never", "--hidden", "--exclude", "node_modules", "--exclude", ".git", "--exclude", ".cache", "--exclude", ".steam", "--exclude", ".wine", "--exclude", ".cargo", "--", root.q.slice(1), Quickshell.env("HOME")]; fd.running = true; } }
    Process { id: fd; stdout: StdioCollector { onStreamFinished: {
        let s = root.q.slice(1).toLowerCase(), base = p => p.split("/").filter(x => x).pop().toLowerCase();
        let rank = p => (base(p) === s ? 0 : base(p).startsWith(s) ? 1 : 2) * 1000 + p.length;
        root.files = text.split("\n").filter(l => l).sort((a, b) => rank(a) - rank(b)).slice(0, 40);
    } } }

    function run(r) {
        if (!r) return;
        if (r.kind === "panel") { Ui.open(r.id); return; }
        if (r.kind === "ask") { Ui.open("lisa", q.slice(1).trim()); return; }
        Ui.close();
        if (r.kind === "app") {
            Ui.countLaunch(r.entry.id);
            if (r.entry.runInTerminal) Quickshell.execDetached([Quickshell.shellPath("scripts/term.sh"), "-e"].concat(r.entry.command));
            else r.entry.execute();
        }
        else if (r.kind === "win") Niri.focusWindow(r.win.id);
        else if (r.kind === "calc") Ui.copy(r.name);
        else if (r.kind === "emoji") Ui.copy(r.glyph);
        else if (r.kind === "file") Quickshell.execDetached(["xdg-open", r.path]);
    }

    Binding { target: Ui; property: "launcherH"; value: Math.min(520, 58 + Math.max(2, root.results.length) * 52) }
    ListView {
        id: list
        anchors { fill: parent; bottomMargin: 58 }
        clip: true
        spacing: 2
        model: root.results
        // Best match sits next to the box you type in
        verticalLayoutDirection: ListView.BottomToTop
        highlightMoveDuration: 160
        highlight: Rectangle { radius: Theme.inner; color: Theme.accentSoft }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool sel: ListView.isCurrentItem
            width: ListView.view.width; height: 50
            Item {
                id: pic
                x: 10; width: 32; height: 32; anchors.verticalCenter: parent.verticalCenter
                IconImage {
                    anchors.fill: parent
                    readonly property var e: row.modelData.kind === "app" ? row.modelData.entry : row.modelData.kind === "win" ? DesktopEntries.heuristicLookup(row.modelData.win.app_id || "") : null
                    source: e ? Quickshell.iconPath(e.icon, true) || Quickshell.iconPath("application-x-executable", true) : ""
                    visible: e !== null
                    scale: row.sel ? 1.12 : 1
                    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                }
                Ico { anchors.centerIn: parent; visible: !!row.modelData.icon; cp: row.modelData.icon || 0; size: 21; color: row.sel ? Theme.inkSoft : Theme.accent }
                Text { anchors.centerIn: parent; visible: !!row.modelData.glyph; text: row.modelData.glyph || ""; font.pixelSize: 24; font.family: "Noto Color Emoji" }
            }
            Txt { id: nm; anchors { left: pic.right; leftMargin: 14; verticalCenter: parent.verticalCenter } width: Math.min(implicitWidth, row.width * 0.6); text: row.modelData.name; font.pixelSize: row.modelData.kind === "calc" ? 20 : 15; weight: row.sel ? 700 : 550; color: row.sel ? Theme.inkSoft : Theme.text }
            Txt { anchors { left: nm.right; right: parent.right; leftMargin: 12; rightMargin: 14; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; text: row.modelData.sub; font.pixelSize: Theme.small; color: row.sel ? Theme.inkSoft : Theme.faint }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.run(row.modelData) }
        }
    }
    Txt { anchors.centerIn: list; visible: root.results.length === 0; text: root.q.startsWith("/") ? "Type a file name" : "No matches"; color: Theme.faint }
    Field {
        id: field
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        hint: "Search, or type  / files   : emoji   ? Lisa"
        onAccepted: root.run(root.results[list.currentIndex])
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Up || (e.key === Qt.Key_Tab)) { list.incrementCurrentIndex(); e.accepted = true; }
            else if (e.key === Qt.Key_Down || e.key === Qt.Key_Backtab) { list.decrementCurrentIndex(); e.accepted = true; }
        }
    }
}
