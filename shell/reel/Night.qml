pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Night light: warmer colours, on a schedule or whenever you like
Singleton {
    id: root
    readonly property int mins: Ui.now.getHours() * 60 + Ui.now.getMinutes()
    readonly property bool due: {
        if (Ui.cfg.night !== "auto") return Ui.cfg.night === "on";
        let a = Ui.cfg.nightFrom, b = Ui.cfg.nightTo;
        return a <= b ? mins >= a && mins < b : mins >= a || mins < b;
    }
    property bool flip: false        // the quick toggle, until the schedule next changes
    onDueChanged: flip = false
    readonly property bool on: due !== flip
    property bool available: true
    readonly property int goal: on ? Ui.cfg.nightTemp : 6500
    function toggle() { flip = !flip; }
    function hhmm(m) { return Qt.formatTime(new Date(2000, 0, 1, Math.floor(m / 60) % 24, m % 60), Ui.clockFmt); }

    onGoalChanged: push()
    Component.onCompleted: push()
    function push() {
        if (goal < 6500) { rest.stop(); if (proc.running) proc.write(goal + "\n"); else proc.running = true; }
        else if (proc.running) { proc.write("6500\n"); rest.restart(); }
    }
    Timer { id: rest; interval: 4000; onTriggered: proc.running = false }
    Process {
        id: proc
        stdinEnabled: true
        command: [Quickshell.shellPath("scripts/night/night")]
        onStarted: write(root.goal + "\n")
        stdout: SplitParser { onRead: (l) => { if (l === "unavailable") root.available = false; } }
    }
}
