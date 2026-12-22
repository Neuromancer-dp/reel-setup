pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.Mpris

// What is open, saved settings, and small shared services.
Singleton {
    id: root
    property string panel: ""
    property string arg: ""
    property string screen: Niri.focusedOutput
    property bool greeting: false

    readonly property var panels: ["launcher", "clipboard", "media", "control", "wallpaper", "today", "booru", "lisa", "gallery", "help", "power", "phone"]
    property int launcherH: 520
    property int clipH: 520
    property int mediaH: 236         // grows when there are lyrics
    // panel: [width, height]
    readonly property var sizes: ({
        launcher: [620, launcherH], clipboard: [620, clipH], media: [560, mediaH], control: [460, arg === "" ? 466 : 520], phone: [640, 370],
        wallpaper: [1240, 420], today: [660, 392], booru: [1180, 800], lisa: [600, 720],
        gallery: [1560, 940], help: [980, 560], power: [600, 150]
    })
    readonly property var alias_: ({ wifi: ["control", "wifi"], audio: ["control", "audio"], bluetooth: ["control", "bluetooth"] })

    function open(id, a) {
        let t = alias_[id];
        if (t) { id = t[0]; a = t[1]; }
        if (id === "themes") { close(); openSettings("themes"); return; }
        if (id === "anime") { close(); openSettings("anime"); return; }
        if (id === "settings") { openSettings(a); return; }
        if (!sizes[id]) return;
        osd = "";
        screen = Niri.focusedOutput;
        arg = a || "";
        panel = id;
    }
    function close() { panel = ""; arg = ""; }
    function toggle(id) {
        let t = alias_[id] || [id, ""];
        if (id === "settings" && settings) settings = false;
        else if (panel === t[0] && arg === t[1]) close(); else open(id);
    }

    // --- saved settings
    property alias cfg: store
    // One write per batch, and blocking: an older write finishing late would put its values back
    Timer { id: saveTimer; interval: 60; onTriggered: { settingsFile.writeAdapter(); applyTimer.restart(); } }
    FileView {
        id: settingsFile
        path: Theme.stateDir + "/settings.json"
        blockLoading: true
        blockWrites: true
        printErrors: false
        onAdapterUpdated: saveTimer.restart()
        JsonAdapter {
            id: store
            property bool dnd: false
            property bool buddy: true
            property bool safeOnly: true
            property var usage: ({})
            // shell
            property bool autohide: true
            property bool showEmpty: true
            property int hideDelay: 450
            property bool clock24: true
            property bool showDate: true
            property bool tidyTray: true
            property real glass: 0.62
            property real motion: 1
            property bool greeting: true
            property string greetName: ""
            property int toastSecs: 6
            property bool toastLeft: false
            property string scheme: "scheme-tonal-spot"
            property string mode: "dark"
            property bool showPhone: true
            // music
            property bool musicDock: true
            property bool lyrics: true
            property real lyricsShift: 0
            // night light; from and to are minutes after midnight
            property string night: "auto"
            property int nightTemp: 4000
            property int nightFrom: 1200
            property int nightTo: 420
            // desktop widgets: kind -> { on, x, y, s }, only what differs from widgetKinds
            property var widgets: ({})
            property string clockFace: "cookie"
            property string photoShape: "flower"
            property string photoDir: ""
            property int photoEvery: 30
            property string noteText: ""
            property string pcPicture: ""
            // themes, see Themes.qml
            property string theme: ""       // palette id, empty to follow the wallpaper
            property int themeAccent: -1    // 8 to 15 picks another accent from the palette
            property int tint: 0            // how far the wallpaper is pulled to the palette, percent
            property real shape: 1
            property string headFont: ""
            property string effect: "none"
            property string look: ""
            property var lookBase: ({})
            property var myPalettes: []
            property var myLooks: []
            // anime mode, see Anime.qml
            property bool anime: false
            property string animeColour: "sakura"   // sakura, miku, yume, or wall for the wallpaper's own
            property string animeOutfit: "match"    // match, daily, or one from Anime.outfits
            property bool animePetals: true
            property bool animeChibi: true
            property bool animeEars: true
            property bool animeText: true
            property bool animeFont: true
            // niri, written to generated/settings.kdl by scripts/apply.py
            property int gaps: 10
            property int corner: 16
            property int ring: 2
            property bool shadows: true
            property real colWidth: 0.5
            property string center: "never"
            property bool followMouse: false
            property bool tap: true
            property bool natural: true
            property bool dwt: false
            property bool padFlat: true
            property real padSpeed: 0
            property real padScroll: 1
            property bool mouseFlat: true
            property real mouseSpeed: 0
            property string kbLayout: "us"
            property int repeatDelay: 600
            property int repeatRate: 25
            property bool numlock: true
            property var outputs: ({ "eDP-1": { scale: 1 } })
            // hypridle, seconds; 0 means never
            property int idleDim: 150
            property int idleLock: 300
            property int idleOff: 450
            property int idleSleep: 600
            property string wallpaperDir: Quickshell.env("HOME") + "/Pictures/Wallpapers"
        }
    }
    Timer { id: applyTimer; interval: 350; onTriggered: applyProc.running ? restart() : applyProc.running = true }
    property string applyError: ""
    Process {
        id: applyProc
        command: [Quickshell.shellPath("scripts/apply.py")]
        stderr: StdioCollector { onStreamFinished: { root.applyError = text.trim(); if (text) console.warn("apply.py:", text); } }
    }
    Binding { target: Theme; property: "speed"; value: store.motion }
    Binding { target: Theme; property: "glass"; value: store.glass }
    Binding { target: Theme; property: "round"; value: store.shape }
    Binding { target: Theme; property: "head"; value: store.headFont }
    readonly property string clockFmt: store.clock24 ? "HH:mm" : "h:mm AP"

    // --- desktop widgets: file name, label, icon, what it is, centre x and y (0 to 1), on by default
    readonly property var widgetKinds: [
        ["Clock", "Clock", 0xF0954, "Three faces to pick from", 0.105, 0.155, true],
        ["Player", "Now playing", 0xF075A, "The cover art moves with the music", 0.875, 0.115, true],
        ["Photo", "Photo", 0xF02E9, "Double-click for the next one", 0.105, 0.42, true],
        ["Phone", "Phone", 0xF011C, "Battery and quick sends", 0.895, 0.275, true],
        ["Lyrics", "Lyrics", 0xF0369, "Big, in time with the song", 0.5, 0.78, false],
        ["Wave", "Visualiser", 0xF0EA2, "Moves with whatever is playing", 0.5, 0.6, false],
        ["System", "System monitor", 0xF061A, "Processor, memory, heat, busiest apps", 0.895, 0.455, false],
        ["Battery", "Battery", 0xF0079, "Fills like a glass", 0.27, 0.13, false],
        ["Calendar", "Calendar", 0xF00ED, "This month", 0.095, 0.72, false],
        ["Year", "Year in dots", 0xF0E19, "One dot for every day", 0.5, 0.115, false],
        ["Sticky", "Note", 0xF039A, "Jot something down", 0.91, 0.69, false],
        // the last two belong to anime mode
        ["Mascot", "Mascot", 0xF011B, "Say hello to her", 0.105, 0.655, true, true],
        ["Word", "Word of the day", 0xF05CA, "A little Japanese every day", 0.105, 0.86, true, true]]
    function widget(kind) {
        let k = widgetKinds.find(w => w[0] === kind);
        let w = Object.assign({ on: k[6], x: k[4], y: k[5], s: 1 }, store.widgets[kind] || {});
        w.wanted = w.on;
        if (k[7] && !store.anime) w.on = false;
        return w;
    }
    function setWidget(kind, o) {
        let all = Object.assign({}, store.widgets);
        all[kind] = Object.assign({}, all[kind] || {}, o);
        store.widgets = all;
    }
    function tidyWidgets() {
        let all = {};
        for (let k of widgetKinds) all[k[0]] = { on: widget(k[0]).wanted, s: widget(k[0]).s };
        store.widgets = all;
    }

    // --- settings window
    property bool settings: false
    property string settingsPage: "look"
    function openSettings(page) { close(); if (page) settingsPage = page; settings = true; }

    function countLaunch(id) {
        let u = Object.assign({}, store.usage);
        u[id] = (u[id] || 0) + 1;
        store.usage = u;
    }

    // --- wallpaper
    property point revealFrom: Qt.point(0.5, 1)
    property bool changingWall: wallProc.running
    function setWallpaper(path, x, y) {
        if (wallProc.running) { if (path === Theme.wallpaper) recolourAgain = true; return; }
        revealFrom = Qt.point(x === undefined ? 0.5 : x, y === undefined ? 0.9 : y);
        wallProc.command = [Quickshell.shellPath("scripts/wall.py"), "apply", path, store.scheme, store.mode, store.anime ? ({ sakura: "#ff8fb8", miku: "#39c5bb", yume: "#a98bff" })[store.animeColour] || Themes.arg : Themes.arg, String(store.tint)];
        wallProc.running = true;
    }
    function recolour() { if (Theme.wallpaper) setWallpaper(Theme.wallpaper); }
    property bool recolourAgain: false
    Process { id: wallProc; onExited: if (root.recolourAgain) { root.recolourAgain = false; Qt.callLater(root.recolour); } stderr: StdioCollector { onStreamFinished: if (text) console.warn("wall.py:", text) } }

    // --- volume and brightness, with the little pop-up in the strip
    property string osd: ""          // "" | volume | mic | brightness
    property real brightness: 0
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : false
    readonly property bool micMuted: source && source.audio ? source.audio.muted : false
    PwObjectTracker { objects: [root.sink, root.source] }
    property bool armed: false       // ignore the first values that arrive at login
    Timer { running: true; interval: 3000; onTriggered: root.armed = true }
    Connections {
        target: root.sink ? root.sink.audio : null
        function onVolumeChanged() { root.showOsd("volume"); }
        function onMutedChanged() { root.showOsd("volume"); }
    }
    Connections {
        target: root.source ? root.source.audio : null
        function onMutedChanged() { root.showOsd("mic"); }
    }
    function showOsd(kind) {
        if (!armed || panel !== "" || greeting) return;
        osd = kind;
        osdTimer.restart();
    }
    Timer { id: osdTimer; interval: 1500; onTriggered: root.osd = "" }

    function readBrightness(show) { brightProc.show = show; brightProc.running = true; }
    function setBrightness(v) {
        brightness = Math.max(0.01, Math.min(1, v));
        Quickshell.execDetached(["brightnessctl", "-q", "set", Math.round(brightness * 100) + "%"]);
    }
    Process {
        id: brightProc
        property bool show: false
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                let f = text.trim().split(",");
                if (f.length > 3) root.brightness = parseInt(f[3]) / 100;
                if (brightProc.show) root.showOsd("brightness");
            }
        }
    }
    Component.onCompleted: readBrightness(false)

    // --- battery
    // Live draw straight from the kernel; UPower only updates about twice a minute.
    // Whatever shows it calls readWatts() while it is on screen.
    property real watts: 0
    function readWatts() { if (!wattProc.running) wattProc.running = true; }
    Process {
        id: wattProc
        command: ["sh", "-c", "for b in /sys/class/power_supply/BAT*; do if [ -r $b/power_now ]; then cat $b/power_now; elif [ -r $b/current_now ]; then echo $(( $(cat $b/current_now) * $(cat $b/voltage_now) / 1000000 )); fi; done"]
        stdout: StdioCollector { onStreamFinished: root.watts = text.trim().split("\n").reduce((a, v) => a + Math.abs(Number(v) || 0), 0) / 1e6 }
    }
    readonly property string wattText: watts >= 0.1 ? watts.toFixed(1) + " W" : ""
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery && battery.ready && battery.isLaptopBattery
    readonly property int percent: hasBattery ? Math.round(battery.percentage * 100) : 100
    readonly property bool charging: hasBattery && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.FullyCharged || battery.state === UPowerDeviceState.PendingCharge)

    // --- music: the playing one, else the last one that is still around
    readonly property var player: {
        let l = Mpris.players.values;
        return l.find(p => p.isPlaying) || l.find(p => p.trackTitle) || null;
    }
    readonly property bool playing: player !== null && player.isPlaying

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property date now: clock.date

    property bool caffeine: false

    function glyph(cp) { return String.fromCodePoint(cp); }
    function fileUrl(p) { return p ? "file://" + p.split("/").map(encodeURIComponent).join("/") : ""; }
    function copy(text) { Quickshell.execDetached(["wl-copy", "--", text]); }

    IpcHandler {
        target: "ui"
        function toggle(id: string): void { root.toggle(id); }
        function open(id: string, arg: string): void { root.open(id, arg); }
        function close(): void { root.close(); }
        function brightness(): void { root.readBrightness(true); }
        function wallpaper(path: string): void { root.setWallpaper(path); }
        function theme(id: string): string { return Themes.byId(id) ? "ok" : "no theme called " + id; }
        function themeState(): string { let s = {}; for (let k of Themes.keys) s[k] = store[k]; return JSON.stringify(s); }
        function anime(): void { Anime.set(!store.anime); }
        function greet(): void { root.greeting = false; root.greeting = true; }
        function state(): string { return JSON.stringify({ panel: root.panel, arg: root.arg, osd: root.osd, windows: Object.keys(Niri.windows).length, workspaces: Niri.workspaces.length }); }
    }
}
