import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.UPower
import qs
import qs.parts
import qs.panels

// The Settings app: a normal window. Everything applies as you change it.
FloatingWindow {
    id: win
    title: "Reel Settings"
    implicitWidth: 1120; implicitHeight: 836
    minimumSize: Qt.size(860, 560)
    color: Theme.alpha(Theme.surface, Math.min(1, Theme.glass + 0.15))
    onClosed: Ui.settings = false
    readonly property var cfg: Ui.cfg

    readonly property var pages: [
        ["look", "Appearance", 0xF03D8], ["themes", "Themes", 0xF0E0C], ["strip", "Strip", 0xF003B], ["widgets", "Widgets", 0xF072C], ["anime", "Anime mode", 0xF024A], ["windows", "Windows", 0xF0379], ["display", "Display", 0xF00E0],
        ["notes", "Notifications", 0xF009A], ["wifi", "Wi-Fi", 0xF05A9], ["bluetooth", "Bluetooth", 0xF00AF], ["audio", "Sound", 0xF057E],
        ["input", "Touchpad and keys", 0xF030C], ["power", "Battery and sleep", 0xF0079], ["keys", "Shortcuts", 0xF0674], ["pc", "This computer", 0xF0322], ["about", "About", 0xF02D1]]
    // what the search box can find
    readonly property var index: [
        ["Wallpaper", "look"], ["Dark or light", "look"], ["Colour style", "look"], ["Animation speed", "look"], ["Glass opacity", "look"], ["Greeting", "look"], ["Your name", "look"],
        ["Autohide", "strip"], ["Clock format", "strip"], ["Date", "strip"], ["Companion", "strip"], ["Tray icons", "strip"], ["Hide delay", "strip"],
        ["Gaps", "windows"], ["Rounded corners", "windows"], ["Focus ring", "windows"], ["Shadows", "windows"], ["New window width", "windows"], ["Centre focused window", "windows"], ["Focus follows mouse", "windows"],
        ["Scale", "display"], ["Resolution and refresh rate", "display"], ["Brightness", "display"], ["Night light", "display"], ["Lyrics", "widgets"], ["Visualiser", "widgets"], ["Clock face", "widgets"], ["Photo folder", "widgets"], ["System monitor", "widgets"], ["Phone in the strip", "strip"],
        ["Do not disturb", "notes"], ["Notification position", "notes"], ["Notification time", "notes"],
        ["Tap to click", "input"], ["Natural scrolling", "input"], ["Pointer speed", "input"], ["Pointer acceleration", "input"], ["Scroll speed", "input"], ["Ignore touchpad while typing", "input"], ["Mouse speed", "input"], ["Keyboard layout", "input"], ["Key repeat", "input"], ["Num Lock", "input"],
        ["Screen off", "power"], ["Lock after", "power"], ["Sleep after", "power"], ["Dim screen", "power"], ["Power mode", "power"], ["Battery health", "power"], ["Processor, memory, storage", "pc"], ["Ports", "pc"], ["Cherry blossom petals", "anime"], ["Mascot", "anime"], ["Cat ears", "anime"], ["Japanese text", "anime"], ["Miku colours", "anime"], ["Mascot outfit", "anime"], ["Looks", "themes"], ["Colour palettes", "themes"], ["Make a palette", "themes"], ["Accent colour", "themes"], ["Tint the wallpaper", "themes"], ["Heading font", "themes"], ["Shape of corners", "themes"], ["Snow, rain and other effects", "themes"], ["Laptop model", "pc"], ["Firmware", "pc"]]
    readonly property var hits: { let q = find.text.trim().toLowerCase(); return q === "" ? [] : index.filter(i => i[0].toLowerCase().indexOf(q) >= 0).concat(pages.filter(p => p[1].toLowerCase().indexOf(q) >= 0).map(p => [p[1], p[0]])); }
    function pageName(id) { return pages.find(p => p[0] === id)[1]; }
    function pageIcon(id) { return pages.find(p => p[0] === id)[2]; }
    function go(id) { Ui.settingsPage = id; }

    Item {
        anchors.fill: parent; focus: true
        Keys.onEscapePressed: { if (find.text !== "") find.text = ""; else Ui.settings = false; }
        Keys.onPressed: (e) => { if (e.key === Qt.Key_F && (e.modifiers & Qt.ControlModifier)) { find.input.forceActiveFocus(); e.accepted = true; } }

        // --- sidebar
        Rectangle {
            id: side
            width: 262; height: parent.height; color: Theme.alpha(Theme.bg, 0.45)
            Flickable {
                anchors { fill: parent; margins: 14 }
                contentHeight: menu.height; boundsBehavior: Flickable.StopAtBounds; clip: true
            Column {
                id: menu
                width: parent.width
                spacing: 3
                Field { id: find; width: parent.width; implicitHeight: 44; hint: "Find a setting"; onAccepted: if (win.hits.length) { win.go(win.hits[0][1]); text = ""; } }
                Item { width: 1; height: 8 }
                Repeater {
                    model: find.text !== "" ? win.hits.map(h => [h[1], h[0], win.pageIcon(h[1]), win.pageName(h[1])]) : win.pages
                    Rectangle {
                        id: nav
                        required property var modelData
                        readonly property bool on: find.text === "" && Ui.settingsPage === modelData[0]
                        width: side.width - 28; height: 44; radius: Theme.r(on ? 22 : 14)
                        color: on ? Theme.accent : na.containsMouse ? Theme.card : "transparent"
                        Behavior on radius { NumberAnimation { duration: 280; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                        Ico { id: ni; x: 14; width: 22; height: parent.height; cp: nav.modelData[2]; color: nav.on ? Theme.inkAccent : Theme.accent }
                        Txt { anchors { left: ni.right; leftMargin: 14; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: nav.modelData[1]; weight: nav.on ? 680 : 520; color: nav.on ? Theme.inkAccent : Theme.text }
                        MouseArea { id: na; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.go(nav.modelData[0]); find.text = ""; } }
                    }
                }
                Txt { visible: find.text !== "" && win.hits.length === 0; text: "Nothing by that name"; color: Theme.faint; leftPadding: 16; topPadding: 10 }
            }
            }
        }

        // --- page
        Item {
            anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom; margins: 28; topMargin: 22; bottomMargin: 0 }
            readonly property bool live: ["wifi", "bluetooth", "audio"].indexOf(Ui.settingsPage) >= 0
            id: body
            Deco { anchors { right: parent.right; top: parent.top; rightMargin: -28; topMargin: -22 } }
            Txt { id: head; visible: !body.live; text: win.pageName(Ui.settingsPage); font.pixelSize: 32; weight: 740; round: 100 }
            Txt { visible: !body.live && Anime.text; anchors { left: head.right; leftMargin: 14; baseline: head.baseline } text: Anime.pages[Ui.settingsPage] || ""; font.pixelSize: 17; round: 100; color: Theme.accent; opacity: 0.85 }
            // Wi-Fi, Bluetooth and Sound are the quick settings pages, with more room
            Loader {
                anchors { fill: parent; bottomMargin: 20 }
                active: body.live
                sourceComponent: Control { embedded: true; page: Ui.settingsPage }
            }
            Flickable {
                id: fl
                visible: !body.live
                anchors { fill: parent; topMargin: 58 }
                contentHeight: page.height + 30; clip: true; boundsBehavior: Flickable.StopAtBounds
                Loader {
                    id: page
                    width: fl.width
                    sourceComponent: ({ look: look, strip: strip, widgets: widgets, themes: themes, anime: anime, windows: windows, display: display, notes: notes, input: inputs, power: power, keys: keys, pc: pc, about: about })[Ui.settingsPage] || null
                    onLoaded: { fl.contentY = 0; arrive.restart(); }
                    NumberAnimation { id: arrive; target: page; property: "y"; from: 24; to: 0; duration: Math.max(1, 320 * Theme.speed); easing.type: Easing.OutCubic }
                }
            }
            Rectangle {
                visible: Ui.applyError !== ""
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 16 }
                height: 48; radius: Theme.r(16); color: Theme.bad
                Txt { anchors { fill: parent; margins: 14 } text: "niri didn't accept that, so nothing changed"; color: Theme.inkBad; weight: 650 }
            }
        }
    }

    component Page: Column { width: parent ? parent.width : 0; spacing: 20 }

    Component {
        id: look
        Page {
            Section {
                title: "Wallpaper"
                Item {
                    width: parent.width; height: 190
                    Rounded { x: 14; y: 6; width: 284; height: 178; source: Ui.fileUrl(Theme.picture); decode: 600 }
                    Column {
                        x: 324; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                        Txt { text: Themes.current ? "Colours come from " + Themes.current.name : "Colours follow your wallpaper"; font.pixelSize: 17; weight: 650 }
                        Row { spacing: 8
                            Repeater { model: [Theme.accent, Theme.accentSoft, Theme.warm, Theme.cardHi, Theme.text]; Rectangle { required property var modelData; width: 34; height: 34; radius: Theme.r(17); color: modelData } } }
                        Btn { icon: 0xF02E9; label: "Choose wallpaper"; on: true; onClicked: Ui.open("wallpaper") }
                        Btn { icon: 0xF0E0C; label: "Browse themes"; color: Theme.cardHi; onClicked: Ui.settingsPage = "themes" }
                    }
                }
            }
            Section {
                title: "Colour"
                Opt { name: "Mode"; enabled: win.cfg.theme === ""; opacity: enabled ? 1 : 0.4; info: enabled ? "" : "Set by your theme"; Seg { options: [["dark", "Dark"], ["light", "Light"]]; value: win.cfg.mode; onPicked: (v) => { win.cfg.mode = v; Ui.recolour(); } } }
                Opt { name: "Colour style"; info: win.cfg.theme === "" ? "How strongly the wallpaper tints things" : "Only used when colours follow the wallpaper"; enabled: win.cfg.theme === ""; opacity: enabled ? 1 : 0.4
                    Seg { options: [["scheme-neutral", "Muted"], ["scheme-tonal-spot", "Soft"], ["scheme-vibrant", "Vivid"], ["scheme-expressive", "Playful"], ["scheme-monochrome", "Mono"]]; value: win.cfg.scheme; onPicked: (v) => { win.cfg.scheme = v; Ui.recolour(); } } }
                Opt { name: "Glass opacity"; info: "Lower shows more wallpaper through the strip and panels"; Range { from: 0.3; to: 1; step: 0.02; value: win.cfg.glass; show: v => Math.round(v * 100) + "%"; onMoved: (v) => win.cfg.glass = v } }
            }
            Section {
                title: "Motion"
                Opt { name: "Animation speed"; Seg { options: [[1.4, "Relaxed"], [1, "Normal"], [0.65, "Snappy"], [0, "Off"]]; value: win.cfg.motion; onPicked: (v) => win.cfg.motion = v } }
            }
            Section {
                title: "Greeting"
                Opt { name: "Say hello at login"; Toggle { on: win.cfg.greeting; onToggled: (v) => win.cfg.greeting = v } }
                Opt { name: "Your name"; info: "Leave empty to use your username"
                    Field { width: 230; implicitHeight: 40; color: Theme.cardHi; icon: 0xF0004; hint: Quickshell.env("USER") || ""; Component.onCompleted: text = win.cfg.greetName; input.onEditingFinished: win.cfg.greetName = text.trim().slice(0, 14) }
                    Btn { icon: 0xF040A; color: Theme.cardHi; onClicked: { Ui.greeting = false; Ui.greeting = true; } } }
            }
        }
    }
    Component {
        id: strip
        Page {
            Section {
                title: "Behaviour"
                Opt { name: "Hide automatically"; info: "Windows use the whole screen. Touch the bottom edge to bring the strip back."; Toggle { on: win.cfg.autohide; onToggled: (v) => win.cfg.autohide = v } }
                Opt { name: "Stay on empty workspaces"; info: "Keeps the strip visible while nothing is open"; enabled: win.cfg.autohide; opacity: enabled ? 1 : 0.4; Toggle { on: win.cfg.showEmpty; onToggled: (v) => win.cfg.showEmpty = v } }
                Opt { name: "Hide delay"; enabled: win.cfg.autohide; opacity: enabled ? 1 : 0.4; Range { from: 0; to: 2000; step: 50; value: win.cfg.hideDelay; show: v => (v / 1000).toFixed(2) + " s"; onMoved: (v) => win.cfg.hideDelay = v } }
            }
            Section {
                title: "What it shows"
                Opt { name: "Clock"; Seg { options: [[true, "24 hour"], [false, "12 hour"]]; value: win.cfg.clock24; onPicked: (v) => win.cfg.clock24 = v } }
                Opt { name: "Date"; Toggle { on: win.cfg.showDate; onToggled: (v) => win.cfg.showDate = v } }
                Opt { name: "Phone"; info: "Shown while it is nearby"; Toggle { on: win.cfg.showPhone; onToggled: (v) => win.cfg.showPhone = v } }
                Opt { name: "Visualiser"; info: "Bars behind the strip while music plays"; Toggle { on: win.cfg.musicDock; onToggled: (v) => win.cfg.musicDock = v } }
                Opt { name: "Companion"; info: "The little one who follows your windows around"; Toggle { on: win.cfg.buddy; onToggled: (v) => win.cfg.buddy = v } }
                Opt { name: "Hide needless tray icons"; info: "Wi-Fi and Bluetooth, plus apps with nothing to report"; Toggle { on: win.cfg.tidyTray; onToggled: (v) => win.cfg.tidyTray = v } }
            }
        }
    }
    Component {
        id: widgets
        Page {
            id: wp
            Item { width: parent.width; height: 40
                Txt { anchors.verticalCenter: parent.verticalCenter; leftPadding: 6; text: "Drag them around your desktop. Right-click one to come back here."; color: Theme.dim }
                Btn { anchors.right: parent.right; label: "Reset positions"; onClicked: Ui.tidyWidgets() } }
            Grid {
                id: wg
                width: parent.width; columns: width > 1050 ? 3 : 2; spacing: 14
                Repeater {
                    model: Ui.widgetKinds.filter(k => !k[7] || Anime.on)
                    Rectangle {
                        id: wc
                        required property var modelData
                        readonly property var c: Ui.widget(modelData[0])
                        width: (wg.width - (wg.columns - 1) * 14) / wg.columns; height: 268; radius: Theme.r(26); clip: true
                        color: c.on ? Theme.alpha(Theme.accentSoft, 0.25) : Theme.card
                        border.width: c.on ? 2 : 0; border.color: Theme.accent
                        Behavior on color { ColorAnimation { duration: Theme.normal } }
                        // the real widget, small
                        Item {
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 } height: 158; clip: true
                            Loader {
                                id: pv
                                anchors.centerIn: parent; enabled: false
                                source: "widgets/" + wc.modelData[0] + ".qml"
                                scale: item ? Math.min(1, 158 / item.implicitHeight, (wc.width - 28) / item.implicitWidth) : 1
                                onLoaded: if (item.preview !== undefined) item.preview = true
                            }
                        }
                        MouseArea { width: parent.width; height: 176; cursorShape: Qt.PointingHandCursor; onClicked: Ui.setWidget(wc.modelData[0], { on: !wc.c.on }) }
                        Column { anchors { left: parent.left; leftMargin: 18; right: tg.left; rightMargin: 8; bottom: parent.bottom; bottomMargin: 50 }
                            Txt { width: parent.width; text: wc.modelData[1]; font.pixelSize: 16; weight: 680 } }
                        Txt { anchors { left: parent.left; leftMargin: 18; bottom: parent.bottom; bottomMargin: 20 } width: parent.width - 170; text: wc.modelData[3]; font.pixelSize: 12; color: Theme.dim; wrapMode: Text.Wrap; maximumLineCount: 2 }
                        Toggle { id: tg; anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 50 } on: wc.c.on; onToggled: (v) => Ui.setWidget(wc.modelData[0], { on: v }) }
                        Row { anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 12 } spacing: 4; opacity: wc.c.on ? 1 : 0.35
                            Repeater { model: [[0.75, "S"], [1, "M"], [1.35, "L"]]
                                Rectangle { required property var modelData; readonly property bool me: Math.abs(wc.c.s - modelData[0]) < 0.01; width: 30; height: 28; radius: Theme.r(me ? 14 : 9); color: me ? Theme.accent : Theme.cardHi
                                    Txt { anchors.centerIn: parent; text: parent.modelData[1]; font.pixelSize: 12; weight: 700; color: parent.me ? Theme.inkAccent : Theme.text }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Ui.setWidget(wc.modelData[0], { s: parent.modelData[0] }) } } } }
                    }
                }
            }
            Section {
                title: "Clock and photo"
                Opt { name: "Clock face"; Seg { options: [["cookie", "Hands"], ["digits", "Digits"], ["big", "Big, no shape"]]; value: win.cfg.clockFace; onPicked: (v) => win.cfg.clockFace = v } }
                Opt { name: "Photo shape"; Seg { options: [["flower", "Flower"], ["clover", "Clover"], ["cookie", "Cookie"], ["round", "Round"]]; value: win.cfg.photoShape; onPicked: (v) => win.cfg.photoShape = v } }
                Opt { name: "New photo every"; Range { from: 1; to: 120; step: 1; value: win.cfg.photoEvery; show: v => v + " min"; onMoved: (v) => win.cfg.photoEvery = v } }
                Opt { name: "Photo folder"; info: win.cfg.photoDir || "Your wallpapers"
                    Btn { label: "Choose"; color: Theme.cardHi; onClicked: folder.running = true }
                    Btn { icon: 0xF0156; color: Theme.cardHi; visible: win.cfg.photoDir !== ""; onClicked: win.cfg.photoDir = "" }
                    Process { id: folder; command: ["zenity", "--file-selection", "--directory", "--title=Photos for the widget"]; stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") win.cfg.photoDir = text.trim() } } }
            }
            Section {
                title: "Lyrics"
                Opt { name: "Find lyrics"; info: "Looks songs up on lrclib.net by title and artist, only while lyrics are on screen"; Toggle { on: win.cfg.lyrics; onToggled: (v) => win.cfg.lyrics = v } }
                Opt { name: "Timing"; info: "Move right if lyrics come late"; enabled: win.cfg.lyrics; opacity: enabled ? 1 : 0.4; Range { from: -3; to: 3; step: 0.1; value: win.cfg.lyricsShift; show: v => (v > 0 ? "+" : "") + v.toFixed(1) + " s"; onMoved: (v) => win.cfg.lyricsShift = v } }
            }
        }
    }
    Component {
        id: windows
        Page {
            Section {
                title: "Look"
                Opt { name: "Gaps"; info: "Space around windows"; Range { from: 0; to: 40; step: 1; value: win.cfg.gaps; show: v => v + " px"; onMoved: (v) => win.cfg.gaps = v } }
                Opt { name: "Rounded corners"; Range { from: 0; to: 32; step: 1; value: win.cfg.corner; show: v => v + " px"; onMoved: (v) => win.cfg.corner = v } }
                Opt { name: "Focus ring"; info: "Outline around the window you're using"; Range { from: 0; to: 8; step: 1; value: win.cfg.ring; show: v => v === 0 ? "Off" : v + " px"; onMoved: (v) => win.cfg.ring = v } }
                Opt { name: "Shadows"; Toggle { on: win.cfg.shadows; onToggled: (v) => win.cfg.shadows = v } }
            }
            Section {
                title: "Behaviour"
                Opt { name: "New window width"; Seg { options: [[0.33333, "⅓"], [0.5, "½"], [0.66667, "⅔"], [1, "Full"]]; value: win.cfg.colWidth; onPicked: (v) => win.cfg.colWidth = v } }
                Opt { name: "Centre the focused window"; Seg { options: [["never", "Never"], ["on-overflow", "If it doesn't fit"], ["always", "Always"]]; value: win.cfg.center; onPicked: (v) => win.cfg.center = v } }
                Opt { name: "Focus follows mouse"; Toggle { on: win.cfg.followMouse; onToggled: (v) => win.cfg.followMouse = v } }
            }
        }
    }
    Component {
        id: display
        Page {
            id: dp
            property var outs: []
            property var undo: null          // what to go back to unless you keep the change
            property int left_: 0
            Component.onCompleted: { get.running = true; Ui.readBrightness(false); }
            Component.onDestruction: if (undo) revert()
            Process { id: get; command: ["niri", "msg", "-j", "outputs"]; stdout: StdioCollector { onStreamFinished: { try { dp.outs = Object.values(JSON.parse(text)); } catch (e) {} } } }
            function mode(m) { return m.width + "x" + m.height + "@" + (m.refresh_rate / 1000).toFixed(3); }
            function tryIt(o, kind, val) {
                if (undo) return;
                undo = { name: o.name, kind: kind, old: kind === "scale" ? String(o.logical.scale) : mode(o.modes[o.current_mode]), val: val };
                Quickshell.execDetached(["niri", "msg", "output", o.name, kind, String(val)]);
                left_ = 12; again.restart();
            }
            function keep() {
                let all = JSON.parse(JSON.stringify(win.cfg.outputs)); let u = undo;
                all[u.name] = all[u.name] || {}; all[u.name][u.kind] = u.val;
                undo = null; win.cfg.outputs = all; again.restart();
            }
            function revert() { Quickshell.execDetached(["niri", "msg", "output", undo.name, undo.kind, undo.old]); undo = null; again.restart(); }
            Timer { id: again; interval: 500; onTriggered: get.running = true }
            Timer { running: dp.undo !== null; interval: 1000; repeat: true; onTriggered: if (--dp.left_ <= 0) dp.revert() }
            Rectangle {
                visible: dp.undo !== null; width: parent.width; height: 68; radius: Theme.r(22); color: Theme.accentSoft
                Txt { x: 20; anchors.verticalCenter: parent.verticalCenter; text: "Keep this? Going back in " + dp.left_ + " s"; font.pixelSize: 16; weight: 650; color: Theme.inkSoft }
                Row { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } spacing: 8
                    Btn { label: "Go back"; onClicked: dp.revert() } Btn { label: "Keep"; on: true; onClicked: dp.keep() } }
            }
            Section { title: "Brightness"; Item { width: parent.width; height: 56; Slide { x: 14; y: 6; width: parent.width - 28; icon: 0xF00E0; value: Ui.brightness; onMoved: (v) => Ui.setBrightness(v) } } }
            Section {
                title: "Night light"
                Opt { name: "Warmer colours"; info: Night.available ? "Easier on the eyes at night" : "This screen doesn't allow it"; Seg { options: [["off", "Off"], ["auto", "On a schedule"], ["on", "Always"]]; value: win.cfg.night; onPicked: (v) => { Night.flip = false; win.cfg.night = v; } } }
                Opt { name: "Warmth"; info: "Lower is warmer"; Range { from: 2000; to: 6000; step: 100; value: win.cfg.nightTemp; show: v => v + " K"; onMoved: (v) => win.cfg.nightTemp = v } }
                Opt { name: "Starts at"; enabled: win.cfg.night === "auto"; opacity: enabled ? 1 : 0.4; Range { from: 960; to: 1425; step: 15; value: win.cfg.nightFrom; show: v => Night.hhmm(v); onMoved: (v) => win.cfg.nightFrom = v } }
                Opt { name: "Ends at"; enabled: win.cfg.night === "auto"; opacity: enabled ? 1 : 0.4; Range { from: 240; to: 720; step: 15; value: win.cfg.nightTo; show: v => Night.hhmm(v); onMoved: (v) => win.cfg.nightTo = v } }
            }
            Repeater {
                model: dp.outs.filter(o => o.logical)
                Section {
                    id: os
                    required property var modelData
                    title: modelData.name === "eDP-1" ? "Built-in screen" : modelData.make + " " + modelData.model
                    Opt { name: "Scale"; info: "Bigger makes everything larger"; Seg { options: [1, 1.25, 1.5, 1.75, 2].map(s => [s, Math.round(s * 100) + "%"]); value: os.modelData.logical.scale; onPicked: (v) => dp.tryIt(os.modelData, "scale", v) } }
                    Repeater {
                        model: os.modelData.modes.slice(0, 12)
                        Opt {
                            required property var modelData
                            required property int index
                            readonly property bool on: os.modelData.current_mode === index
                            name: modelData.width + " × " + modelData.height; info: Math.round(modelData.refresh_rate / 1000) + " Hz" + (modelData.is_preferred ? ", recommended" : "")
                            Btn { label: parent.parent.on ? "In use" : "Use"; on: parent.parent.on; color: on ? Theme.accent : Theme.cardHi; implicitHeight: 36; onClicked: if (!on) dp.tryIt(os.modelData, "mode", dp.mode(modelData)) }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: notes
        Page {
            Section {
                Opt { name: "Do not disturb"; info: "Keeps them in the list without popping up. Critical ones still appear."; Toggle { on: win.cfg.dnd; onToggled: (v) => win.cfg.dnd = v } }
                Opt { name: "Position"; Seg { options: [[true, "Top left"], [false, "Top right"]]; value: win.cfg.toastLeft; onPicked: (v) => win.cfg.toastLeft = v } }
                Opt { name: "Stay for"; Range { from: 2; to: 20; step: 1; value: win.cfg.toastSecs; show: v => v + " s"; onMoved: (v) => win.cfg.toastSecs = v } }
                Opt { name: "Try it"; Btn { label: "Send a test"; color: Theme.cardHi; onClicked: Quickshell.execDetached(["notify-send", "-a", "Reel", "Hello there", "This is what notifications look like"]) } }
            }
        }
    }
    Component {
        id: inputs
        Page {
            Section {
                title: "Touchpad"
                Opt { name: "Tap to click"; Toggle { on: win.cfg.tap; onToggled: (v) => win.cfg.tap = v } }
                Opt { name: "Natural scrolling"; info: "Content follows your fingers"; Toggle { on: win.cfg.natural; onToggled: (v) => win.cfg.natural = v } }
                Opt { name: "Ignore while typing"; Toggle { on: win.cfg.dwt; onToggled: (v) => win.cfg.dwt = v } }
                Opt { name: "Pointer speed"; Range { from: -1; to: 1; step: 0.05; value: win.cfg.padSpeed; show: v => v.toFixed(2); onMoved: (v) => win.cfg.padSpeed = v } }
                Opt { name: "Pointer acceleration"; info: "Faster swipes travel further"; Toggle { on: !win.cfg.padFlat; onToggled: (v) => win.cfg.padFlat = !v } }
                Opt { name: "Scroll speed"; Range { from: 0.2; to: 3; step: 0.1; value: win.cfg.padScroll; show: v => v.toFixed(1) + "×"; onMoved: (v) => win.cfg.padScroll = v } }
            }
            Section {
                title: "Mouse"
                Opt { name: "Pointer speed"; Range { from: -1; to: 1; step: 0.05; value: win.cfg.mouseSpeed; show: v => v.toFixed(2); onMoved: (v) => win.cfg.mouseSpeed = v } }
                Opt { name: "Pointer acceleration"; Toggle { on: !win.cfg.mouseFlat; onToggled: (v) => win.cfg.mouseFlat = !v } }
            }
            Section {
                title: "Keyboard"
                Opt { name: "Layout"; info: "Codes separated by commas, like us,in"; Field { width: 200; implicitHeight: 40; color: Theme.cardHi; icon: 0xF030C; Component.onCompleted: text = win.cfg.kbLayout; input.onEditingFinished: { let t = text.trim().toLowerCase(); if (/^[a-z,]+$/.test(t)) win.cfg.kbLayout = t; else text = win.cfg.kbLayout; } } }
                Opt { name: "Repeat after"; Range { from: 150; to: 1000; step: 10; value: win.cfg.repeatDelay; show: v => v + " ms"; onMoved: (v) => win.cfg.repeatDelay = v } }
                Opt { name: "Repeat speed"; Range { from: 5; to: 80; step: 1; value: win.cfg.repeatRate; show: v => v + "/s"; onMoved: (v) => win.cfg.repeatRate = v } }
                Opt { name: "Num Lock on at login"; Toggle { on: win.cfg.numlock; onToggled: (v) => win.cfg.numlock = v } }
            }
        }
    }
    Component {
        id: power
        Page {
            component Wait: Range { from: 0; to: 3600; step: 30; show: v => v === 0 ? "Never" : v < 60 ? v + " s" : (v / 60).toFixed(v % 60 ? 1 : 0) + " min" }
            Section {
                title: "Battery"
                visible: Ui.hasBattery
                Opt { name: Ui.percent + "%"; info: Ui.charging ? "Charging" : "On battery"; Txt { height: 36; color: Theme.dim; text: Ui.wattText; Timer { running: true; interval: 2000; repeat: true; triggeredOnStart: true; onTriggered: Ui.readWatts() } } }
                Repeater { model: UPower.devices.values.filter(d => d.isLaptopBattery && d.healthSupported)
                    Opt { required property var modelData; name: "Battery health"; info: "How much it holds compared to new"; Txt { height: 36; weight: 650; text: Math.round(modelData.healthPercentage) + "%" } } }
            }
            Section {
                title: "Power mode"
                Opt { name: "Mode"; Seg { options: [[PowerProfile.PowerSaver, "Saver"], [PowerProfile.Balanced, "Balanced"]].concat(PowerProfiles.hasPerformanceProfile ? [[PowerProfile.Performance, "Performance"]] : []); value: PowerProfiles.profile; onPicked: (v) => PowerProfiles.profile = v } }
            }
            Section {
                title: "When you step away"
                Opt { name: "Dim the screen"; Wait { value: win.cfg.idleDim; onMoved: (v) => win.cfg.idleDim = v } }
                Opt { name: "Lock"; Wait { value: win.cfg.idleLock; onMoved: (v) => win.cfg.idleLock = v } }
                Opt { name: "Turn the screen off"; Wait { value: win.cfg.idleOff; onMoved: (v) => win.cfg.idleOff = v } }
                Opt { name: "Sleep"; Wait { value: win.cfg.idleSleep; onMoved: (v) => win.cfg.idleSleep = v } }
                Opt { name: "Stay awake for now"; info: "Pauses all of these until you turn it off or log out"; Toggle { on: Ui.caffeine; onToggled: (v) => Ui.caffeine = v } }
            }
        }
    }
    Component {
        id: keys
        Page {
            Repeater {
                model: Keymap.groups
                Section {
                    required property var modelData
                    title: modelData[0]
                    Repeater { model: modelData[1]
                        Item { required property var modelData; width: parent.width; height: 44
                            Txt { x: 20; height: parent.height; text: modelData[1]; font.pixelSize: 15 }
                            Rectangle { anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } width: k.implicitWidth + 22; height: 30; radius: Theme.r(10); color: Theme.cardHi; Txt { id: k; anchors.centerIn: parent; text: "Super + " + modelData[0]; weight: 650; font.pixelSize: 13 } } } }
                }
            }
            Section { Opt { name: "Change a shortcut"; info: "They live in a text file. niri picks up changes as soon as you save."; Btn { label: "Open file"; color: Theme.cardHi; onClicked: Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.config/niri/binds.kdl"]) } } }
        }
    }
    Component { id: themes; ThemesPage {} }
    Component { id: pc; Computer {} }
    Component {
        id: anime
        Page {
            ClippingRectangle {
                width: parent.width; height: 268; radius: Theme.r(32); color: Theme.card
                Deco { visible: true; width: parent.width; height: parent.height }
                Fall { anchors.fill: parent; kind: win.cfg.animeColour === "miku" ? "notes" : "petals"; running: Anime.petals; amount: 12 }
                Chibi { id: star; height: 236; x: parent.width - width - 44; y: 24; mood: Anime.on ? "happy" : "shut"
                    SequentialAnimation on rotation { running: Anime.on; loops: 3; NumberAnimation { to: 5; duration: 260; easing.type: Easing.InOutSine } NumberAnimation { to: -5; duration: 260; easing.type: Easing.InOutSine } onStopped: star.rotation = 0 } }
                Column { x: 32; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                    Txt { text: Anime.on ? "よろしくね！" : "ねえ、起こして？"; font.family: Anime.font; font.pixelSize: 34; color: Theme.accent }
                    Txt { text: Anime.on ? "Everything's cuter now" : "Psst, wake me up?"; font.pixelSize: 16; color: Theme.dim }
                    Item { width: 1; height: 6 }
                    Row { spacing: 14; Toggle { on: Anime.on; onToggled: (v) => Anime.set(v) } Txt { height: 32; text: "Anime mode"; font.pixelSize: 17; weight: 680 } } }
            }
            Section {
                enabled: Anime.on; opacity: Anime.on ? 1 : 0.4
                title: "Colours"
                Opt { name: "Palette"; info: "Changes the whole desktop"; Seg { options: [["sakura", "Sakura"], ["miku", "Miku"], ["yume", "Dreamy"], ["wall", "Your theme"]]; value: win.cfg.animeColour; onPicked: (v) => Anime.setColour(v) } }
            }
            Section {
                enabled: Anime.on; opacity: Anime.on ? 1 : 0.4
                title: "Wardrobe"
                Opt { name: "Outfit"; info: win.cfg.animeOutfit === "match" ? "Goes with the palette" : win.cfg.animeOutfit === "daily" ? "A new one every day" : "Always this one"
                    Seg { options: [["match", "Match palette"], ["daily", "Change daily"]]; value: win.cfg.animeOutfit; onPicked: (v) => win.cfg.animeOutfit = v } }
                Item {
                    width: parent.width; height: rack.implicitHeight + 24
                    Grid {
                        id: rack
                        x: 14; y: 6; columns: 6; spacing: 10
                        readonly property real cell: (parent.width - 28 - 50) / 6
                        Repeater {
                            model: Anime.outfits
                            Rectangle {
                                id: hanger
                                required property var modelData
                                readonly property bool worn: Anime.outfit === modelData[0]
                                width: rack.cell; height: 146; radius: Theme.r(22)
                                color: worn ? Theme.accentSoft : over.containsMouse ? Theme.cardHi : Theme.card
                                border.width: worn ? 2 : 0; border.color: Theme.accent
                                Behavior on color { ColorAnimation { duration: 140 } }
                                Chibi { outfit: hanger.modelData[0]; height: 100; y: over.containsMouse ? 6 : 12; anchors.horizontalCenter: parent.horizontalCenter; mood: over.containsMouse ? "happy" : "open"; Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutBack } } }
                                Txt { text: hanger.modelData[1]; font.pixelSize: 12; weight: 640; color: hanger.worn ? Theme.inkSoft : Theme.text; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 } }
                                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.cfg.animeOutfit = hanger.modelData[0] }
                            }
                        }
                    }
                }
            }
            Section {
                enabled: Anime.on; opacity: Anime.on ? 1 : 0.4
                title: "What's included"
                Opt { name: "Falling petals"; info: "Music notes in Miku colours. They stop when windows cover the desktop."; Toggle { on: win.cfg.animePetals; onToggled: (v) => win.cfg.animePetals = v } }
                Opt { name: "Mascot"; info: "She replaces the companion on the strip. Click her for a chat."; Toggle { on: win.cfg.animeChibi; onToggled: (v) => win.cfg.animeChibi = v } }
                Opt { name: "Cat ears"; info: "On the strip. They twitch."; Toggle { on: win.cfg.animeEars; onToggled: (v) => win.cfg.animeEars = v } }
                Opt { name: "Japanese text"; info: "Greetings, dates, workspaces and little touches"; Toggle { on: win.cfg.animeText; onToggled: (v) => win.cfg.animeText = v } }
                Opt { name: "Pop headings"; info: "A chunky manga font for titles and clocks"; Toggle { on: win.cfg.animeFont; onToggled: (v) => win.cfg.animeFont = v } }
            }
        }
    }
    Component {
        id: about
        Page {
            id: ab
            property var facts: []
            Process { running: true; command: ["sh", "-c", "niri --version | cut -d' ' -f1-2; qs --version | head -1 | cut -d' ' -f1-2; . /etc/os-release; echo $PRETTY_NAME; uname -r"]; stdout: StdioCollector { onStreamFinished: ab.facts = text.trim().split("\n") } }
            Section {
                Opt { name: "Reel"; info: "Your own desktop shell"; Btn { icon: 0xF0450; label: "Restart"; color: Theme.cardHi; onClicked: Quickshell.execDetached([Quickshell.shellPath("scripts/restart.sh")]) } }
                Repeater { model: [["Compositor", 0], ["Toolkit", 1], ["System", 2], ["Kernel", 3]]; Opt { required property var modelData; name: modelData[0]; Txt { height: 36; color: Theme.dim; text: ab.facts[modelData[1]] || "" } } }
                Opt { name: "Shell files"; info: "~/.config/quickshell/reel"; Btn { label: "Open folder"; color: Theme.cardHi; onClicked: Quickshell.execDetached(["xdg-open", Quickshell.shellDir]) } }
            }
        }
    }
}
