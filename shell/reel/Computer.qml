import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import qs.parts

// Settings > This computer
Column {
    id: root
    width: parent ? parent.width : 0
    spacing: 20
    property var d: ({})
    property var pic: ({ path: "", screen: null, source: "" })
    property bool looking: true
    readonly property bool own: Ui.cfg.pcPicture !== ""
    readonly property var outp: Object.values(outs)[0] || null
    property var outs: ({})
    function gb(v) { return v >= 1000 ? (v / 1000).toFixed(1) + " TB" : Math.round(v) + " GB"; }
    function long_(s) {
        let day = Math.floor(s / 86400), hr = Math.floor(s % 86400 / 3600), mn = Math.floor(s % 3600 / 60), w = (n, t) => n + " " + t + (n === 1 ? "" : "s");
        return day > 0 ? w(day, "day") + (hr ? ", " + w(hr, "hour") : "") : hr > 0 ? w(hr, "hour") + (mn ? ", " + w(mn, "minute") : "") : w(mn, "minute");
    }
    readonly property string screenText: outp && outp.modes ? outp.modes[outp.current_mode].width + " × " + outp.modes[outp.current_mode].height : ""
    readonly property string hz: outp && outp.modes ? Math.round(outp.modes[outp.current_mode].refresh_rate / 1000) + " Hz" : ""
    readonly property real inch: d.inch || (outp && outp.physical_size ? Math.sqrt(Math.pow(outp.physical_size[0], 2) + Math.pow(outp.physical_size[1], 2)) / 25.4 : 0)
    function details() {
        return [d.maker + " " + d.name + (d.sku ? " (" + d.sku + ")" : ""), "Processor: " + d.cpu + ", " + d.cores + " cores, " + d.threads + " threads", "Graphics: " + d.gpu, "Memory: " + Stats.d.total.toFixed(1) + " GB",
            "Storage: " + d.disk + ", " + gb(d.dtotal), "Screen: " + inch.toFixed(1) + " inch, " + screenText + ", " + hz, "Wi-Fi: " + d.wifi, "Firmware: " + d.bios, "System: " + d.os + ", kernel " + d.kernel].join("\n");
    }

    Component.onCompleted: { Stats.watchers++; wake.start(); }
    Component.onDestruction: Stats.watchers--
    Process { running: true; command: [Quickshell.shellPath("scripts/machine.py"), "info"]; stdout: StdioCollector { onStreamFinished: { try { root.d = JSON.parse(text); } catch (e) {} } } }
    Process { running: true; command: ["niri", "msg", "-j", "outputs"]; stdout: StdioCollector { onStreamFinished: { try { root.outs = JSON.parse(text); } catch (e) {} } } }
    Process {
        id: finder; running: true
        command: [Quickshell.shellPath("scripts/machine.py"), "picture"]
        stdout: StdioCollector { onStreamFinished: { root.looking = false; try { root.pic = JSON.parse(text); } catch (e) {} } }
    }
    Process { id: chooser; command: ["zenity", "--file-selection", "--title=Picture of this computer", "--file-filter=Pictures | *.png *.webp *.jpg *.jpeg"]; stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") Ui.cfg.pcPicture = text.trim() } }
    Timer { id: wake; interval: 450; onTriggered: lap.awake = true }

    // --- hero
    ClippingRectangle {
        id: hero
        width: parent.width; height: 400; radius: Theme.r(32); color: Theme.card
        HoverHandler { id: hh }
        // -1 to 1 from the middle, follows the mouse
        property real mx: hh.hovered ? hh.point.position.x / width * 2 - 1 : 0
        property real my: hh.hovered ? hh.point.position.y / height * 2 - 1 : 0
        Behavior on mx { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
        Behavior on my { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
        Blob { x: parent.width - 470 - hero.mx * 12; y: -46 - hero.my * 8; width: 480; height: 480; lobes: 10; depth: 0.05; turn: hero.mx * 9; color: Theme.accentSoft }
        Blob { x: parent.width - 118 - hero.mx * 20; y: 22 - hero.my * 14; width: 74; height: 74; lobes: 6; depth: 0.09; turn: -hero.mx * 24; color: Theme.warm }
        Item {
            id: stand
            width: Math.min(408, hero.width * 0.51); height: lap.height
            x: hero.width - width - 28 + hero.mx * 9
            y: (hero.height - height) / 2 - 2 + hero.my * 6 + lift
            property real lift: 46
            opacity: 0
            Component.onCompleted: { lift = 0; opacity = 1; }
            Behavior on lift { NumberAnimation { duration: Math.max(1, 700 * Theme.speed); easing.type: Easing.OutBack } }
            Behavior on opacity { NumberAnimation { duration: 350 } }
            RectangularShadow { x: parent.width * 0.06; y: parent.height * 0.9; width: parent.width * 0.88; height: parent.height * 0.07; radius: Theme.r(height / 2); blur: 34; spread: 4; color: "#90000000" }
            Laptop { id: lap; width: parent.width; height: implicitHeight; path: root.own ? Ui.cfg.pcPicture : root.pic.path; hole: root.own ? null : root.pic.screen }
        }
        Column {
            x: 32; width: hero.width - stand.width - 92; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Txt { text: root.d.maker || ""; font.pixelSize: 16; weight: 650; color: Theme.accent }
            Txt { width: parent.width; text: (root.d.name || "").replace(/-/g, "\u2011"); font.pixelSize: 36; weight: 780; round: 100; wrapMode: Text.Wrap; maximumLineCount: 3; lineHeight: 0.95 }
            Txt { width: parent.width; text: root.d.host ? "Goes by " + root.d.host : ""; color: Theme.dim }
            Item { width: 1; height: 8 }
            Txt { width: parent.width; visible: root.d.up > 0; text: "Awake for " + root.long_(root.d.up || 0); wrapMode: Text.Wrap }
            Txt { width: parent.width; visible: root.d.born > 0; text: "Running " + (root.d.os || "").replace(" Linux", "") + " since " + Qt.formatDate(new Date((root.d.born || 0) * 1000), "d MMMM yyyy"); wrapMode: Text.Wrap; color: Theme.dim }
        }
    }

    // --- what the maker says about it
    Grid {
        id: fg
        visible: (root.d.facts || []).length > 0
        width: parent.width; columns: 4; spacing: 10
        Repeater {
            model: root.d.facts || []
            Rectangle {
                required property var modelData
                width: (fg.width - 30) / 4; height: 78; radius: Theme.r(22); color: Theme.alpha(Theme.accentSoft, 0.4)
                Column { anchors { left: parent.left; right: parent.right; margins: 16; verticalCenter: parent.verticalCenter } spacing: 2
                    Txt { width: parent.width; text: modelData[1]; font.pixelSize: 15; weight: 720; round: 100; minimumPixelSize: 11; fontSizeMode: Text.HorizontalFit }
                    Txt { width: parent.width; text: modelData[0]; font.pixelSize: 12; color: Theme.dim } }
            }
        }
    }

    // --- inside, live
    Txt { text: "Inside"; weight: 680; color: Theme.accent; leftPadding: 6 }
    Grid {
        id: tg
        width: parent.width; columns: width > 1100 ? 4 : 2; spacing: 12
        component Tile: Rectangle {
            id: t
            property int icon: 0
            property string name: ""
            property string big: ""
            property string sub: ""
            property real level: -1       // 0 to 1 draws a bar
            property color tint: Theme.accent
            width: (tg.width - (tg.columns - 1) * 12) / tg.columns; height: 128; radius: Theme.r(26); color: Theme.card
            Rectangle { x: 18; y: 18; width: 40; height: 40; radius: Theme.r(14); color: Theme.alpha(t.tint, 0.18); Ico { anchors.centerIn: parent; cp: t.icon; size: 20; color: t.tint } }
            Column { anchors { left: parent.left; leftMargin: 72; right: parent.right; rightMargin: 18; top: parent.top; topMargin: 16 } spacing: 2
                Txt { width: parent.width; text: t.name; font.pixelSize: 12; color: Theme.dim }
                Txt { width: parent.width; text: t.big; font.pixelSize: 17; weight: 700; round: 100 }
                Txt { width: parent.width; text: t.sub; font.pixelSize: 13; color: Theme.dim; wrapMode: Text.Wrap; maximumLineCount: 2 } }
            Rectangle { visible: t.level >= 0; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 18 } height: 8; radius: 4; color: Theme.alpha(Theme.text, 0.12)
                Rectangle { height: 8; radius: 4; width: Math.max(8, parent.width * Math.min(1, t.level)); color: t.level > 0.92 ? Theme.bad : t.tint; Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } } } }
        }
        Tile { icon: 0xF061A; name: "Processor"; big: root.d.cpu || ""; sub: (root.d.cores || 0) + " cores, up to " + (root.d.ghz || 0).toFixed(1) + " GHz, " + Math.round(Stats.d.cpu * 100) + "% busy, " + Math.round(Stats.d.temp) + "°"; level: Stats.d.cpu }
        Tile { icon: 0xF035B; name: "Memory"; big: Math.ceil(Stats.d.total) + " GB"; sub: Stats.d.used.toFixed(1) + " GB in use"; level: Stats.d.mem; tint: Theme.warm }
        Tile { icon: 0xF02CA; name: "Storage"; big: root.gb((root.d.dtotal || 0) - (root.d.dused || 0)) + " free"; sub: (root.d.disk || "").replace(/ [A-Z]{2}\d\S{6,}$/, "") + ", " + root.gb(root.d.dtotal || 0); level: root.d.dtotal ? root.d.dused / root.d.dtotal : 0 }
        Tile { visible: Ui.hasBattery; icon: 0xF0079; name: "Battery"; tint: Ui.charging ? Theme.warm : Theme.accent; big: Ui.percent + "%" + (Ui.wattText ? ", " + (Ui.charging ? "+" : "") + Ui.wattText : ""); level: Ui.percent / 100
            sub: { let b = root.d.battery || {}; return [b.health ? b.health + "% healthy" : "", b.cycles ? b.cycles + " charges" : "", b.wh ? b.wh + " Wh" : ""].filter(x => x).join(", "); }
            Timer { running: Ui.hasBattery; interval: 3000; repeat: true; triggeredOnStart: true; onTriggered: Ui.readWatts() } }
        Tile { icon: 0xF08AE; name: "Graphics"; big: root.d.gpu || ""; sub: /iris|uhd|hd graphics|vega|radeon graphics/i.test(root.d.gpu || "") ? "Built into the processor" : "Its own card"; height: 96 }
        Tile { icon: 0xF0379; name: "Screen"; big: root.inch.toFixed(1) + " inch"; sub: root.screenText + ", " + root.hz; height: 96 }
        Tile { icon: 0xF05A9; name: "Wi-Fi"; big: root.d.wifi || ""; sub: "↓ " + Stats.rate(Stats.d.down) + "   ↑ " + Stats.rate(Stats.d.up); height: 96 }
        Tile { icon: 0xF0493; name: "Firmware"; big: root.d.bios || ""; sub: { let p = (root.d.biosdate || "").split("/"); return p.length === 3 ? "From " + Qt.formatDate(new Date(p[2], p[0] - 1, p[1]), "d MMMM yyyy") : ""; } height: 96 }
    }

    // --- round the edges
    Txt { visible: ports.count > 0; text: "Around the edges"; weight: 680; color: Theme.accent; leftPadding: 6 }
    Flow {
        width: parent.width; spacing: 10; visible: ports.count > 0
        Repeater {
            id: ports
            model: root.d.ports || []
            Rectangle {
                id: port
                required property var modelData
                width: pr.implicitWidth + 36; height: 60; radius: Theme.r(ph.hovered ? 30 : 20); color: ph.hovered ? Theme.accentSoft : Theme.card
                Behavior on radius { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                Behavior on color { ColorAnimation { duration: 160 } }
                HoverHandler { id: ph }
                Row { id: pr; anchors.centerIn: parent; spacing: 12
                    Ico { anchors.verticalCenter: parent.verticalCenter; size: 20; color: Theme.accent; cp: ({ usbc: 0xF0241, usb: 0xF0553, hdmi: 0xF0502, vga: 0xF0379, lan: 0xF0200, sd: 0xF0479, jack: 0xF02CB })[port.modelData[2]] || 0xF0553 }
                    Column { anchors.verticalCenter: parent.verticalCenter
                        Txt { text: port.modelData[0]; weight: 660 } Txt { text: port.modelData[1]; font.pixelSize: 12; color: Theme.dim } } }
            }
        }
    }

    // --- picture and details
    Row {
        spacing: 8
        Btn { id: cp; icon: 0xF018F; label: said.running ? "Copied" : "Copy details"; on: true; onClicked: { Ui.copy(root.details()); said.restart(); } Timer { id: said; interval: 1600 } }
        Btn { icon: 0xF02E9; label: "Use my own picture"; onClicked: chooser.running = true }
        Btn { icon: 0xF0450; label: root.looking ? "Looking" : root.own ? "Back to the found one" : "Find it again"; enabled: !root.looking
            onClicked: { if (root.own) { Ui.cfg.pcPicture = ""; return; } root.looking = true; root.pic = { path: "", screen: null, source: "" }; finder.command = [Quickshell.shellPath("scripts/machine.py"), "picture", "again"]; finder.running = true; } }
    }
    Txt { leftPadding: 6; font.pixelSize: 12; color: Theme.faint; text: root.own ? "Your picture" : root.looking ? "Looking for a picture of this model" : root.pic.path ? "Picture: " + root.pic.source : "No picture found for this model, so here's a drawing" }
}
