pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// System numbers. Set `wanted` while showing them.
Singleton {
    id: root
    property bool wanted: false
    property int watchers: 0
    property var d: ({ cpu: 0, mem: 0, used: 0, total: 0, temp: 0, down: 0, up: 0, top: [] })
    function rate(b) { return b > 1048576 ? (b / 1048576).toFixed(1) + " MB/s" : Math.round(b / 1024) + " KB/s"; }
    Process {
        running: root.wanted || root.watchers > 0
        command: [Quickshell.shellPath("scripts/stats.py")]
        stdout: SplitParser { onRead: (l) => { try { root.d = JSON.parse(l); } catch (e) {} } }
    }
}
