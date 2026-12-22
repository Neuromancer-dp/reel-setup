import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Framecraft
import Framecraft.Media
// One video: play, cut a part out, change it into another kind, subtitles
FocusScope {
    id: vp
    required property var gal
    property bool trimming: false
    property real cutFrom: 0
    property real cutTo: 0
    property bool exact: false
    property bool shown: true                // the bars; they hide while playing and the mouse rests
    readonly property bool fullScreen: Window.window ? Window.window.visibility === Window.FullScreen : false
    readonly property var subs: mpv.tracks.filter(t => t.type === "sub")
    readonly property var sounds: mpv.tracks.filter(t => t.type === "audio")
    readonly property string base: mpv.source.split("/").pop().replace(/\.[^.]+$/, "")
    readonly property string dir: mpv.source.slice(0, mpv.source.lastIndexOf("/"))

    function open(p) { trimming = false; cutFrom = 0; cutTo = 0; mpv.source = p; mpv.paused = false; poke(); }
    function stop() { mpv.source = ""; job.cancel(); }
    function full(on) { const w = Window.window; if (!w) return; w.visibility = on ? Window.FullScreen : Window.Windowed; }
    function poke() { shown = true; idle.restart(); }
    function clock(s) { s = Math.max(0, s || 0); const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, x = Math.floor(s % 60); return (h ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(x).padStart(2, "0"); }
    function fine(s) { return clock(s) + "." + Math.floor((s % 1) * 10); }
    function startTrim() { trimming = true; cutFrom = Math.max(0, mpv.position - 0.001); cutTo = mpv.duration; poke(); }
    function convert(kind) {
        const ext = { mp4: ".mp4", webm: ".webm", gif: ".gif", mp3: ".mp3" }[kind];
        const out = job.freeName(dir, base + (trimming ? " (cut)" : ""), ext);
        job.run(kind, mpv.source, out, { from: trimming ? cutFrom : 0, to: trimming ? cutTo : 0, length: mpv.duration });
    }
    function saveCut() {
        const ext = "." + mpv.source.split(".").pop();
        job.run("trim", mpv.source, job.freeName(dir, base + " (cut)", ext), { from: cutFrom, to: cutTo, exact: exact, length: mpv.duration });
    }
    function grab() {
        const pics = Sys.home + "/Pictures/Screenshots"; const out = job.freeName(Sys.exists(pics) ? pics : Sys.home + "/Pictures", base + " " + clock(mpv.position).replace(/:/g, "."), ".png");
        mpv.saveFrame(out);
    }

    Timer { id: idle; interval: 2600; onTriggered: if (!mpv.paused && !vp.trimming && !barHover.hovered && !topHover.hovered) vp.shown = false }
    MediaJob { id: job
        onDone: (what, file, ok, why) => {
            if (!ok) { vp.gal.toast(why, true); return; }
            vp.gal.toast("Saved “" + file.split("/").pop() + "”");
            vp.gal.list = vp.gal.list.concat([]);   // keep the place; the new file shows up in the folder
        }
    }
    Connections { target: mpv; function onPausedChanged() { vp.poke(); } }

    Keys.onPressed: (e) => {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier; e.accepted = true; poke();
        switch (e.key) {
        case Qt.Key_Space: case Qt.Key_K: mpv.paused = !mpv.paused; break;
        case Qt.Key_Left: mpv.seek(mpv.position - (shift ? 1 : ctrl ? 30 : 5), shift); break;
        case Qt.Key_Right: mpv.seek(mpv.position + (shift ? 1 : ctrl ? 30 : 5), shift); break;
        case Qt.Key_J: mpv.seek(mpv.position - 10); break;
        case Qt.Key_L: mpv.seek(mpv.position + 10); break;
        case Qt.Key_Up: mpv.volume = mpv.volume + 5; break;
        case Qt.Key_Down: mpv.volume = mpv.volume - 5; break;
        case Qt.Key_M: mpv.muted = !mpv.muted; break;
        case Qt.Key_F: vp.full(!vp.fullScreen); break;
        case Qt.Key_Comma: mpv.paused = true; mpv.step(-1); break;
        case Qt.Key_Period: mpv.paused = true; mpv.step(1); break;
        case Qt.Key_BracketLeft: mpv.speed = Math.max(0.25, mpv.speed - 0.25); break;
        case Qt.Key_BracketRight: mpv.speed = Math.min(4, mpv.speed + 0.25); break;
        case Qt.Key_Home: mpv.seek(0); break;
        case Qt.Key_PageDown: gal.step(1); break;
        case Qt.Key_PageUp: gal.step(-1); break;
        case Qt.Key_I: if (!trimming) startTrim(); cutFrom = Math.min(mpv.position, cutTo - 0.1); break;
        case Qt.Key_O: if (!trimming) startTrim(); cutTo = Math.max(mpv.position, cutFrom + 0.1); break;
        case Qt.Key_S: if (ctrl) { grab(); break; } e.accepted = false; break;
        case Qt.Key_Escape: if (fullScreen) full(false); else if (trimming) trimming = false; else gal.close(); break;
        case Qt.Key_Backspace: gal.close(); break;
        default: e.accepted = false;
        }
    }

    MpvItem {
        id: mpv; anchors.fill: parent
        onPausedChanged: if (!paused && Music.playing) Music.pause()   // one thing makes sound at a time
        onFrameSaved: (file, ok) => ok ? vp.gal.toast("Saved the frame to " + file.split("/").slice(-2).join("/")) : vp.gal.toast("The frame couldn't be saved", true)
    }
    MouseArea {
        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.BackButton
        cursorShape: vp.shown ? Qt.ArrowCursor : Qt.BlankCursor
        onPositionChanged: vp.poke()
        onClicked: (m) => { if (m.button === Qt.BackButton) vp.gal.close(); else { mpv.paused = !mpv.paused; vp.forceActiveFocus(); } }
        onDoubleClicked: (m) => { if (m.button === Qt.LeftButton) { mpv.paused = !mpv.paused; vp.full(!vp.fullScreen); } }
        onWheel: (w) => { mpv.volume = mpv.volume + (w.angleDelta.y > 0 ? 5 : -5); vp.poke(); }
    }
    // big state in the middle, briefly
    Rectangle {
        anchors.centerIn: parent; width: 84; height: 84; radius: 42; color: "#88000000"
        visible: mpv.ended || mpv.error !== "" || mpv.buffering
        Ico { anchors.centerIn: parent; cp: mpv.error !== "" ? 0xF0156 : mpv.ended ? 0xF0450 : 0xF0450; size: 40; color: "white" }
        MouseArea { anchors.fill: parent; onClicked: { if (mpv.ended) mpv.paused = false; } }
    }
    Txt { anchors { horizontalCenter: parent.horizontalCenter; top: parent.verticalCenter; topMargin: 56 } visible: mpv.error !== ""; color: "white"; text: "This video can't be played: " + mpv.error }

    // ---- top
    Rectangle {
        id: top
        width: parent.width; height: 64; opacity: vp.shown ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.normal } }
        gradient: Gradient { GradientStop { position: 0; color: "#b0000000" } GradientStop { position: 1; color: "transparent" } }
        HoverHandler { id: topHover }
        Btn { id: bk; x: 12; y: 10; plain: true; icon: 0xF004D; tip: "Back (Esc)"; ink: "white"; onClicked: vp.gal.close() }
        Column {
            anchors { left: bk.right; leftMargin: 10; right: tr.left; rightMargin: 12; top: parent.top; topMargin: 12 }
            Txt { width: parent.width; text: mpv.source.split("/").pop(); heading: true; weight: 650; font.pixelSize: 15; color: "white"; elide: Text.ElideMiddle }
            Txt { width: parent.width; font.pixelSize: Theme.small; color: "#ccffffff"; text: mpv.videoSize.width > 0 ? mpv.videoSize.width + " × " + mpv.videoSize.height + (vp.gal.list.length > 1 ? "  ·  " + (vp.gal.at + 1) + " of " + vp.gal.list.length : "") : "" }
        }
        Row { id: tr; spacing: 4; anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 10 }
            Btn { plain: true; icon: 0xF0141; tip: "The one before (Page Up)"; visible: vp.gal.list.length > 1; enabled: vp.gal.at > 0; onClicked: vp.gal.step(-1) }
            Btn { plain: true; icon: 0xF0142; tip: "The next one (Page Down)"; visible: vp.gal.list.length > 1; enabled: vp.gal.at < vp.gal.list.length - 1; onClicked: vp.gal.step(1) }
            Btn { plain: true; icon: 0xF01D9; tip: "More"; onClicked: more.popup(this, width - 270, height + 6) }
        }
    }

    // ---- bottom
    Rectangle {
        id: bar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
        height: col.height + 20; radius: Theme.r(22); color: Theme.alpha(Theme.solidCard, 0.9)
        opacity: vp.shown ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.normal } }
        HoverHandler { id: barHover; onHoveredChanged: vp.poke() }
        Column {
            id: col; x: 14; y: 10; width: parent.width - 28; spacing: 6
            // the timeline
            Item {
                id: line; width: parent.width; height: 26
                readonly property real d: Math.max(0.001, mpv.duration)
                function at(x) { return Math.max(0, Math.min(1, x / width)) * d; }
                Rectangle { id: track; anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: ha.containsMouse || ha.pressed ? 8 : 5; radius: 4; color: Theme.alpha(Theme.text, 0.18)
                    Behavior on height { NumberAnimation { duration: Theme.fast } }
                    Rectangle { visible: vp.trimming; x: vp.cutFrom / line.d * parent.width; width: (vp.cutTo - vp.cutFrom) / line.d * parent.width; height: parent.height; radius: 4; color: Theme.alpha(Theme.warm, 0.55) }
                    Rectangle { width: mpv.position / line.d * parent.width; height: parent.height; radius: 4; color: Theme.accent }
                }
                Rectangle { x: mpv.position / line.d * line.width - 7; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; radius: 7; color: Theme.accent; visible: ha.containsMouse || ha.pressed }
                MouseArea {
                    id: ha; anchors.fill: parent; hoverEnabled: true; preventStealing: true
                    onPressed: (m) => mpv.seek(line.at(m.x), true)
                    onPositionChanged: (m) => { if (pressed) mpv.seek(line.at(m.x), false); }
                    onReleased: (m) => mpv.seek(line.at(m.x), true)
                }
                Rectangle {   // the time under the mouse
                    visible: ha.containsMouse; y: -30; x: Math.max(0, Math.min(line.width - width, ha.mouseX - width / 2)); width: ht.implicitWidth + 16; height: 24; radius: 12; color: Theme.solidCard
                    Txt { id: ht; anchors.centerIn: parent; font.pixelSize: Theme.small; text: vp.clock(line.at(ha.mouseX)) }
                }
                // the ends of the part to keep
                Repeater {
                    model: vp.trimming ? 2 : 0
                    Rectangle {
                        required property int index
                        x: (index === 0 ? vp.cutFrom : vp.cutTo) / line.d * line.width - width / 2; y: -4; width: 12; height: 34; radius: 4; color: Theme.warm
                        Rectangle { anchors.centerIn: parent; width: 2; height: 14; color: Theme.inkWarm }
                        MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.SizeHorCursor; preventStealing: true
                            onPositionChanged: (m) => { const t = line.at(mapToItem(line, m.x, 0).x); if (parent.index === 0) vp.cutFrom = Math.min(t, vp.cutTo - 0.1); else vp.cutTo = Math.max(t, vp.cutFrom + 0.1); mpv.seek(parent.index === 0 ? vp.cutFrom : vp.cutTo, true); } }
                    }
                }
            }
            Item {
                width: parent.width; height: 40
                Row { spacing: 4; anchors.verticalCenter: parent.verticalCenter
                    Btn { implicitHeight: 40; on: true; icon: mpv.paused || mpv.ended ? 0xF040A : 0xF03E4; iconSize: 22; tip: mpv.paused ? "Play (Space)" : "Pause (Space)"; onClicked: mpv.paused = !mpv.paused }
                    Btn { plain: true; icon: 0xF04D5; tip: "Back one frame (,)"; onClicked: { mpv.paused = true; mpv.step(-1); } }
                    Btn { plain: true; icon: 0xF04D7; tip: "Forward one frame (.)"; onClicked: { mpv.paused = true; mpv.step(1); } }
                    Txt { height: 36; leftPadding: 8; font.features: { "tnum": 1 }; text: vp.clock(mpv.position) + "  /  " + vp.clock(mpv.duration); color: Theme.dim }
                }
                Row { spacing: 4; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    Btn { plain: true; icon: mpv.muted || mpv.volume === 0 ? 0xF0581 : mpv.volume < 50 ? 0xF0580 : 0xF057E; tip: "Sound (M)"; onClicked: mpv.muted = !mpv.muted }
                    Slider { id: vol; width: 100; height: 36; from: 0; to: 100; value: mpv.volume; onMoved: { mpv.volume = value; mpv.muted = false; }
                        background: Rectangle { x: vol.leftPadding; y: vol.topPadding + vol.availableHeight / 2 - 2; width: vol.availableWidth; height: 4; radius: 2; color: Theme.cardHi; Rectangle { width: vol.visualPosition * parent.width; height: 4; radius: 2; color: Theme.text } }
                        handle: Rectangle { x: vol.leftPadding + vol.visualPosition * (vol.availableWidth - width); y: vol.topPadding + vol.availableHeight / 2 - 7; width: 14; height: 14; radius: 7; color: Theme.text } }
                    Btn { plain: mpv.speed === 1; on: mpv.speed !== 1; label: mpv.speed + "×"; implicitHeight: 36; tip: "Speed ([ and ])"; onClicked: speedMenu.popup(this, 0, -speedMenu.height - 6) }
                    Btn { plain: true; icon: 0xF0A17; tip: "Subtitles and sound"; onClicked: subMenu.popup(this, width - 270, -subMenu.height - 6) }
                    Btn { plain: !mpv.loop; on: mpv.loop; icon: 0xF0456; tip: "Play again and again"; onClicked: mpv.loop = !mpv.loop }
                    Btn { plain: true; icon: 0xF0D5D; tip: "Save this frame as a picture (Ctrl S)"; onClicked: vp.grab() }
                    Btn { plain: !vp.trimming; on: vp.trimming; icon: 0xF0190; tip: "Cut a part out (I and O)"; onClicked: vp.trimming ? vp.trimming = false : vp.startTrim() }
                    Btn { plain: true; icon: vp.fullScreen ? 0xF0294 : 0xF0293; tip: "Full screen (F)"; onClicked: vp.full(!vp.fullScreen) }
                }
            }
            // cutting
            Item {
                visible: vp.trimming; width: parent.width; height: 40
                Row { spacing: 8; anchors.verticalCenter: parent.verticalCenter
                    Btn { implicitHeight: 34; label: "Start " + vp.fine(vp.cutFrom); tip: "Start here (I)"; onClicked: vp.cutFrom = Math.min(mpv.position, vp.cutTo - 0.1) }
                    Btn { implicitHeight: 34; label: "End " + vp.fine(vp.cutTo); tip: "End here (O)"; onClicked: vp.cutTo = Math.max(mpv.position, vp.cutFrom + 0.1) }
                    Txt { height: 34; color: Theme.dim; text: "Keeps " + vp.clock(vp.cutTo - vp.cutFrom) }
                }
                Row { spacing: 8; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    CheckBox { id: ex; checked: vp.exact; onToggled: vp.exact = checked; text: "To the frame (slower)"; contentItem: Txt { leftPadding: ex.indicator.width + 8; text: ex.text; color: Theme.dim }
                        indicator: Rectangle { x: ex.leftPadding; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; radius: 6; color: ex.checked ? Theme.accent : "transparent"; border.width: ex.checked ? 0 : 2; border.color: Theme.faint
                            Ico { anchors.centerIn: parent; visible: ex.checked; cp: 0xF012C; size: 15; color: Theme.inkAccent } } }
                    Btn { implicitHeight: 34; label: "Play the part"; plain: true; onClicked: { mpv.seek(vp.cutFrom, true); mpv.paused = false; } }
                    Btn { implicitHeight: 34; label: "Save the part"; icon: 0xF0193; on: true; enabled: !job.running; onClicked: vp.saveCut() }
                }
            }
        }
    }
    // a job going on
    Rectangle {
        anchors { right: parent.right; top: parent.top; margins: 16; topMargin: 70 }
        visible: job.running; height: 40; radius: 20; width: jr.width + 24; color: Theme.alpha(Theme.solidCard, 0.94)
        Row { id: jr; anchors.centerIn: parent; spacing: 10
            Txt { text: job.title + "… " + Math.round(job.progress * 100) + "%"; anchors.verticalCenter: parent.verticalCenter }
            Btn { implicitHeight: 28; plain: true; icon: 0xF0156; tip: "Stop"; onClicked: job.cancel() } }
    }

    Pop { id: speedMenu; implicitWidth: 140
        Repeater { model: [0.5, 0.75, 1, 1.25, 1.5, 2]
            Act { required property real modelData; text: modelData + "×"; checkable: true; checked: mpv.speed === modelData; onTriggered: mpv.speed = modelData } }
    }
    Pop { id: subMenu; implicitWidth: 270
        Act { text: "No subtitles"; checkable: true; checked: !vp.subs.some(t => t.selected); onTriggered: mpv.setTrack("sub", 0) }
        Repeater { model: vp.subs
            Act { required property var modelData; checkable: true; checked: modelData.selected; text: (modelData.title || modelData.lang || "Subtitles " + modelData.id) + (modelData.external ? " (file)" : ""); onTriggered: mpv.setTrack("sub", modelData.id) } }
        Act { text: "Add a subtitle file…"; cp: 0xF0415; onTriggered: subPick.open() }
        Sep { visible: vp.sounds.length > 1 }
        Repeater { model: vp.sounds.length > 1 ? vp.sounds : []
            Act { required property var modelData; checkable: true; checked: modelData.selected; text: "Sound: " + (modelData.title || modelData.lang || modelData.id); onTriggered: mpv.setTrack("audio", modelData.id) } }
    }
    Pop { id: more; implicitWidth: 280
        Act { text: (vp.trimming ? "The part as " : "Make an ") + "MP4"; cp: 0xF0FCF; enabled: !job.running; onTriggered: vp.convert("mp4") }
        Act { text: (vp.trimming ? "The part as " : "Make a ") + "WebM"; cp: 0xF0FCF; enabled: !job.running; onTriggered: vp.convert("webm") }
        Act { text: (vp.trimming ? "The part as a " : "Make a ") + "GIF"; cp: 0xF0976; enabled: !job.running; onTriggered: vp.convert("gif") }
        Act { text: "Just the sound (MP3)"; cp: 0xF0387; enabled: !job.running; onTriggered: vp.convert("mp3") }
        Sep {}
        Act { text: "Save this frame"; cp: 0xF0D5D; keys: "Ctrl S"; onTriggered: vp.grab() }
        Act { text: "Add a subtitle file…"; cp: 0xF0A17; onTriggered: subPick.open() }
        Act { text: "Open in another app"; cp: 0xF03CC; onTriggered: { mpv.paused = true; vp.gal.win.openWith([mpv.source]); } }
    }
    FileDialog { id: subPick; currentFolder: "file://" + vp.dir; nameFilters: ["Subtitles (*.srt *.ass *.ssa *.vtt *.sub)", "All files (*)"]; onAccepted: mpv.addSubtitle(Sys.local([selectedFile])[0]) }
}
