pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The paired phone, through KDE Connect (scripts/phone.py)
Singleton {
    id: root
    property var d: ({ running: false, paired: false, here: false, notes: [] })
    readonly property bool here: !!d.here
    readonly property int charge: here && d.charge !== undefined ? d.charge : -1
    readonly property var notes: d.notes || []
    property string said: ""         // short result of the last action
    Timer { id: hush; interval: 3500; onTriggered: root.said = "" }
    function say(t) { said = t; hush.restart(); }
    function send(o) { if (helper.running) helper.write(JSON.stringify(o) + "\n"); }
    function ring() { send({ do: "ring" }); }
    function pickFiles() { if (!picker.running) picker.running = true; }
    readonly property var words: ({ ring: ["Ringing", "Couldn't ring it"], sendClipboard: ["Clipboard sent", "Couldn't send the clipboard"], shareUrls: ["Sending", "Couldn't send that"],
        startBrowsing: ["Opening files", "Couldn't open its files"], sendReply: ["Reply sent", "Couldn't reply"], start: ["Looking for your phone", "KDE Connect didn't start"] })
    Process {
        id: helper
        running: true
        stdinEnabled: true
        command: [Quickshell.shellPath("scripts/phone.py")]
        onExited: again.restart()
        stdout: SplitParser {
            onRead: (l) => {
                let o; try { o = JSON.parse(l); } catch (e) { return; }
                if (o.done !== undefined || o.failed !== undefined) {
                    let w = root.words[o.done || o.failed];
                    if (w) root.say(o.done ? w[0] : w[1]);
                    if (o.failed) console.warn("phone:", o.failed, o.why);
                } else root.d = o;
            }
        }
    }
    Timer { id: again; interval: 5000; onTriggered: helper.running = true }
    Process {
        id: picker
        command: ["zenity", "--file-selection", "--multiple", "--separator=\n", "--title=Send to " + (root.d.name || "phone")]
        stdout: StdioCollector { onStreamFinished: { let f = text.split("\n").filter(x => x !== ""); if (f.length) root.send({ do: "files", paths: f }); } }
    }
}
