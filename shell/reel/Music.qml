pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Lyrics and the visualiser feed. Both only run while something on screen shows them.
Singleton {
    id: root
    readonly property var p: Ui.player
    // who is showing what
    property bool dockBars: false
    property bool deskBars: false
    property bool panelOpen: false
    property bool deskLyrics: false

    // --- visualiser: 32 levels from 0 to 1, about 30 times a second
    readonly property int count: 32
    property var bars: new Array(32).fill(0)
    property real level: 0           // overall loudness, smoothed
    property real turn: 0            // slow rotation that follows the music
    readonly property bool listening: Ui.playing && (dockBars || deskBars || panelOpen)
    onListeningChanged: if (!listening) { bars = new Array(32).fill(0); level = 0; }
    Process {
        running: root.listening
        command: ["/usr/bin/cava", "-p", Quickshell.shellPath("scripts/cava.conf")]
        stdout: SplitParser {
            onRead: (l) => {
                if (!root.listening) return;
                let v = l.split(";"), out = [], sum = 0;
                for (let i = 0; i < 32; i++) { let x = Math.min(1, (Number(v[i]) || 0) / 100); out.push(x); sum += x; }
                if (sum === 0 && root.level < 0.002) return;      // silence: nothing to redraw
                root.bars = out;
                root.level += (sum / 32 - root.level) * 0.3;
                root.turn = (root.turn + 0.25 + root.level * 1.6) % 360;
            }
        }
    }

    // --- lyrics
    readonly property string key: p && p.trackTitle && p.trackArtist && p.length > 45 && p.length < 900 ? [p.trackTitle, p.trackArtist, p.trackAlbum || "", Math.round(p.length)].join("\u0001") : ""
    readonly property bool wanted: Ui.cfg.lyrics && (panelOpen || deskLyrics)
    property string have: ""
    property var lines: []
    property int idx: -1
    property real pos: 0
    readonly property bool found: lines.length > 0 && have === key
    readonly property string line: found && idx >= 0 ? lines[idx][1] : ""
    readonly property string next: found && idx + 1 < lines.length ? lines[idx + 1][1] : ""
    onKeyChanged: { lines = []; idx = -1; settle.restart(); }
    onWantedChanged: settle.restart()
    // Browsers send the title before the length, so wait until things stop changing
    Timer {
        id: settle; interval: 700
        onTriggered: {
            if (!root.wanted || root.key === "" || root.have === root.key) return;
            if (fetch.running) { restart(); return; }
            fetch.asked = root.key;
            fetch.command = [Quickshell.shellPath("scripts/lyrics.py")].concat(root.key.split("\u0001"));
            fetch.running = true;
        }
    }
    Process {
        id: fetch
        property string asked: ""
        stdout: StdioCollector { onStreamFinished: { try { if (fetch.asked === root.key) { root.lines = JSON.parse(text); root.have = fetch.asked; root.idx = -1; } } catch (e) {} } }
    }
    Timer {
        running: root.wanted && root.found && root.p !== null; interval: 150; repeat: true; triggeredOnStart: true
        onTriggered: {
            root.pos = root.p.position + Ui.cfg.lyricsShift;
            let i = -1;
            while (i + 1 < root.lines.length && root.lines[i + 1][0] <= root.pos + 0.15) i++;
            if (i !== root.idx) root.idx = i;
        }
    }
    function seek(i) { if (p && p.canSeek) p.position = Math.max(0, lines[i][0] - Ui.cfg.lyricsShift); }
    Binding { target: Ui; property: "mediaH"; value: root.found ? 476 : 236 }
}
