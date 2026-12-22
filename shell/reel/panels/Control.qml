import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs
import qs.parts

FocusScope {
    id: root
    focus: true
    property bool embedded: false      // true inside the Settings window
    property string page: Ui.arg
    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) || null
    readonly property var wired: Networking.devices.values.find(d => d.type === DeviceType.Wired && d.connected) || null
    readonly property var net: wifi ? wifi.networks.values.find(n => n.connected) || null : null
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btOn: Bluetooth.devices.values.filter(d => d.connected)
    property var asking: null       // network waiting for a password
    property string failed: ""
    function opened() { Ui.readBrightness(false); asking = null; failed = ""; }
    Keys.onPressed: (e) => { if (!embedded && e.key === Qt.Key_Backspace && page !== "") { Ui.arg = ""; e.accepted = true; } }

    Binding { target: root.wifi; property: "scannerEnabled"; value: root.page === "wifi" && root.visible; when: root.wifi !== null }
    Binding { target: root.bt; property: "discovering"; value: root.page === "bluetooth" && root.visible && root.bt.enabled; when: root.bt !== null }

    component Tile: Rectangle {
        id: t
        property int icon: 0
        property string name: ""
        property string info: ""
        property bool on: false
        property bool more: false
        signal clicked()
        signal expand()
        width: (root.width - 10) / 2; height: 64
        radius: Theme.r(on ? 22 : 32)
        color: on ? Theme.accent : Theme.card
        scale: ta.pressed ? 0.97 : 1
        Behavior on radius { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
        Behavior on color { ColorAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: 160 } }
        readonly property color ink: on ? Theme.inkAccent : Theme.text
        Ico { id: tic; x: 18; anchors.verticalCenter: parent.verticalCenter; cp: t.icon; size: 21; color: t.ink }
        Column {
            anchors { left: tic.right; right: parent.right; leftMargin: 14; rightMargin: t.more ? 42 : 14; verticalCenter: parent.verticalCenter }
            Txt { width: parent.width; text: t.name; weight: 680; color: t.ink }
            Txt { width: parent.width; text: t.info; font.pixelSize: Theme.small; color: t.ink; opacity: 0.78; visible: text !== "" }
        }
        MouseArea { id: ta; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: t.clicked() }
        Item { visible: t.more; anchors.right: parent.right; width: 42; height: parent.height; Ico { anchors.centerIn: parent; cp: 0xF0142; color: t.ink } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: t.expand() } }
    }

    // --- main page
    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        spacing: 10
        opacity: root.page === "" ? 1 : 0; visible: opacity > 0
        transform: Translate { x: root.page === "" ? 0 : -40; Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } } }
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Row {
            width: parent.width; height: 48
            Column {
                width: parent.width - pw.width
                Row {
                    spacing: 10
                    Txt { id: pct; text: Ui.hasBattery ? Ui.percent + "%" : "Plugged in"; font.pixelSize: Theme.title; weight: 750; round: 100 }
                    Txt { anchors.baseline: pct.baseline; visible: Ui.hasBattery && text !== ""; text: (Ui.charging && Ui.wattText ? "+" : "") + Ui.wattText; font.pixelSize: 15; weight: 650; color: Theme.accent }
                }
                Timer { running: root.visible && root.page === "" && Ui.hasBattery; interval: 2000; repeat: true; triggeredOnStart: true; onTriggered: Ui.readWatts() }
                Txt {
                    color: Theme.dim; font.pixelSize: Theme.small
                    text: {
                        if (!Ui.hasBattery) return "No battery";
                        let s = Ui.charging ? Ui.battery.timeToFull : Ui.battery.timeToEmpty;
                        let t = s > 0 ? Math.floor(s / 3600) + " h " + Math.floor(s % 3600 / 60) + " min" : "";
                        return Ui.charging ? (t ? "Full in " + t : "Charging") : (t ? t + " left" : "On battery");
                    }
                }
            }
            Row { id: pw; spacing: 8
                Btn { icon: 0xF024A; on: Anime.on; onClicked: Anime.set(!Anime.on) }
                Btn { icon: 0xF0493; onClicked: Ui.openSettings("") }
                Btn { icon: 0xF033E; onClicked: { Ui.close(); Quickshell.execDetached([Quickshell.shellPath("scripts/lock.sh")]); } }
                Btn { icon: 0xF0425; onClicked: Ui.open("power") } }
        }
        Grid {
            columns: 2; spacing: 10
            Tile { icon: Networking.wifiEnabled ? 0xF05A9 : 0xF05AA; name: "Wi-Fi"; info: !Networking.wifiEnabled ? "Off" : root.net ? root.net.name : root.wired ? "Using cable" : "Not connected"; on: Networking.wifiEnabled; more: true; onClicked: Networking.wifiEnabled = !Networking.wifiEnabled; onExpand: Ui.arg = "wifi" }
            Tile { icon: root.bt && root.bt.enabled ? 0xF00AF : 0xF00B2; name: "Bluetooth"; info: !root.bt ? "Not available" : !root.bt.enabled ? "Off" : root.btOn.length ? root.btOn.map(d => d.name).join(", ") : "On"; on: root.bt !== null && root.bt.enabled; more: true; onClicked: if (root.bt) root.bt.enabled = !root.bt.enabled; onExpand: Ui.arg = "bluetooth" }
            Tile { icon: Ui.cfg.dnd ? 0xF009B : 0xF009A; name: "Do not disturb"; info: Ui.cfg.dnd ? "On" : "Off"; on: Ui.cfg.dnd; onClicked: Ui.cfg.dnd = !Ui.cfg.dnd }
            Tile { icon: 0xF0176; name: "Stay awake"; info: Ui.caffeine ? "On" : "Off"; on: Ui.caffeine; onClicked: Ui.caffeine = !Ui.caffeine }
            Tile { icon: 0xF0594; name: "Night light"; on: Night.on && Night.available; onClicked: Night.toggle()
                info: !Night.available ? "Not available here" : Night.on ? (Ui.cfg.night === "auto" && !Night.flip ? "Until " + Night.hhmm(Ui.cfg.nightTo) : "On") : Ui.cfg.night === "auto" && !Night.flip ? "From " + Night.hhmm(Ui.cfg.nightFrom) : "Off" }
            Tile { icon: 0xF011C; name: Mobile.d.name || "Phone"; info: Mobile.here ? Mobile.charge + "%" + (Mobile.d.charging ? ", charging" : "") : "Not nearby"; on: Mobile.here; more: true; onClicked: Ui.open("phone"); onExpand: Ui.open("phone") }
            Tile {
                readonly property int prof: PowerProfiles.profile
                icon: prof === PowerProfile.PowerSaver ? 0xF032A : prof === PowerProfile.Performance ? 0xF0463 : 0xF04C5
                name: "Power mode"; info: prof === PowerProfile.PowerSaver ? "Saver" : prof === PowerProfile.Performance ? "Performance" : "Balanced"
                on: prof !== PowerProfile.Balanced
                onClicked: PowerProfiles.profile = prof === PowerProfile.PowerSaver ? PowerProfile.Balanced : prof === PowerProfile.Balanced && PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : PowerProfile.PowerSaver
            }
            Tile { icon: 0xF01F2; name: "Companion"; info: Ui.cfg.buddy ? "Out and about" : "Hiding"; on: Ui.cfg.buddy; onClicked: Ui.cfg.buddy = !Ui.cfg.buddy }
        }
        Item { width: 1; height: 2 }
        Row {
            width: parent.width; spacing: 8
            Slide { width: parent.width - 52; icon: Ui.muted ? 0xF0581 : 0xF057E; value: Ui.volume; muted: Ui.muted; onMoved: (v) => { if (Ui.sink && Ui.sink.audio) Ui.sink.audio.volume = v; } onIconClicked: if (Ui.sink && Ui.sink.audio) Ui.sink.audio.muted = !Ui.muted }
            Btn { implicitHeight: 44; icon: 0xF0142; onClicked: Ui.arg = "audio" }
        }
        Slide { width: parent.width; icon: 0xF00E0; value: Ui.brightness; onMoved: (v) => Ui.setBrightness(v) }
    }

    // --- detail pages
    Item {
        anchors.fill: parent
        opacity: root.page !== "" ? 1 : 0; visible: opacity > 0
        transform: Translate { x: root.page !== "" ? 0 : 40; Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } } }
        Behavior on opacity { NumberAnimation { duration: 180 } }
        Row {
            id: head
            spacing: 10; height: 44
            Btn { icon: 0xF0141; visible: !root.embedded; onClicked: Ui.arg = "" }
            Txt { height: 40; text: root.page === "wifi" ? "Wi-Fi" : root.page === "bluetooth" ? "Bluetooth" : "Sound"; font.pixelSize: root.embedded ? 32 : Theme.title; weight: 740; round: 100 }
        }
        component Entry: Rectangle {
            id: en
            property int icon: 0
            property string name: ""
            property string info: ""
            property bool on: false
            signal clicked()
            signal alt()
            width: ListView.view ? ListView.view.width : parent.width; height: 54; radius: Theme.inner
            color: on ? Theme.accentSoft : ea.containsMouse ? Theme.card : "transparent"
            Ico { id: eic; cp: en.icon; x: 14; anchors.verticalCenter: parent.verticalCenter; color: en.on ? Theme.inkSoft : Theme.accent }
            Txt { anchors { left: eic.right; leftMargin: 14; right: ei.left; rightMargin: 8; verticalCenter: parent.verticalCenter } text: en.name; weight: en.on ? 680 : 500; color: en.on ? Theme.inkSoft : Theme.text }
            Txt { id: ei; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: en.info; font.pixelSize: Theme.small; color: en.on ? Theme.inkSoft : Theme.faint }
            MouseArea { id: ea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (m) => m.button === Qt.RightButton ? en.alt() : en.clicked() }
        }
        ListView {
            id: wl
            visible: root.page === "wifi"
            anchors { fill: parent; topMargin: 54; bottomMargin: ask.visible ? 84 : 0 }
            clip: true; spacing: 2
            model: ScriptModel { values: root.wifi && root.page === "wifi" ? root.wifi.networks.values.filter(n => n.name).sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength)) : [] }
            delegate: Entry {
                required property var modelData
                readonly property bool secure: modelData.security !== WifiSecurityType.Open && modelData.security !== WifiSecurityType.Owe
                icon: modelData.signalStrength > 0.66 ? 0xF0928 : modelData.signalStrength > 0.33 ? 0xF0925 : 0xF091F
                name: modelData.name
                on: modelData.connected
                info: modelData.connected ? "Connected" : modelData.stateChanging ? "Connecting…" : modelData.known ? "Saved" : secure ? "Password" : "Open"
                onClicked: {
                    root.failed = "";
                    if (modelData.connected) modelData.disconnect();
                    else if (modelData.known || !secure) modelData.connect();
                    else { root.asking = modelData; pass.text = ""; pass.input.forceActiveFocus(); }
                }
                Connections { target: modelData; function onConnectionFailed(reason) { root.failed = "Couldn't join " + modelData.name + ". Check the password and try again."; root.asking = modelData; pass.input.forceActiveFocus(); } }
            }
        }
        Column {
            id: ask
            visible: root.page === "wifi" && root.asking !== null
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            spacing: 6
            Txt { width: parent.width; text: root.failed || (root.asking ? "Password for " + root.asking.name : ""); color: root.failed ? Theme.bad : Theme.dim }
            Field { id: pass; width: parent.width; icon: 0xF033E; password: true; hint: "Password, then Enter"; onAccepted: if (root.asking && text) { root.asking.connectWithPsk(text); text = ""; root.asking = null; root.failed = ""; } }
        }
        ListView {
            visible: root.page === "bluetooth"
            anchors { fill: parent; topMargin: 54 }
            clip: true; spacing: 2
            model: ScriptModel { values: root.page === "bluetooth" ? Bluetooth.devices.values.filter(d => d.paired || (d.deviceName && d.deviceName !== "")).sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name)) : [] }
            delegate: Entry {
                required property var modelData
                icon: (modelData.icon || "").indexOf("audio") >= 0 ? 0xF02CB : (modelData.icon || "").indexOf("phone") >= 0 ? 0xF011C : 0xF00AF
                name: modelData.name; on: modelData.connected
                info: modelData.pairing ? "Pairing…" : modelData.state === BluetoothDeviceState.Connecting ? "Connecting…" : modelData.connected ? (modelData.batteryAvailable ? Math.round(modelData.battery * 100) + "%" : "Connected") : modelData.paired ? "Paired" : "New"
                onClicked: { if (modelData.connected) modelData.disconnect(); else if (modelData.paired) modelData.connect(); else modelData.pair(); }
            }
        }
        ListView {
            visible: root.page === "audio"
            anchors { fill: parent; topMargin: 54 }
            clip: true; spacing: 6
            model: ScriptModel { values: root.page !== "audio" ? [] : [].concat(
                Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream),
                Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream),
                Pipewire.nodes.values.filter(n => n.audio && n.isSink && n.isStream)) }
            delegate: Column {
                id: au
                required property var modelData
                width: ListView.view.width; spacing: 4
                readonly property bool out: modelData.isSink && !modelData.isStream
                PwObjectTracker { objects: [au.modelData] }
                Entry {
                    width: parent.width
                    icon: au.modelData.isStream ? 0xF075A : au.out ? 0xF04C3 : 0xF036C
                    name: au.modelData.isStream ? (au.modelData.properties["application.name"] || au.modelData.name) : (au.modelData.description || au.modelData.name).replace(/^.*Audio Controller\s+(?=\S)/, "").replace(/^\(HD Audio\)\s+/, "").replace(/^.*\(HD Audio\)\s+/, "")
                    on: au.modelData === Ui.sink || au.modelData === Ui.source
                    info: on ? "In use" : au.modelData.isStream ? "App" : ""
                    onClicked: { if (au.modelData.isStream) return; if (au.out) Pipewire.preferredDefaultAudioSink = au.modelData; else Pipewire.preferredDefaultAudioSource = au.modelData; }
                }
                Slide { width: parent.width; visible: au.modelData.isStream || au.modelData === Ui.source || au.modelData === Ui.sink; icon: au.modelData.isSink ? 0xF057E : 0xF036C; value: au.modelData.audio ? au.modelData.audio.volume : 0; muted: au.modelData.audio ? au.modelData.audio.muted : false; onMoved: (v) => au.modelData.audio.volume = v; onIconClicked: au.modelData.audio.muted = !au.modelData.audio.muted }
            }
        }
    }
}
