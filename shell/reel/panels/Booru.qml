import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import qs
import qs.parts

// Booru browser on the same backend (scripts/booru.sh): throttled, cached, safe posts by default.
FocusScope {
    id: root
    readonly property var sites: ({
        yandere: ["yande.re", "https://yande.re/post/show/", 30], konachan: ["Konachan", "https://konachan.net/post/show/", 30],
        aibooru: ["AIBooru", "https://aibooru.online/posts/", 30], sakuga: ["Sakuga", "https://www.sakugabooru.com/post/show/", 30],
        wallhaven: ["Wallhaven", "https://wallhaven.cc/w/", 24] })
    readonly property string script: Quickshell.shellPath("scripts/booru.sh")
    readonly property string cache: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/reel/booru"
    readonly property string saveDir: Quickshell.env("HOME") + "/Pictures/booru"
    property string site: "yandere"
    property int page: 1
    property string state_: "idle"        // idle | loading | ok | empty | error
    property string message: ""
    property var tips: []
    property bool viewing: false
    property string big: ""
    property string toast: ""
    property bool wrapToEnd: false
    property var again: null
    ListModel { id: posts }
    readonly property var cur: posts.count > 0 && grid.currentIndex >= 0 ? posts.get(Math.min(grid.currentIndex, posts.count - 1)) : null
    function opened() { grid.forceActiveFocus(); if (state_ === "idle") search(1); }

    function tags() {
        let t = field.text.trim().split(/\s+/).filter(x => x);
        if (Ui.cfg.safeOnly) t = t.filter(x => !/^-?rating:/i.test(x)).concat(["rating:safe"]);
        return t.join(" ");
    }
    function search(p) {
        tips = [];
        if (find.running) { again = p; return; }
        page = Math.max(1, p); state_ = "loading"; thumbs.running = false;
        find.command = ["bash", script, "search", site, String(page), String(sites[site][2]), tags()];
        find.running = true;
    }
    function fill(text) {
        let l = text.split("\n");
        if (!l[0].startsWith("OK")) { message = l[0].replace(/^ERR \S+ ?/, "") || "The site didn't answer"; state_ = "error"; return; }
        let r = []; try { r = JSON.parse(l[1] || "[]"); } catch (e) {}
        // the site's own filter first, then ours: never show an unsafe post in safe mode
        if (Ui.cfg.safeOnly) r = r.filter(p => p.rating === "s" || p.rating === "g");
        posts.clear();
        let a = ["bash", script, "thumbs", cache + "/thumbs"];
        for (let p of r) {
            let ext = String(p.file_ext || "jpg").toLowerCase();
            posts.append({ pid: String(p.id), md5: p.md5, tags: p.tags || "", w: p.width || 0, h: p.height || 0, ext: ext, video: ext === "mp4" || ext === "webm",
                sample: p.sample_url || p.file_url || p.preview_url, file: p.file_url || p.sample_url || p.preview_url, thumb: "" });
            a.push(p.md5, p.preview_url);
        }
        state_ = posts.count ? "ok" : "empty";
        grid.currentIndex = wrapToEnd ? posts.count - 1 : 0;
        wrapToEnd = false;
        if (viewing) { if (posts.count) show(); else viewing = false; }
        if (posts.count) { thumbs.command = a; thumbs.running = true; }
    }
    Process {
        id: find
        environment: ({ QS_CACHE_DIR: root.cache.replace(/\/booru$/, "") })
        stdout: StdioCollector { onStreamFinished: if (root.again === null) root.fill(text.trim()) }
        onExited: if (root.again !== null) { let p = root.again; root.again = null; Qt.callLater(() => root.search(p)); }
    }
    Process {
        id: thumbs
        stdout: SplitParser { onRead: (l) => { if (!l.startsWith("T ")) return; let m = l.slice(2); for (let i = 0; i < posts.count; i++) if (posts.get(i).md5 === m) { posts.setProperty(i, "thumb", "file://" + root.cache + "/thumbs/" + m + ".jpg"); break; } } }
    }
    // real tag names while you type
    function word() { let w = field.text.split(/\s+/).pop().replace(/^-/, ""); return w.length > 1 && w.indexOf(":") < 0 ? w : ""; }
    Timer { id: tipT; interval: 450; onTriggered: { let w = root.word(); if (w === "" || tipP.running) return; tipP.command = ["bash", root.script, "tags", root.site, w]; tipP.running = true; } }
    Process { id: tipP; environment: find.environment; stdout: StdioCollector { onStreamFinished: { let l = text.trim().split("\n"); try { root.tips = l[0] === "OK" && field.input.activeFocus ? JSON.parse(l[1]) : []; } catch (e) {} } } }
    function take(t) { let p = field.text.split(/\s+/), neg = p[p.length - 1].startsWith("-") ? "-" : ""; p.pop(); p.push(neg + t); field.text = p.join(" "); search(1); grid.forceActiveFocus(); }

    // viewer and saving
    function show() {
        if (!cur) return;
        viewing = true; big = ""; toast = "";
        let ext = cur.sample.split("?")[0].split(".").pop().toLowerCase();
        get.running = false;
        get.then = "show"; get.md5 = cur.md5;
        get.command = ["bash", script, "fetch", cur.sample, cache + "/samples/" + cur.md5 + "." + (ext.length < 5 ? ext : "jpg")];
        Qt.callLater(() => get.running = true);
    }
    function save(wall) {
        if (!cur || saver.running) return;
        toast = "Saving…"; saver.wall = wall;
        saver.command = ["bash", script, "fetch", cur.file, saveDir + "/" + site + "-" + cur.pid + "." + cur.ext];
        saver.running = true;
    }
    Process { id: get; property string then: ""; property string md5: ""; stdout: StdioCollector { onStreamFinished: { let t = text.trim(); if (!t || !root.cur || get.md5 !== root.cur.md5) return; if (t.startsWith("OK ")) root.big = t.slice(3); else root.toast = t.replace(/^ERR \S+ ?/, ""); } } }
    Process { id: saver; property bool wall: false; stdout: StdioCollector { onStreamFinished: { let t = text.trim(); if (t.startsWith("OK ")) { root.toast = "Saved to Pictures/booru"; if (saver.wall) Ui.setWallpaper(t.slice(3), 0.5, 0.5); } else root.toast = t.replace(/^ERR \S+ ?/, ""); } } }
    function step(d) {
        let i = grid.currentIndex + d;
        if (i >= posts.count) { if (posts.count >= sites[site][2] * 0.6) search(page + 1); return; }
        if (i < 0) { if (page > 1) { wrapToEnd = true; search(page - 1); } return; }
        grid.currentIndex = i;
        if (viewing) show();
    }
    Keys.onPressed: (e) => {
        let k = e.key, n = Math.floor(grid.width / grid.cellWidth);
        if (k === Qt.Key_Escape && viewing) viewing = false;
        else if (field.input.activeFocus) { if (k === Qt.Key_Down) grid.forceActiveFocus(); else return; }
        else if (k === Qt.Key_Left) step(-1);
        else if (k === Qt.Key_Right) step(1);
        else if (k === Qt.Key_Up && !viewing) { if (grid.currentIndex >= n) grid.currentIndex -= n; }
        else if (k === Qt.Key_Down && !viewing) { if (grid.currentIndex + n < posts.count) grid.currentIndex += n; }
        else if (k === Qt.Key_Return || k === Qt.Key_Space) { if (viewing) viewing = false; else show(); }
        else if (k === Qt.Key_S) save(false);
        else if (k === Qt.Key_W && cur && !cur.video) save(true);
        else if (k === Qt.Key_Slash) { viewing = false; field.input.forceActiveFocus(); }
        else return;
        e.accepted = true;
    }

    IpcHandler { target: "booru"; function view(i: int): void { grid.currentIndex = i; root.show(); } function source(s: string): void { if (root.sites[s]) { root.site = s; root.search(1); } } function state(): string { return JSON.stringify({ site: root.site, status: root.state_, posts: posts.count, message: root.message, big: root.big }); } }
    GridView {
        id: grid
        anchors { fill: parent; bottomMargin: 110 }
        clip: true; focus: true; keyNavigationEnabled: false
        cellWidth: width / 6; cellHeight: cellWidth
        model: posts
        opacity: root.state_ === "loading" ? 0.4 : 1
        Behavior on opacity { NumberAnimation { duration: 160 } }
        delegate: Item {
            id: c
            required property var model
            required property int index
            width: grid.cellWidth; height: grid.cellHeight
            Rounded { anchors { fill: parent; margins: 5 } radius: Theme.r(18); decode: 300; source: c.model.thumb; scale: ma.containsMouse ? 1.03 : 1; Behavior on scale { NumberAnimation { duration: 160 } }
                Ico { visible: c.model.video; anchors { right: parent.right; top: parent.top; margins: 8 } cp: 0xF040A; size: 18; color: Theme.accent } }
            Rectangle { anchors { fill: parent; margins: 2 } radius: Theme.r(20); color: "transparent"; border.width: 3; border.color: Theme.accent; visible: c.GridView.isCurrentItem && grid.activeFocus }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { grid.currentIndex = c.index; grid.forceActiveFocus(); root.show(); } }
        }
    }
    Txt { anchors.centerIn: grid; width: 520; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; visible: posts.count === 0 && root.state_ !== "ok"; color: root.state_ === "error" ? Theme.bad : Theme.dim; font.pixelSize: 16
        text: root.state_ === "loading" ? "Looking…" : root.state_ === "error" ? root.message : root.state_ === "empty" ? "No posts match. Tags are exact names, so pick one from the suggestions as you type." : "" }
    // suggestions
    Row {
        anchors { left: parent.left; bottom: foot.top; bottomMargin: 8 } spacing: 6
        visible: root.tips.length > 0
        Repeater { model: root.tips.slice(0, 6); Btn { required property var modelData; implicitHeight: 34; label: modelData[0].slice(0, 24); onClicked: root.take(modelData[0]) } }
    }
    Row {
        visible: root.tips.length === 0
        anchors { left: parent.left; bottom: foot.top; bottomMargin: 8 } spacing: 6
        Repeater { model: Object.keys(root.sites); Btn { required property string modelData; implicitHeight: 38; label: root.sites[modelData][0]; on: root.site === modelData; onClicked: { root.site = modelData; root.search(1); grid.forceActiveFocus(); } } }
    }
    Item {
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 48
        Field { id: field; width: parent.width - 330; hint: "Tags, separated by spaces"; input.onTextEdited: tipT.restart(); onAccepted: { root.search(1); grid.forceActiveFocus(); } }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 8
            Btn { icon: 0xF0565; label: "Safe"; on: Ui.cfg.safeOnly; onClicked: { Ui.cfg.safeOnly = !Ui.cfg.safeOnly; root.search(1); } }
            Btn { icon: 0xF0141; enabled: root.page > 1; onClicked: root.search(root.page - 1) }
            Txt { width: 52; height: 40; horizontalAlignment: Text.AlignHCenter; text: root.page; weight: 700 }
            Btn { icon: 0xF0142; onClicked: root.search(root.page + 1) }
        }
    }
    Viewer {
        id: view
        anchors.fill: parent
        open: root.viewing
        source: root.big !== "" && root.cur && !root.cur.video ? Ui.fileUrl(root.big) : ""
        fallback: root.cur ? root.cur.thumb : ""
        caption: root.toast || (root.cur ? root.cur.w + " × " + root.cur.h + (root.cur.tags ? "   " + root.cur.tags : "") : "")
        onPrev: root.step(-1); onNext: root.step(1); onClosed: root.viewing = false
        Btn { icon: 0xF03CC; label: "Web page"; onClicked: { Quickshell.execDetached(["xdg-open", root.sites[root.site][1] + root.cur.pid]); Ui.close(); } }
        Btn { icon: 0xF01DA; label: "Save"; onClicked: root.save(false) }
        Btn { visible: root.cur !== null && !root.cur.video; icon: 0xF02E9; label: "Set as wallpaper"; on: true; onClicked: root.save(true) }
    }
    Loader {
        active: root.viewing && root.cur !== null && root.cur.video && root.big !== ""
        anchors { fill: parent; bottomMargin: 58; leftMargin: 70; rightMargin: 70 }
        sourceComponent: Video { source: Ui.fileUrl(root.big); autoPlay: true; loops: MediaPlayer.Infinite }
    }
}
