import QtQuick
import QtQuick.Controls
import QtQuick.Effects
// Reel's sign-in screen. Colours, picture and fonts come from theme.conf, written from Reel's own theme.
Item {
    id: root
    width: 1920; height: 1200

    // ---- the look
    function cfg(k, d) { const v = config[k]; return v === undefined || v === "" ? d : v; }
    readonly property color accent: cfg("primary", "#ebbcba")
    readonly property color onAccent: cfg("onPrimary", "#191724")
    readonly property color base: cfg("surface", "#191724")
    readonly property color raised: cfg("raised", "#2f2d3b")
    readonly property color ink: cfg("text", "#e0def4")
    readonly property color dim: cfg("dim", "#908caa")
    readonly property color second: cfg("tertiary", "#c4a7e7")
    readonly property color bad: cfg("error", "#eb6f92")
    readonly property string face: cfg("font", "Google Sans Flex")
    FontLoader { id: headLoader; source: root.cfg("headFontFile", "") ? "assets/" + root.cfg("headFontFile", "") : "" }
    readonly property string headFace: headLoader.status === FontLoader.Ready ? headLoader.name : face
    readonly property string effect: cfg("effect", "petals")
    readonly property bool h24: cfg("clock24", "true") === "true"
    readonly property real glass: Number(cfg("glass", "0.64"))
    readonly property real s: Math.min(width / 1920, height / 1080)          // one unit, so it fits any screen
    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }

    // ---- who and what
    property string user: userModel.lastUser || ""
    property string realName: ""
    property string avatar: ""
    property int session: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property string sessionName: ""
    property bool busy: false
    property bool failed: false
    property bool idle: false
    property bool leaving: false
    property var now: new Date()
    Repeater { model: userModel; Item { required property int index; required property string name; required property string realName; required property string icon
        Component.onCompleted: { if (!root.user && index === 0) root.user = name; if (name === root.user) { root.realName = realName; root.avatar = icon && !/\.face\.icon$|default/.test(icon) ? icon : ""; } } } }
    Repeater { id: sessions; model: sessionModel; Item { required property string name; required property int index
        readonly property bool on: index === root.session; onOnChanged: if (on) root.sessionName = name; Component.onCompleted: if (on) root.sessionName = name } }
    readonly property string shown: realName || user
    readonly property string first: (shown.split(/\s+/)[0] || "").toLowerCase()
    readonly property string greeting: { const h = now.getHours(); return h < 5 ? "still up" : h < 12 ? "good morning" : h < 17 ? "good afternoon" : h < 22 ? "good evening" : "good night"; }

    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.now = new Date() }
    Timer { id: rest; interval: 30000; running: !root.busy; onTriggered: if (pw.text === "") root.idle = true }
    function wake() { if (idle) idle = false; rest.restart(); pw.forceActiveFocus(); }
    function signIn() { if (busy || leaving) return; busy = true; failed = false; sddm.login(user, pw.text, session); }
    Connections {
        target: sddm
        function onLoginFailed() { root.busy = false; root.failed = true; pw.selectAll(); shake.restart(); pw.forceActiveFocus(); }
        function onLoginSucceeded() { root.leaving = true; }
    }
    Component.onCompleted: pw.forceActiveFocus()

    // ---- the picture, drifting very slowly
    Item {
        id: back; anchors.fill: parent
        Image {
            id: pic; anchors.centerIn: parent; width: parent.width * 1.08; height: parent.height * 1.08
            source: "assets/background.jpg"; fillMode: Image.PreserveAspectCrop; asynchronous: false; smooth: true
            property real t: 0
            NumberAnimation on t { from: 0; to: Math.PI * 2; duration: 90000; loops: Animation.Infinite }
            x: (parent.width - width) / 2 + Math.sin(t) * 26 * root.s + mouseShift.x
            y: (parent.height - height) / 2 + Math.cos(t * 0.7) * 16 * root.s + mouseShift.y
            scale: root.leaving ? 1.12 : 1
            Behavior on scale { NumberAnimation { duration: 900; easing.type: Easing.InCubic } }
        }
        // a little depth from the mouse
        QtObject { id: mouseShift; property real x: (hover.mouseX / root.width - 0.5) * -24 * root.s; property real y: (hover.mouseY / root.height - 0.5) * -16 * root.s
            Behavior on x { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } } Behavior on y { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } } }
    }
    // shade, so words read on any picture
    Rectangle { anchors.fill: parent
        gradient: Gradient { orientation: Gradient.Horizontal
            GradientStop { position: 0; color: root.alpha(root.base, root.idle ? 0.35 : 0.62) }
            GradientStop { position: 0.55; color: root.alpha(root.base, 0.12) }
            GradientStop { position: 1; color: root.alpha(root.base, root.idle ? 0.2 : 0.5) } }
        Behavior on opacity { NumberAnimation { duration: 600 } } }
    Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0.6; color: "transparent" } GradientStop { position: 1; color: root.alpha(root.base, 0.55) } } }

    // ---- petals or dust, drifting down
    Item {
        anchors.fill: parent; visible: root.effect !== "none"
        Repeater {
            model: root.effect === "none" ? 0 : root.effect === "dust" ? 46 : 26
            Image {
                id: fall
                required property int index
                readonly property real r: (index * 7919 % 1000) / 1000          // the same spread every time
                readonly property real r2: (index * 104729 % 1000) / 1000
                readonly property bool dust: root.effect === "dust"
                width: (dust ? 4 + r * 5 : 12 + r * 14) * root.s; height: width * (dust ? 1 : 0.72)
                source: dust ? "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 10 10'><circle cx='5' cy='5' r='4.5' fill='white'/></svg>"
                             : "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 40 29'><path d='M2 15 C 8 2, 30 0, 38 14 C 30 27, 10 29, 2 15 Z' fill='" + String(root.accent).replace("#", "%23") + "'/><path d='M4 15 C 14 12, 26 12, 36 14' stroke='white' stroke-opacity='.35' fill='none'/></svg>"
                sourceSize: Qt.size(width * 2, height * 2)
                opacity: (dust ? 0.25 : 0.55) + r2 * 0.35
                property real p: r
                NumberAnimation on p { from: fall.r; to: fall.r + 1; duration: (fall.dust ? 26000 : 17000) + fall.r2 * 14000; loops: Animation.Infinite }
                readonly property real q: p % 1
                y: -40 + q * (root.height + 80)
                x: r2 * root.width + Math.sin(q * 6.28 * (1 + r)) * 60 * root.s - q * (dust ? 40 : 160) * root.s
                rotation: dust ? 0 : q * 540 * (r > 0.5 ? 1 : -1) + r * 90
            }
        }
    }

    // ---- the clock
    Column {
        id: clock
        x: root.idle ? (root.width - width) / 2 : 120 * root.s
        y: root.idle ? (root.height - height) / 2 : root.height - height - 110 * root.s
        Behavior on x { NumberAnimation { duration: 900; easing.type: Easing.InOutCubic } }
        Behavior on y { NumberAnimation { duration: 900; easing.type: Easing.InOutCubic } }
        spacing: 4 * root.s
        scale: root.idle ? 1.15 : 1; transformOrigin: root.idle ? Item.Center : Item.BottomLeft
        Behavior on scale { NumberAnimation { duration: 900; easing.type: Easing.InOutCubic } }
        opacity: root.leaving ? 0 : 1; Behavior on opacity { NumberAnimation { duration: 500 } }
        Text {
            text: root.greeting + (root.first ? ", " + root.first : "")
            font.family: root.headFace; font.pixelSize: 30 * root.s; font.weight: Font.DemiBold; color: root.accent
            anchors.horizontalCenter: root.idle ? parent.horizontalCenter : undefined
            leftPadding: 10 * root.s
        }
        Row {
            id: digits; spacing: 0
            anchors.horizontalCenter: root.idle ? parent.horizontalCenter : undefined
            readonly property string t: { const h = root.now.getHours(), m = root.now.getMinutes(); return String(root.h24 ? h : (h % 12 || 12)).padStart(2, "0") + ":" + String(m).padStart(2, "0"); }
            Repeater {
                model: 5
                Item {
                    required property int index
                    readonly property string ch: digits.t[index]
                    readonly property bool colon: index === 2
                    width: colon ? cw.width : big.width; height: big.height; clip: true
                    Text { id: cw; visible: false; text: ":"; font: big.font }
                    // the new digit slides in from above, the old one drops away
                    property string was: ch
                    onChChanged: { old.text = was; was = ch; slide.restart(); }
                    Text { id: big; text: parent.colon ? ":" : "0"; opacity: 0; font.family: root.face; font.pixelSize: 210 * root.s; font.weight: Font.Bold; font.features: { "tnum": 1 } }
                    Text { id: cur; text: parent.ch; font: big.font; color: parent.colon ? root.accent : root.ink; width: big.width; horizontalAlignment: Text.AlignHCenter
                        opacity: parent.colon ? 0.55 + 0.45 * Math.abs(Math.cos(root.now.getSeconds() * Math.PI / 2)) : 1
                        Behavior on opacity { NumberAnimation { duration: 400 } } }
                    Text { id: old; font: big.font; color: root.ink; width: big.width; horizontalAlignment: Text.AlignHCenter; opacity: 0 }
                    ParallelAnimation { id: slide
                        NumberAnimation { target: cur; property: "y"; from: -big.height * 0.6; to: 0; duration: 520; easing.type: Easing.OutBack }
                        NumberAnimation { target: cur; property: "opacity"; from: 0; to: 1; duration: 320 }
                        NumberAnimation { target: old; property: "y"; from: 0; to: big.height * 0.5; duration: 420; easing.type: Easing.InCubic }
                        NumberAnimation { target: old; property: "opacity"; from: 1; to: 0; duration: 420 } }
                    layer.enabled: true
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: root.alpha(root.base, 0.6); shadowBlur: 0.7; shadowVerticalOffset: 4 }
                }
            }
            Text { visible: !root.h24; anchors.baseline: parent.children[0].children[1].baseline; text: root.now.getHours() < 12 ? " am" : " pm"; font.family: root.face; font.pixelSize: 44 * root.s; font.weight: Font.DemiBold; color: root.dim }
        }
        Text {
            text: root.now.toLocaleDateString(Qt.locale(), "dddd, d MMMM")
            font.family: root.face; font.pixelSize: 28 * root.s; font.weight: Font.Medium; color: root.ink; opacity: 0.85
            anchors.horizontalCenter: root.idle ? parent.horizontalCenter : undefined
            leftPadding: 12 * root.s
        }
        Text { visible: root.idle; anchors.horizontalCenter: parent.horizontalCenter; topPadding: 30 * root.s; text: "press any key"; font.family: root.face; font.pixelSize: 17 * root.s; color: root.dim
            SequentialAnimation on opacity { running: root.idle; loops: Animation.Infinite; NumberAnimation { to: 0.25; duration: 1400 } NumberAnimation { to: 0.9; duration: 1400 } } }
    }

    // ---- the card
    Item {
        id: card
        width: 400 * root.s; height: col.height + 64 * root.s
        x: root.width - width - 150 * root.s + (root.idle ? 120 * root.s : 0) + shakeX
        y: (root.height - height) / 2 + (root.leaving ? -40 * root.s : 0)
        opacity: root.idle || root.leaving ? 0 : 1; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
        Behavior on x { enabled: !shake.running; NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 700; easing.type: Easing.InCubic } }
        property real shakeX: 0
        SequentialAnimation { id: shake
            NumberAnimation { target: card; property: "shakeX"; to: -18 * root.s; duration: 55 } NumberAnimation { target: card; property: "shakeX"; to: 16 * root.s; duration: 70 }
            NumberAnimation { target: card; property: "shakeX"; to: -10 * root.s; duration: 70 } NumberAnimation { target: card; property: "shakeX"; to: 6 * root.s; duration: 60 }
            NumberAnimation { target: card; property: "shakeX"; to: 0; duration: 60 } }
        // frosted glass: the picture behind, blurred
        ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: back; sourceRect: Qt.rect(card.x, card.y, card.width, card.height); visible: false; live: true }
        MultiEffect { id: frost; anchors.fill: parent; source: behind; blurEnabled: true; blur: 1; blurMax: 64; saturation: 0.15; visible: false; layer.enabled: true }
        Rectangle { id: shapeMask; anchors.fill: parent; radius: 34 * root.s; visible: false; layer.enabled: true }
        MultiEffect { anchors.fill: parent; source: frost; maskEnabled: true; maskSource: shapeMask }
        Rectangle { anchors.fill: parent; radius: 34 * root.s; color: root.alpha(root.base, Math.min(0.85, 0.25 + root.glass * 0.45)); border.width: 1; border.color: root.alpha(root.ink, 0.12) }
        Column {
            id: col; y: 34 * root.s; width: parent.width - 64 * root.s; anchors.horizontalCenter: parent.horizontalCenter; spacing: 16 * root.s
            // the picture of you, with a ring that turns
            Item {
                width: 132 * root.s; height: width; anchors.horizontalCenter: parent.horizontalCenter
                Canvas {
                    id: ring; anchors.fill: parent
                    property color a: root.failed ? root.bad : root.accent
                    property color b: root.failed ? root.bad : root.second
                    onAChanged: requestPaint(); onBChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"); c.reset(); const w = width, r = w / 2 - 3 * root.s;
                        const g = c.createConicalGradient(w / 2, w / 2, 0);
                        g.addColorStop(0, a); g.addColorStop(0.45, b); g.addColorStop(0.7, Qt.rgba(b.r, b.g, b.b, 0)); g.addColorStop(1, a);
                        c.lineWidth = 4.5 * root.s; c.lineCap = "round"; c.strokeStyle = g;
                        c.beginPath(); c.arc(w / 2, w / 2, r, 0, Math.PI * 1.75); c.stroke();
                    }
                    RotationAnimation on rotation { from: 0; to: 360; duration: root.busy ? 900 : 9000; loops: Animation.Infinite; running: !root.idle }
                    scale: pulse.running ? 1.06 : 1; Behavior on scale { NumberAnimation { duration: 160 } }
                }
                Timer { id: pulse; interval: 140 }
                Rectangle {
                    id: avBox; anchors.centerIn: parent; width: parent.width - 22 * root.s; height: width; radius: width / 2
                    gradient: Gradient { GradientStop { position: 0; color: root.accent } GradientStop { position: 1; color: root.second } }
                    Text { anchors.centerIn: parent; visible: avImg.status !== Image.Ready; text: (root.shown[0] || "?").toUpperCase(); font.family: root.headFace; font.pixelSize: parent.width * 0.44; font.weight: Font.Bold; color: root.onAccent }
                    Image { id: avImg; anchors.fill: parent; source: root.avatar ? "file://" + root.avatar : ""; fillMode: Image.PreserveAspectCrop; visible: false; sourceSize: Qt.size(width * 2, height * 2) }
                    Rectangle { id: avMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
                    MultiEffect { anchors.fill: parent; source: avImg; maskEnabled: true; maskSource: avMask; visible: avImg.status === Image.Ready }
                }
            }
            Column {
                width: parent.width; spacing: 2 * root.s
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: root.shown; font.family: root.headFace; font.pixelSize: 26 * root.s; font.weight: Font.Bold; color: root.ink; elide: Text.ElideRight }
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; visible: !!sddm.hostName; text: "@" + sddm.hostName; font.family: root.face; font.pixelSize: 14 * root.s; color: root.dim }
            }
            // the password
            Rectangle {
                id: field
                width: parent.width; height: 56 * root.s; radius: height / 2
                color: root.alpha(root.raised, 0.75)
                border.width: pw.activeFocus ? 2 : 1; border.color: root.failed ? root.bad : pw.activeFocus ? root.accent : root.alpha(root.ink, 0.15)
                Behavior on border.color { ColorAnimation { duration: 200 } }
                TextInput {
                    id: pw
                    anchors { left: parent.left; right: go.left; leftMargin: 24 * root.s; rightMargin: 10 * root.s; verticalCenter: parent.verticalCenter }
                    echoMode: TextInput.Password; passwordCharacter: "●"; passwordMaskDelay: 0
                    font.family: root.face; font.pixelSize: 18 * root.s; font.letterSpacing: 3 * root.s
                    color: root.ink; selectionColor: root.accent; selectedTextColor: root.onAccent; clip: true
                    enabled: !root.busy; focus: true
                    onTextEdited: { root.failed = false; pulse.restart(); rest.restart(); }
                    onAccepted: root.signIn()
                    Keys.onEscapePressed: { text = ""; root.failed = false; }
                    Keys.onPressed: (e) => { if (root.idle) root.wake(); e.accepted = false; }
                    Text { anchors.verticalCenter: parent.verticalCenter; visible: !pw.text; text: root.failed ? "Not quite, try again" : "Password"; color: root.failed ? root.bad : root.dim; font.family: root.face; font.pixelSize: 17 * root.s; font.letterSpacing: 0 }
                }
                Rectangle {
                    id: go
                    anchors { right: parent.right; rightMargin: 6 * root.s; verticalCenter: parent.verticalCenter }
                    width: 44 * root.s; height: width; radius: width / 2; color: pw.text ? root.accent : root.alpha(root.ink, 0.1)
                    scale: goArea.pressed ? 0.9 : goArea.containsMouse ? 1.06 : 1
                    Behavior on color { ColorAnimation { duration: 200 } } Behavior on scale { NumberAnimation { duration: 150 } }
                    Text { anchors.centerIn: parent; visible: !root.busy; text: "→"; font.family: root.face; font.pixelSize: 24 * root.s; font.weight: Font.Bold; color: pw.text ? root.onAccent : root.dim }
                    Rectangle { anchors.centerIn: parent; visible: root.busy; width: 18 * root.s; height: width; radius: width / 2; color: "transparent"; border.width: 3 * root.s; border.color: root.onAccent
                        Rectangle { width: parent.width / 2; height: parent.height / 2; color: go.color }
                        RotationAnimation on rotation { from: 0; to: 360; duration: 700; loops: Animation.Infinite; running: root.busy } }
                    MouseArea { id: goArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.signIn() }
                }
            }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; visible: keyboard.capsLock; text: "Caps Lock is on"; font.family: root.face; font.pixelSize: 13 * root.s; color: root.bad }
            // which desktop
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: sr.width + 30 * root.s; height: 36 * root.s; radius: height / 2
                color: sessArea.containsMouse || sessMenu.opened ? root.alpha(root.ink, 0.14) : root.alpha(root.ink, 0.07)
                Row { id: sr; anchors.centerIn: parent; spacing: 8 * root.s
                    Rectangle { width: 8 * root.s; height: width; radius: width / 2; color: root.accent; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: root.sessionName || "Session"; font.family: root.face; font.pixelSize: 14 * root.s; font.weight: Font.Medium; color: root.ink }
                    Text { text: "▾"; font.pixelSize: 12 * root.s; color: root.dim; anchors.verticalCenter: parent.verticalCenter } }
                MouseArea { id: sessArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sessMenu.open() }
                Popup {
                    id: sessMenu; y: parent.height + 8 * root.s; x: (parent.width - width) / 2; width: 250 * root.s; padding: 6 * root.s
                    background: Rectangle { radius: 18 * root.s; color: root.alpha(root.base, 0.94); border.width: 1; border.color: root.alpha(root.ink, 0.12) }
                    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150 } NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: 180; easing.type: Easing.OutCubic } }
                    onClosed: pw.forceActiveFocus()
                    contentItem: Column {
                        Repeater { model: sessionModel
                            Rectangle { required property string name; required property int index
                                width: sessMenu.availableWidth; height: 38 * root.s; radius: 12 * root.s; color: index === root.session ? root.accent : ia.containsMouse ? root.alpha(root.ink, 0.1) : "transparent"
                                Text { x: 14 * root.s; anchors.verticalCenter: parent.verticalCenter; text: parent.name; font.family: root.face; font.pixelSize: 14 * root.s; color: parent.index === root.session ? root.onAccent : root.ink }
                                MouseArea { id: ia; anchors.fill: parent; hoverEnabled: true; onClicked: { root.session = parent.index; sessMenu.close(); } } } }
                    }
                }
            }
        }
    }

    // ---- power, top right
    Row {
        anchors { top: parent.top; right: parent.right; margins: 34 * root.s } spacing: 10 * root.s
        opacity: root.idle || root.leaving ? 0 : 1; Behavior on opacity { NumberAnimation { duration: 500 } }
        Repeater {
            model: [["suspend", "Sleep", sddm.canSuspend, "M12 3a9 9 0 1 0 9 9 7 7 0 0 1-9-9z"], ["reboot", "Restart", sddm.canReboot, "M12 4a8 8 0 1 0 8 8h-2.2A5.8 5.8 0 1 1 12 6.2V9l4-4-4-4z"], ["poweroff", "Shut down", sddm.canPowerOff, "M11 2h2v10h-2zM6.3 5.4l1.4 1.4A7 7 0 1 0 16.3 6.8l1.4-1.4A9 9 0 1 1 6.3 5.4z"]]
            Rectangle {
                id: pb; required property var modelData
                visible: modelData[2]; width: 46 * root.s; height: width; radius: width / 2
                color: pa.containsMouse ? (modelData[0] === "poweroff" ? root.bad : root.accent) : root.alpha(root.base, 0.45)
                border.width: 1; border.color: root.alpha(root.ink, 0.12)
                scale: pa.pressed ? 0.9 : 1; Behavior on color { ColorAnimation { duration: 160 } } Behavior on scale { NumberAnimation { duration: 120 } }
                Image { anchors.centerIn: parent; width: 20 * root.s; height: width; sourceSize: Qt.size(width * 2, height * 2)
                    source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='" + pb.modelData[3] + "' fill='" + (pa.containsMouse ? String(root.onAccent) : String(root.ink)).replace("#", "%23") + "'/></svg>" }
                MouseArea { id: pa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: pb.modelData[0] === "suspend" ? sddm.suspend() : pb.modelData[0] === "reboot" ? sddm.reboot() : sddm.powerOff() }
                ToolTip { visible: pa.containsMouse; delay: 400; text: pb.modelData[1]; y: pb.height + 8; font.family: root.face
                    background: Rectangle { radius: 10; color: root.base } contentItem: Text { text: pb.modelData[1]; color: root.ink; font.family: root.face; font.pixelSize: 13 } }
            }
        }
    }
    // the keyboard layout, top left
    Rectangle {
        anchors { top: parent.top; left: parent.left; margins: 34 * root.s }
        visible: keyboard.layouts.length > 1; opacity: root.idle ? 0 : 1
        width: kl.width + 26 * root.s; height: 36 * root.s; radius: height / 2; color: root.alpha(root.base, 0.45)
        Text { id: kl; anchors.centerIn: parent; text: keyboard.layouts.length ? keyboard.layouts[keyboard.currentLayout].shortName.toUpperCase() : ""; font.family: root.face; font.pixelSize: 13 * root.s; font.weight: Font.Bold; color: root.ink }
        MouseArea { anchors.fill: parent; onClicked: keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length }
    }

    // any key or move wakes it up
    MouseArea { id: hover; anchors.fill: parent; z: -1; hoverEnabled: true; acceptedButtons: Qt.LeftButton
        property point last; onPositionChanged: (m) => { if (Math.abs(m.x - last.x) + Math.abs(m.y - last.y) > 6) { last = Qt.point(m.x, m.y); if (root.idle) root.wake(); else rest.restart(); } }
        onClicked: root.wake() }
    Keys.onPressed: (e) => { if (root.idle) { root.wake(); e.accepted = true; } }
    focus: true
    // a soft fade in at start
    Rectangle { anchors.fill: parent; color: root.base; opacity: 1; z: 10; NumberAnimation on opacity { to: 0; duration: 900; easing.type: Easing.OutCubic } enabled: false }
    // and out, once signed in
    Rectangle { anchors.fill: parent; color: "black"; z: 11; opacity: root.leaving ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 800; easing.type: Easing.InCubic } } }
}
