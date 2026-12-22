import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.parts

// Lisa, on the same local model and helper as before (scripts/lisa.py, Ollama).
FocusScope {
    id: root
    readonly property string model: "openbmb/minicpm5:fp16"
    readonly property string script: Quickshell.shellPath("scripts/lisa.py")
    property var history: []
    property string turnText: ""
    property bool stopping: false
    property bool quiet: false
    property string lastPrompt: ""
    property string modelState: "unloaded"     // unloaded | loading | ready | offline
    readonly property bool busy: chatProc.running
    ListModel { id: chat }

    function opened() {
        input.forceActiveFocus();
        warm();
        if (Ui.arg !== "") { let a = Ui.arg; Ui.arg = ""; send(a); }
    }
    function warm() { if (warmProc.running || modelState === "ready") return; modelState = "loading"; warmProc.running = true; }

    function send(t) {
        t = t.trim();
        if (t === "" || busy) return;
        let m = t.match(/^\/files?\b\s*/i), content = m ? t.slice(m[0].length).trim() : t;
        if (content === "") return;
        settle();
        lastPrompt = t;
        history = history.concat([{ role: "user", content: content }]);
        add("user", t);
        input.text = ""; turnText = ""; stopping = false;
        chatProc.request = JSON.stringify({ model: model, messages: history, files: !!m });
        chatProc.running = true;
    }
    function add(kind, body, live) { chat.append({ kind: kind, body: body, live: !!live }); list.follow(); }
    function stop() { if (busy) { stopping = true; chatProc.signal(15); } }
    function newChat() { if (busy) { quiet = true; stop(); } history = []; target = ""; draining = false; reveal.running = false; chat.clear(); turnText = ""; input.forceActiveFocus(); }
    function end() { newChat(); warmProc.running = false; unload.running = true; modelState = "unloaded"; Ui.close(); }

    // Smooth streaming: tokens collect in target and are shown at a steady pace
    property string target: ""
    property bool draining: false
    property real acc: 0
    function liveRow() { let i = chat.count - 1; return i >= 0 && chat.get(i).kind === "assistant" && chat.get(i).live ? i : -1; }
    function settle() {
        let i = liveRow();
        if (i >= 0) { if (target.trim() === "") chat.remove(i); else { chat.setProperty(i, "body", target); chat.setProperty(i, "live", false); } }
        target = ""; draining = false; reveal.running = false;
    }
    FrameAnimation {
        id: reveal
        running: false
        onTriggered: {
            let i = root.liveRow();
            if (i < 0) { running = false; return; }
            let n = chat.get(i).body.length, left = root.target.length - n;
            if (left <= 0) { if (root.draining) root.settle(); else running = false; return; }
            root.acc += Math.min(frameTime, 0.1) * Math.max(root.draining ? 180 : 50, left * (root.draining ? 10 : 5));
            let k = Math.floor(root.acc);
            if (k < 1) return;
            root.acc -= k;
            chat.setProperty(i, "body", root.target.slice(0, n + k));
            list.follow();
        }
    }
    function handle(line) {
        let e; try { e = JSON.parse(line); } catch (x) { return; }
        let i = chat.count - 1;
        if (e.t === "token") {
            if (liveRow() < 0) { target = ""; acc = 0; draining = false; add("assistant", "", true); }
            target = (target + e.v).replace(/^\s+/, "");
            turnText += e.v; reveal.running = true; modelState = "ready";
        } else if (e.t === "tool") { settle(); add("tool", ({ list_dir: "Looking in ", read_file: "Reading ", find_files: "Finding ", search_text: "Searching for " }[e.tool] || e.tool + " ") + e.arg, true); }
        else if (e.t === "tool_result") { if (i >= 0 && chat.get(i).kind === "tool") { chat.setProperty(i, "body", chat.get(i).body + "  ·  " + e.summary); chat.setProperty(i, "live", false); } }
        else if (e.t === "msg") { history = history.concat([e.msg]); turnText = ""; }
        else if (e.t === "done") { if (liveRow() >= 0) { draining = true; reveal.running = true; } }
        else if (e.t === "error") { settle(); add("error", e.v); if (/reach Ollama/.test(e.v)) modelState = "offline"; }
    }
    Process {
        id: chatProc
        property string request: ""
        command: ["python3", "-I", root.script]
        stdinEnabled: true
        stdout: SplitParser { onRead: (l) => root.handle(l) }
        stderr: StdioCollector { id: err }
        onStarted: { write(request + "\n"); stdinEnabled = false; }
        onExited: (code) => {
            stdinEnabled = true;
            if (root.turnText.trim() !== "" && !root.quiet) root.history = root.history.concat([{ role: "assistant", content: root.turnText.trim() }]);
            root.turnText = "";
            if (!(code === 0 && !root.stopping && root.draining)) root.settle();
            if (root.quiet) root.quiet = false;
            else if (root.stopping) root.add("error", "Stopped.");
            else if (code !== 0) root.add("error", "Lisa's helper stopped: " + (err.text.trim().split("\n").pop() || "exit code " + code));
            root.stopping = false;
        }
    }
    Process { id: warmProc; command: ["python3", "-I", root.script, "--warm", root.model]; stdout: StdioCollector { onStreamFinished: root.modelState = text.indexOf('"done"') >= 0 ? "ready" : "offline" } }
    Process { id: unload; command: ["ollama", "stop", root.model] }

    IpcHandler {
        target: "lisa"
        function ask(t: string): void { root.send(t); }
        function newChat(): void { root.newChat(); }
        function endConversation(): void { root.end(); }
        function state(): string { return JSON.stringify({ model: root.modelState, busy: root.busy, rows: chat.count, last: chat.count ? chat.get(chat.count - 1).body : "" }); }
    }
    Keys.onPressed: (e) => {
        let c = e.modifiers & Qt.ControlModifier;
        if (c && e.key === Qt.Key_L) root.newChat();
        else if (c && e.key === Qt.Key_E) root.end();
        else if (c && e.key === Qt.Key_Period) root.stop();
        else return;
        e.accepted = true;
    }

    Item {
        id: head
        width: parent.width; height: 48
        Rectangle { id: av; width: 44; height: 44; radius: Theme.r(root.busy ? 14 : 22); color: Theme.accent; rotation: root.busy ? 45 : 0
            Behavior on radius { NumberAnimation { duration: 300 } } Behavior on rotation { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
            Ico { anchors.centerIn: parent; rotation: -parent.rotation; cp: 0xF0674; color: Theme.inkAccent; size: 21 } }
        Column {
            anchors { left: av.right; leftMargin: 12; verticalCenter: av.verticalCenter }
            Txt { text: "Lisa"; font.pixelSize: 18; weight: 720; round: 100 }
            Txt { font.pixelSize: Theme.small; color: root.modelState === "offline" ? Theme.bad : Theme.dim; text: root.busy ? "Thinking" : ({ ready: "Ready", loading: "Waking up…", offline: "Ollama isn't running", unloaded: "Asleep" })[root.modelState] }
        }
        Row {
            anchors { right: parent.right; verticalCenter: av.verticalCenter } spacing: 6
            Btn { icon: 0xF04DB; visible: root.busy; onClicked: root.stop() }
            Btn { icon: 0xF0415; onClicked: root.newChat() }
            Btn { icon: 0xF0425; onClicked: root.end() }
        }
    }
    ListView {
        id: list
        anchors { top: head.bottom; bottom: box.top; left: parent.left; right: parent.right; topMargin: 10; bottomMargin: 12 }
        clip: true; spacing: 10
        model: chat
        function follow() { if (contentHeight - contentY - height < 160) Qt.callLater(positionViewAtEnd); }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 } NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: 320; easing.type: Easing.OutBack } }
        delegate: Item {
            id: m
            required property string kind
            required property string body
            required property bool live
            readonly property bool mine: kind === "user"
            width: ListView.view.width; height: bub.height
            Rectangle {
                id: bub
                anchors.right: m.mine ? parent.right : undefined
                width: Math.min(m.width * (m.mine ? 0.8 : 0.94), body.implicitWidth + 32)
                height: m.kind === "tool" || m.kind === "error" ? body.implicitHeight + 10 : body.implicitHeight + 24
                radius: Theme.r(20)
                bottomRightRadius: m.mine ? 6 : 20; bottomLeftRadius: m.kind === "assistant" ? 6 : 20
                color: m.mine ? Theme.accent : m.kind === "assistant" ? Theme.card : "transparent"
                TextEdit {
                    id: body
                    readonly property string shown: String(m.body).split("```").map((p, i) => i % 2 ? p : p.replace(/([^\n])\n(?=[^\n])/g, "$1  \n")).join("```")
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 }
                    text: shown; textFormat: m.kind === "assistant" ? TextEdit.MarkdownText : TextEdit.PlainText
                    readOnly: true; selectByMouse: true; wrapMode: TextEdit.Wrap; selectionColor: Theme.accentSoft; selectedTextColor: Theme.inkSoft
                    font.family: Theme.font; font.pixelSize: m.kind === "tool" || m.kind === "error" ? 13 : 15
                    color: m.mine ? Theme.inkAccent : m.kind === "error" ? Theme.bad : m.kind === "tool" ? Theme.dim : Theme.text
                    onLinkActivated: (l) => Quickshell.execDetached(["xdg-open", l])
                }
            }
        }
    }
    Column {
        anchors.centerIn: list; spacing: 14; visible: chat.count === 0
        Txt { text: "What's on your mind?"; font.pixelSize: 26; weight: 700; round: 100; anchors.horizontalCenter: parent.horizontalCenter }
        Txt { text: "Start with /file to let Lisa look through your files"; color: Theme.dim; anchors.horizontalCenter: parent.horizontalCenter }
    }
    Rectangle {
        id: box
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Math.min(140, Math.max(50, input.implicitHeight + 28)); radius: Theme.r(20); color: Theme.card
        TextEdit {
            id: input
            anchors { left: parent.left; right: go.left; verticalCenter: parent.verticalCenter; leftMargin: 18; rightMargin: 10 }
            focus: true; wrapMode: TextEdit.Wrap; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; selectionColor: Theme.accent; selectByMouse: true; textFormat: TextEdit.PlainText
            Keys.onPressed: (e) => {
                if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & Qt.ShiftModifier)) { root.send(text); e.accepted = true; }
                else if (e.key === Qt.Key_Up && text === "" && root.lastPrompt) { text = root.lastPrompt; cursorPosition = text.length; e.accepted = true; }
            }
            Txt { text: "Message Lisa"; color: Theme.faint; font.pixelSize: 15; visible: input.text === "" }
        }
        Btn { id: go; anchors { right: parent.right; rightMargin: 6; bottom: parent.bottom; bottomMargin: 6 } implicitHeight: 38; icon: 0xF048A; on: input.text.trim() !== ""; onClicked: root.send(input.text) }
    }
}
