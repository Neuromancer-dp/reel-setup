pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live state from niri's event stream, plus actions.
Singleton {
    id: root
    property var workspaces: []
    property var windows: ({})
    property var focusedId: null
    property bool overview: false
    property int rev: 0

    readonly property var focused: { void rev; return focusedId !== null && windows[focusedId] ? windows[focusedId] : null; }
    readonly property string focusedOutput: { let w = workspaces.find(w => w.is_focused); return w ? (w.output || "") : ""; }

    function workspacesOn(output) {
        return workspaces.filter(w => w.output === output).sort((a, b) => a.idx - b.idx);
    }
    function activeOn(output) { return workspaces.find(w => w.output === output && w.is_active) || null; }
    function windowsOn(wsId) {
        void rev;
        return Object.values(windows).filter(w => w.workspace_id === wsId);
    }

    function action(name, args) {
        if (!act.connected) act.connected = true;
        let a = {}; a[name] = args || {};
        act.write(JSON.stringify({ Action: a }) + "\n");
        act.flush();
    }
    function focusWindow(id) { action("FocusWindow", { id: id }); }
    function closeWindow(id) { action("CloseWindow", { id: id }); }
    function focusWorkspace(id) { action("FocusWorkspace", { reference: { Id: id } }); }

    function handle(line) {
        let e;
        try { e = JSON.parse(line); } catch (err) { return; }
        let k = Object.keys(e)[0], v = e[k];
        switch (k) {
        case "WorkspacesChanged": workspaces = v.workspaces; break;
        case "WorkspaceActivated": {
            let t = workspaces.find(w => w.id === v.id);
            if (!t) break;
            workspaces = workspaces.map(w => {
                let n = Object.assign({}, w);
                if (w.output === t.output) n.is_active = w.id === v.id;
                if (v.focused) n.is_focused = w.id === v.id;
                return n;
            });
            break;
        }
        case "WindowsChanged": {
            let m = {}; focusedId = null;
            for (let w of v.windows) { m[w.id] = w; if (w.is_focused) focusedId = w.id; }
            windows = m; rev++;
            break;
        }
        case "WindowOpenedOrChanged":
            windows[v.window.id] = v.window;
            if (v.window.is_focused) focusedId = v.window.id;
            rev++;
            break;
        case "WindowClosed":
            delete windows[v.id];
            if (focusedId === v.id) focusedId = null;
            rev++;
            break;
        case "WindowFocusChanged": focusedId = v.id; break;
        case "WindowLayoutsChanged":
            for (let c of v.changes) if (windows[c[0]]) windows[c[0]].layout = c[1];
            rev++;
            break;
        case "OverviewOpenedOrClosed": overview = v.is_open; break;
        }
    }

    Socket {
        id: events
        path: Quickshell.env("NIRI_SOCKET") || ""
        connected: path !== ""
        onConnectedChanged: if (connected) { write('"EventStream"\n'); flush(); }
        parser: SplitParser { onRead: (line) => root.handle(line) }
    }
    Socket {
        id: act
        path: Quickshell.env("NIRI_SOCKET") || ""
        connected: path !== ""
        parser: SplitParser { onRead: (line) => { if (line.indexOf("Err") >= 0) console.warn("niri:", line); } }
    }
}
