import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.parts

// Shown once when the session starts: a hello that suits the hour, then it hands
// over to the strip. Any key or click skips it.  Replay: qs -c reel ipc call ui greet
Scope {
    id: root
    readonly property string name: { let u = Ui.cfg.greetName || Quickshell.env("USER") || "you"; return u.charAt(0).toUpperCase() + u.slice(1); }
    readonly property string stamp: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/reel-greeted"
    readonly property string session: Quickshell.env("NIRI_SOCKET") || "none"
    function words() {
        let h = new Date().getHours();
        if (Anime.text) return h < 5 ? ["まだ起きてるの？", "Still up? Don't forget to sleep, okay?"] : h < 12 ? ["おはよう、", "Good morning! Let's do our best today."] : h < 17 ? ["こんにちは、", "Good afternoon! Did you eat yet?"]
            : h < 21 ? ["こんばんは、", "Good evening! Time for something nice."] : ["おかえり、", "Welcome home! You worked hard today."];
        if (h < 5) return ["Still up,", "The night shift has the best wallpapers."];
        if (h < 12) return ["Good morning,", "Fresh day, empty strip."];
        if (h < 17) return ["Good afternoon,", "Right where you left off. Sort of."];
        if (h < 21) return ["Good evening,", "Dim the lights, open something nice."];
        return ["Hey there,", "Late one? Let's keep it cosy."];
    }
    property var said: words()

    // Only greet once per login, not when the shell restarts
    FileView {
        path: root.stamp
        printErrors: false
        onLoaded: if (text().trim() !== root.session) go()
        onLoadFailed: go()
        function go() { setText(root.session); root.said = root.words(); if (Ui.cfg.greeting) Ui.greeting = true; }
    }
    Connections { target: Ui; function onGreetingChanged() { if (Ui.greeting) root.said = root.words(); } }

    LazyLoader {
        active: Ui.greeting || root.leaving
        PanelWindow {
            id: win
            screen: Quickshell.screens.find(s => s.name === Niri.focusedOutput) || Quickshell.screens[0]
            WlrLayershell.namespace: "reel-greeting"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.leaving ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"

            property real veil: 1      // full cover -> gone
            property real line1: 0
            property real rest: 0
            property real away: 0
            function leave() { if (!root.leaving) { root.leaving = true; intro.stop(); outro.start(); } }
            Component.onCompleted: intro.start()

            Rectangle { anchors.fill: parent; color: Theme.bg; opacity: win.veil }

            Item {
                anchors.fill: parent; focus: true
                Keys.onPressed: win.leave()
                MouseArea { anchors.fill: parent; onClicked: win.leave() }
            }

            Column {
                id: block
                x: parent.width * 0.09
                y: parent.height * 0.36 - win.away * 60
                opacity: 1 - win.away
                spacing: 0
                Txt { text: root.said[0]; font.pixelSize: 54; weight: 420; color: Theme.dim; opacity: win.line1; leftPadding: 6; transform: Translate { y: (1 - win.line1) * 30 } }
                Row {
                    Repeater {
                        model: root.name.length
                        Item {
                            id: letter
                            required property int index
                            width: lt.implicitWidth; height: Anime.pop || Theme.head ? 285 : 230
                            property real t: 0
                            Txt {
                                id: lt
                                text: root.name.charAt(letter.index)
                                font.pixelSize: 190
                                // letters grow from thin to bold as they land
                                weight: 100 + Math.round(Math.min(1, letter.t) * 13) * 50
                                round: 100
                                color: Theme.accent
                                y: (1 - letter.t) * 150
                                opacity: Math.min(1, letter.t * 1.6)
                                renderType: Text.QtRendering
                            }
                            SequentialAnimation {
                                running: true
                                PauseAnimation { duration: 480 + letter.index * 75 }
                                NumberAnimation { target: letter; property: "t"; from: 0; to: 1; duration: 720; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring }
                            }
                        }
                    }
                }
                Txt { text: root.said[1]; font.pixelSize: 24; weight: 450; color: Theme.text; opacity: win.rest; leftPadding: 10; transform: Translate { y: (1 - win.rest) * 20 } }
                Item { width: 1; height: 26 }
                Row {
                    spacing: 10; opacity: win.rest; leftPadding: 8
                    transform: Translate { y: (1 - win.rest) * 34 }
                    component Chip: Rectangle {
                        property int icon: 0
                        property string label: ""
                        width: cr.implicitWidth + 30; height: 42; radius: Theme.r(21); color: Theme.alpha(Theme.card, 0.85)
                        Row { id: cr; anchors.centerIn: parent; spacing: 9
                            Ico { cp: icon; color: Theme.accent; size: 17; anchors.verticalCenter: parent.verticalCenter }
                            Txt { text: label; weight: 600; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter } }
                    }
                    Chip { icon: 0xF00ED; label: Qt.formatDateTime(Ui.now, "dddd, d MMMM") }
                    Chip { visible: Ui.hasBattery; icon: Ui.charging ? 0xF0084 : 0xF0079; label: Ui.percent + "%" }
                    Chip { icon: 0xF030C; label: "Super + H for shortcuts" }
                }
            }

            // anime mode: petals, and she comes to say hi
            Loader { anchors.fill: parent; active: Themes.fx !== "none"; opacity: 1 - win.away; sourceComponent: Fall { } }
            Chibi {
                id: hi
                visible: Anime.chibi; height: win.height * 0.52; mood: win.rest > 0.4 ? "happy" : "open"
                x: win.width * 0.66; y: win.height * 0.32 + (1 - pop) * win.height * 0.75; opacity: 1 - win.away
                property real pop: 0
                rotation: (1 - pop) * 14
                SequentialAnimation { running: Anime.chibi; PauseAnimation { duration: 700 } NumberAnimation { target: hi; property: "pop"; to: 1; duration: 750; easing.type: Easing.OutBack } }
            }

            SequentialAnimation {
                id: intro
                PauseAnimation { duration: 150 }
                ParallelAnimation {
                    NumberAnimation { target: win; property: "veil"; to: 0.55; duration: 1200; easing.type: Easing.OutCubic }
                    NumberAnimation { target: win; property: "line1"; to: 1; duration: 700; easing.type: Easing.OutCubic }
                    SequentialAnimation { PauseAnimation { duration: 1050 } NumberAnimation { target: win; property: "rest"; to: 1; duration: 600; easing.type: Easing.OutCubic } }
                }
                PauseAnimation { duration: 1900 }
                ScriptAction { script: win.leave() }
            }
            ParallelAnimation {
                id: outro
                NumberAnimation { target: win; property: "away"; to: 1; duration: 420; easing.type: Easing.InCubic }
                NumberAnimation { target: win; property: "veil"; to: 0; duration: 520; easing.type: Easing.InOutQuad }
                SequentialAnimation { PauseAnimation { duration: 260 } ScriptAction { script: Ui.greeting = false } }
                onFinished: root.leaving = false
            }
        }
    }
    property bool leaving: false
}
