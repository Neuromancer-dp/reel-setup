import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Effects
import Framecraft
import Framecraft.Media
// The music: songs, albums, artists, what's playing next. It keeps playing when this is closed.
FocusScope {
    id: mv
    property var win: null
    property bool closeWindow: false
    property bool standalone: false          // opened on its own, so there's nothing to go back to
    readonly property bool dirty: false
    readonly property string title: "Music"
    property string page: "songs"            // songs albums artists queue album artist
    property var album: null
    property var artist: null
    property bool big: false                 // what's playing, filling the window
    property string query: ""
    readonly property string q: query.trim().toLowerCase()
    function match(s) { return !q || [s.title, s.artist, s.album, s.albumArtist].some(x => (x || "").toLowerCase().includes(q)); }
    readonly property var songs: Music.songs.filter(match)
    readonly property var albums: Music.albums.filter(a => !q || (a.title + " " + a.artist).toLowerCase().includes(q))
    readonly property var artists: Music.artists.filter(a => !q || a.name.toLowerCase().includes(q))
    signal closed()
    visible: opacity > 0
    opacity: 0
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }

    function open(p) { opacity = 1; forceActiveFocus(); if (p && p !== "music:") { Music.playFile(p); big = true; } }
    function close() { if (big && !standalone) { big = false; return; } opacity = 0; closed(); if (closeWindow || standalone) Qt.callLater(() => win.close()); }
    function go(p) { page = p; big = false; if (p !== "album" && p !== "artist") { album = null; artist = null; } }
    function showAlbum(a) { album = a; page = "album"; big = false; }
    function showArtist(a) { artist = a; page = "artist"; big = false; }
    function clock(s) { s = Math.max(0, Math.floor(s || 0)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }
    function long(s) { const m = Math.round((s || 0) / 60); return m < 60 ? m + " min" : Math.floor(m / 60) + " h " + (m % 60) + " min"; }
    function pic(f) { return f ? "file://" + f.split("/").map(encodeURIComponent).join("/") : ""; }

    Keys.onPressed: (e) => {
        const ctrl = e.modifiers & Qt.ControlModifier; e.accepted = true;
        if (e.key === Qt.Key_Escape) { if (search.input.activeFocus || query) { query = ""; search.text = ""; mv.forceActiveFocus(); } else if (big) big = false; else if (page === "album" || page === "artist") go(page === "album" && artist ? "artist" : "albums"); else close(); }
        else if (e.key === Qt.Key_Space) Music.toggle();
        else if (ctrl && e.key === Qt.Key_Right) Music.next();
        else if (ctrl && e.key === Qt.Key_Left) Music.previous();
        else if (e.key === Qt.Key_Right) Music.seek(Music.position + 5);
        else if (e.key === Qt.Key_Left) Music.seek(Music.position - 5);
        else if (ctrl && e.key === Qt.Key_Up) Music.volume = Music.volume + 5;
        else if (ctrl && e.key === Qt.Key_Down) Music.volume = Music.volume - 5;
        else if (ctrl && e.key === Qt.Key_F) { search.input.forceActiveFocus(); search.input.selectAll(); }
        else if (e.key === Qt.Key_L) big = !big;
        else e.accepted = false;
    }

    Rectangle { anchors.fill: parent; color: Theme.bg }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton; onClicked: mv.close() }

    // ---- top
    Item {
        id: head; width: parent.width; height: 58; z: 3
        Btn { id: bk; x: 12; anchors.verticalCenter: parent.verticalCenter; plain: true; icon: 0xF004D; tip: "Back (Esc)"; visible: !mv.standalone || mv.big; onClicked: mv.close() }
        Row { anchors { left: bk.visible ? bk.right : parent.left; leftMargin: bk.visible ? 10 : 22; verticalCenter: parent.verticalCenter } spacing: 10
            Ico { cp: 0xF075A; size: 22; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
            Txt { text: "Music"; heading: true; weight: 680; font.pixelSize: 17; anchors.verticalCenter: parent.verticalCenter } }
        Field { id: search; width: Math.min(420, parent.width - 520); anchors.centerIn: parent; hint: "Search songs, albums, artists"; onTextChanged: { mv.query = text; if (text && (mv.page === "queue" || mv.page === "album" || mv.page === "artist")) mv.go("songs"); mv.big = false; } }
        Row { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } spacing: 4
            BusyIndicator { running: Music.scanning; visible: running; width: 28; height: 28; anchors.verticalCenter: parent.verticalCenter }
            Btn { plain: true; icon: 0xF135A; tip: "Music folders"; onClicked: folders.open() }
        }
    }

    // ---- left
    Column {
        id: nav; width: 210; anchors { top: head.bottom; left: parent.left; leftMargin: 12; topMargin: 6 } spacing: 2
        Repeater {
            model: [["songs", "Songs", 0xF0387, Music.songs.length], ["albums", "Albums", 0xF0025, Music.albums.length], ["artists", "Artists", 0xF0803, Music.artists.length], ["queue", "Playing next", 0xF0CB8, Music.queue.length]]
            Rectangle {
                required property var modelData
                readonly property bool on: mv.page === modelData[0] || modelData[0] === "albums" && mv.page === "album" && !mv.artist || modelData[0] === "artists" && (mv.page === "artist" || mv.page === "album" && mv.artist)
                width: nav.width; height: 40; radius: Theme.r(20); color: on ? Theme.accentSoft : na.containsMouse ? Theme.hover : "transparent"
                Ico { id: ni; x: 14; anchors.verticalCenter: parent.verticalCenter; cp: parent.modelData[2]; size: 18; color: parent.on ? Theme.inkSoft : Theme.dim }
                Txt { anchors { left: ni.right; leftMargin: 12; verticalCenter: parent.verticalCenter } text: parent.modelData[1]; weight: parent.on ? 620 : 480; color: parent.on ? Theme.inkSoft : Theme.text }
                Txt { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: parent.modelData[3] || ""; font.pixelSize: Theme.small; color: parent.on ? Theme.inkSoft : Theme.faint }
                MouseArea { id: na; anchors.fill: parent; hoverEnabled: true; onClicked: mv.go(parent.modelData[0]) }
            }
        }
    }

    // ---- the middle
    Item {
        id: body
        anchors { top: head.bottom; bottom: player.top; left: nav.right; right: parent.right; leftMargin: 16; rightMargin: 16; bottomMargin: 8 }
        // nothing yet
        Column {
            anchors.centerIn: parent; spacing: 12; width: 380; visible: !Music.songs.length && !Music.scanning && mv.page !== "queue"
            Ico { cp: 0xF075A; size: 54; color: Theme.faint; anchors.horizontalCenter: parent.horizontalCenter }
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; heading: true; font.pixelSize: 18; weight: 650; text: "No music here yet" }
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.dim; wrapMode: Text.Wrap; text: "Songs in " + Music.folders.map(f => f.replace(/^\/home\/[^/]+/, "~")).join(", ") + " show up here. Any music file can also be opened from Files." }
            Btn { anchors.horizontalCenter: parent.horizontalCenter; label: "Add a folder"; icon: 0xF0415; onClicked: addFolder.open() }
        }
        // songs
        SongList { anchors.fill: parent; visible: mv.page === "songs"; list: mv.songs; showAlbum: true }
        // albums
        GridView {
            id: ag; anchors.fill: parent; visible: mv.page === "albums"; clip: true
            readonly property int cols: Math.max(2, Math.floor(width / 200)); cellWidth: width / cols; cellHeight: cellWidth + 56
            model: mv.albums; ScrollBar.vertical: Bar {}
            delegate: Cover { required property var modelData; width: ag.cellWidth; height: ag.cellHeight; art: modelData.cover; line1: modelData.title; line2: modelData.artist; onOpen: mv.showAlbum(modelData); onPlay: Music.play(Music.songsOf(modelData.key, "album"), 0) }
        }
        // artists
        GridView {
            id: rg; anchors.fill: parent; visible: mv.page === "artists"; clip: true
            readonly property int cols: Math.max(2, Math.floor(width / 180)); cellWidth: width / cols; cellHeight: cellWidth + 40
            model: mv.artists; ScrollBar.vertical: Bar {}
            delegate: Cover { required property var modelData; width: rg.cellWidth; height: rg.cellHeight; round: true; art: modelData.cover; line1: modelData.name; line2: modelData.count + (modelData.count === 1 ? " song" : " songs"); onOpen: mv.showArtist(modelData); onPlay: Music.play(Music.songsOf(modelData.key, "artist"), 0) }
        }
        // one album, or one artist
        Item {
            anchors.fill: parent; visible: mv.page === "album" || mv.page === "artist"
            readonly property var list: mv.page === "album" && mv.album ? Music.songsOf(mv.album.key, "album") : mv.page === "artist" && mv.artist ? Music.songsOf(mv.artist.key, "artist") : []
            Row {
                id: top; spacing: 22; y: 6
                Rectangle { width: 168; height: 168; radius: mv.page === "artist" ? 84 : Theme.r(18); color: Theme.card; clip: true
                    Image { anchors.fill: parent; source: mv.pic(mv.page === "album" ? (mv.album ? mv.album.cover : "") : (mv.artist ? mv.artist.cover : "")); sourceSize: Qt.size(336, 336); fillMode: Image.PreserveAspectCrop; asynchronous: true; layer.enabled: true; layer.effect: MultiEffect { maskEnabled: true; maskSource: albumMask } }
                    Rectangle { id: albumMask; anchors.fill: parent; radius: parent.radius; visible: false; layer.enabled: true }
                    Ico { anchors.centerIn: parent; visible: parent.children[0].status !== Image.Ready; cp: mv.page === "artist" ? 0xF0803 : 0xF0025; size: 54; color: Theme.faint } }
                Column { spacing: 6; anchors.bottom: parent.bottom
                    Txt { text: mv.page === "album" ? "Album" : "Artist"; color: Theme.dim; font.pixelSize: Theme.small; weight: 600 }
                    Txt { width: body.width - 210; text: mv.page === "album" ? (mv.album ? mv.album.title : "") : (mv.artist ? mv.artist.name : ""); heading: true; weight: 720; font.pixelSize: 30 }
                    Txt { color: Theme.dim; text: (mv.page === "album" && mv.album ? mv.album.artist + (mv.album.year ? "  ·  " + mv.album.year : "") + "  ·  " : "") + parent.parent.parent.list.length + " songs  ·  " + mv.long(parent.parent.parent.list.reduce((a, s) => a + (s.length || 0), 0)) }
                    Item { width: 1; height: 6 }
                    Row { spacing: 8
                        Btn { label: "Play"; icon: 0xF040A; on: true; onClicked: { Music.shuffle = false; Music.play(top.parent.list, 0); } }
                        Btn { label: "Shuffle"; icon: 0xF049F; onClicked: { Music.shuffle = true; Music.play(top.parent.list, Math.floor(Math.random() * top.parent.list.length)); } }
                        Btn { label: "Add to queue"; icon: 0xF0412; plain: true; onClicked: { Music.enqueue(top.parent.list); mv.win.toast("Added " + top.parent.list.length + " songs to the queue"); } } }
                }
            }
            SongList { anchors { top: top.bottom; topMargin: 18; left: parent.left; right: parent.right; bottom: parent.bottom } list: parent.list; showAlbum: mv.page === "artist"; numbered: mv.page === "album" }
        }
        // the queue
        Item {
            anchors.fill: parent; visible: mv.page === "queue"
            Row { id: qh; spacing: 8; y: 4
                Txt { text: "Playing next"; heading: true; weight: 700; font.pixelSize: 22; height: 36 }
                Btn { label: "Clear"; plain: true; visible: Music.queue.length > 0; onClicked: Music.clearQueue() } }
            Txt { anchors.centerIn: parent; visible: !Music.queue.length; color: Theme.dim; text: "Nothing's playing. Pick a song, or double-click one." }
            ListView {
                id: ql; anchors { top: qh.bottom; topMargin: 10; left: parent.left; right: parent.right; bottom: parent.bottom } clip: true
                model: Music.queue; ScrollBar.vertical: Bar {}
                delegate: Rectangle {
                    id: qr; required property var modelData; required property int index
                    readonly property bool now: index === Music.index
                    width: ql.width; height: 52; radius: Theme.r(14); color: now ? Theme.accentSoft : qa.containsMouse ? Theme.hover : "transparent"
                    Thumb { id: qt; x: 8; anchors.verticalCenter: parent.verticalCenter; art: qr.modelData.cover }
                    Column { anchors { left: qt.right; leftMargin: 12; right: qx.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        Txt { width: parent.width; text: qr.modelData.title; weight: 560; color: qr.now ? Theme.inkSoft : Theme.text }
                        Txt { width: parent.width; text: qr.modelData.artist || ""; font.pixelSize: Theme.small; color: qr.now ? Theme.inkSoft : Theme.dim } }
                    MouseArea { id: qa; anchors.fill: parent; hoverEnabled: true; onDoubleClicked: Music.jump(qr.index) }
                    Row { id: qx; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } spacing: 2; opacity: qa.containsMouse || qr.now ? 1 : 0
                        Btn { plain: true; implicitHeight: 32; icon: 0xF0143; tip: "Earlier"; enabled: qr.index > 0; onClicked: Music.moveTo(qr.index, qr.index - 1) }
                        Btn { plain: true; implicitHeight: 32; icon: 0xF0140; tip: "Later"; enabled: qr.index < Music.queue.length - 1; onClicked: Music.moveTo(qr.index, qr.index + 1) }
                        Btn { plain: true; implicitHeight: 32; icon: 0xF0156; tip: "Take out"; onClicked: Music.removeAt(qr.index) } }
                }
            }
        }
    }

    // ---- what's playing, big
    Item {
        id: bigView
        anchors { top: head.bottom; bottom: player.top; left: parent.left; right: parent.right }
        visible: opacity > 0; opacity: mv.big ? 1 : 0; z: 2
        Behavior on opacity { NumberAnimation { duration: Theme.normal } }
        Rectangle { anchors.fill: parent; color: Theme.bg }
        Image { id: blurSrc; anchors.fill: parent; source: mv.pic(Music.song.cover || ""); sourceSize: Qt.size(64, 64); fillMode: Image.PreserveAspectCrop; visible: false }
        MultiEffect { anchors.fill: parent; source: blurSrc; blurEnabled: true; blur: 1; blurMax: 64; opacity: 0.45; saturation: 0.2; visible: blurSrc.status === Image.Ready }
        Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: Theme.alpha(Theme.bg, 0.2) } GradientStop { position: 1; color: Theme.alpha(Theme.bg, 0.85) } } }
        Row {
            anchors.centerIn: parent; spacing: 56
            Column {
                spacing: 18; anchors.verticalCenter: parent.verticalCenter
                Rectangle {
                    width: Math.min(420, bigView.height - 160); height: width; radius: Theme.r(26); color: Theme.card
                    Image { id: bc; anchors.fill: parent; source: mv.pic(Music.song.cover || ""); sourceSize: Qt.size(840, 840); fillMode: Image.PreserveAspectCrop; asynchronous: true; layer.enabled: true; layer.effect: MultiEffect { maskEnabled: true; maskSource: bigMask; shadowEnabled: false } }
                    Rectangle { id: bigMask; anchors.fill: parent; radius: parent.radius; visible: false; layer.enabled: true }
                    Ico { anchors.centerIn: parent; visible: bc.status !== Image.Ready; cp: 0xF0387; size: 90; color: Theme.faint }
                    scale: Music.playing ? 1 : 0.94; Behavior on scale { NumberAnimation { duration: 500; easing.type: Easing.OutBack } }
                }
                Txt { width: parent.children[0].width; horizontalAlignment: Text.AlignHCenter; text: Music.song.title || "Nothing playing"; heading: true; weight: 720; font.pixelSize: 24 }
                Txt { width: parent.children[0].width; horizontalAlignment: Text.AlignHCenter; color: Theme.dim; text: [Music.song.artist, Music.song.album].filter(x => x).join("  ·  ") }
            }
            // the words, following the song when they're timed
            Item {
                width: Math.min(520, bigView.width - 560); height: bigView.height - 80; anchors.verticalCenter: parent.verticalCenter
                visible: width > 200
                readonly property bool timed: Music.lyrics.length > 0 && Music.lyrics[Music.lyrics.length - 1].t >= 0
                readonly property int cur: { if (!timed) return -1; let i = -1; for (let k = 0; k < Music.lyrics.length; ++k) { if (Music.lyrics[k].t >= 0 && Music.lyrics[k].t <= Music.position + 0.25) i = k; } return i; }
                Txt { anchors.centerIn: parent; visible: !Music.lyrics.length; color: Theme.faint; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                    text: Music.song.title ? "No words for this song. A .lrc file with the same name next to it shows here, timed." : "" }
                ListView {
                    id: lyr; anchors.fill: parent; clip: true; model: Music.lyrics; spacing: 14; interactive: !parent.timed
                    currentIndex: parent.cur; highlightRangeMode: parent.timed ? ListView.StrictlyEnforceRange : ListView.NoHighlightRange; highlightMoveDuration: 450
                    preferredHighlightBegin: height / 2 - 24; preferredHighlightEnd: height / 2 + 24
                    delegate: Txt {
                        required property var modelData; required property int index
                        readonly property bool now: index === lyr.parent.cur
                        width: lyr.width; wrapMode: Text.Wrap; elide: Text.ElideNone; text: modelData.text || "♪"
                        font.pixelSize: lyr.parent.timed ? 24 : 18; weight: lyr.parent.timed ? 700 : 480
                        color: !lyr.parent.timed ? Theme.text : now ? Theme.text : Theme.alpha(Theme.text, index < lyr.parent.cur ? 0.35 : 0.5)
                        scale: now ? 1.04 : 1; transformOrigin: Item.Left; Behavior on scale { NumberAnimation { duration: 250 } }
                        MouseArea { anchors.fill: parent; enabled: modelData.t >= 0; onClicked: Music.seek(modelData.t) }
                    }
                }
            }
        }
    }

    // ---- the player, along the bottom
    Rectangle {
        id: player
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
        height: Music.index >= 0 ? 84 : 0; visible: height > 0; radius: Theme.r(24); color: Theme.solidCard; z: 4; clip: true
        Behavior on height { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        Item {
            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } width: Math.min(340, parent.width * 0.28); height: 60
            Thumb { id: pt; size: 60; art: Music.song.cover || ""; anchors.verticalCenter: parent.verticalCenter }
            Column { anchors { left: pt.right; leftMargin: 12; right: parent.right; verticalCenter: parent.verticalCenter } spacing: 2
                Txt { width: parent.width; text: Music.song.title || ""; weight: 650 }
                Txt { width: parent.width; text: Music.song.artist || ""; font.pixelSize: Theme.small; color: Theme.dim } }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: mv.big = !mv.big }
        }
        Column {
            anchors.centerIn: parent; width: Math.min(560, parent.width * 0.42); spacing: 4
            Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                Btn { plain: !Music.shuffle; on: Music.shuffle; icon: 0xF049F; implicitHeight: 34; tip: "Shuffle"; onClicked: Music.shuffle = !Music.shuffle }
                Btn { plain: true; icon: 0xF04AE; implicitHeight: 38; iconSize: 22; tip: "The one before (Ctrl ←)"; onClicked: Music.previous() }
                Btn { on: true; icon: Music.playing ? 0xF03E4 : 0xF040A; implicitHeight: 42; iconSize: 24; tip: "Play or pause (Space)"; onClicked: Music.toggle() }
                Btn { plain: true; icon: 0xF04AD; implicitHeight: 38; iconSize: 22; tip: "The next one (Ctrl →)"; onClicked: Music.next() }
                Btn { plain: Music.repeat === "off"; on: !plain; icon: Music.repeat === "one" ? 0xF0458 : 0xF0456; implicitHeight: 34; tip: Music.repeat === "off" ? "Repeat" : Music.repeat === "all" ? "Repeating all" : "Repeating this song"
                    onClicked: Music.repeat = Music.repeat === "off" ? "all" : Music.repeat === "all" ? "one" : "off" }
            }
            Item { width: parent.width; height: 16
                Txt { id: t0; width: 40; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 11; color: Theme.dim; text: mv.clock(Music.position); horizontalAlignment: Text.AlignRight }
                Item { id: pl; anchors { left: t0.right; right: t1.left; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter } height: 16
                    readonly property real d: Math.max(0.001, Music.duration || Music.song.length || 0)
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: pa.containsMouse ? 6 : 4; radius: 3; color: Theme.alpha(Theme.text, 0.16)
                        Rectangle { width: Math.min(1, Music.position / pl.d) * parent.width; height: parent.height; radius: 3; color: Theme.accent } }
                    MouseArea { id: pa; anchors.fill: parent; hoverEnabled: true; onClicked: (m) => Music.seek(m.x / width * pl.d); onPositionChanged: (m) => { if (pressed) Music.seek(Math.max(0, Math.min(1, m.x / width)) * pl.d); } } }
                Txt { id: t1; width: 40; anchors { right: parent.right; verticalCenter: parent.verticalCenter } font.pixelSize: 11; color: Theme.dim; text: mv.clock(Music.duration || Music.song.length) }
            }
        }
        Row { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } spacing: 4
            Btn { plain: !mv.big; on: mv.big; icon: 0xF0370; tip: "Words and big cover (L)"; onClicked: mv.big = !mv.big }
            Btn { plain: mv.page !== "queue" || mv.big; on: !plain; icon: 0xF0CB8; tip: "Playing next"; onClicked: mv.go("queue") }
            Btn { plain: true; icon: Music.volume === 0 ? 0xF0581 : Music.volume < 50 ? 0xF0580 : 0xF057E; tip: "Sound"; onClicked: Music.volume = Music.volume > 0 ? 0 : 70 }
            Slider { id: mvol; width: 100; height: 36; from: 0; to: 100; value: Music.volume; onMoved: Music.volume = value
                background: Rectangle { x: mvol.leftPadding; y: mvol.topPadding + mvol.availableHeight / 2 - 2; width: mvol.availableWidth; height: 4; radius: 2; color: Theme.cardHi; Rectangle { width: mvol.visualPosition * parent.width; height: 4; radius: 2; color: Theme.text } }
                handle: Rectangle { x: mvol.leftPadding + mvol.visualPosition * (mvol.availableWidth - width); y: mvol.topPadding + mvol.availableHeight / 2 - 7; width: 14; height: 14; radius: 7; color: Theme.text } }
        }
    }

    // ---- pieces
    component Thumb: Rectangle {
        property string art; property int size: 40
        width: size; height: size; radius: Theme.r(size / 5); color: Theme.card; clip: true
        Image { id: ti; anchors.fill: parent; source: mv.pic(parent.art); sourceSize: Qt.size(parent.size * 2, parent.size * 2); fillMode: Image.PreserveAspectCrop; asynchronous: true; visible: false }
        MultiEffect { anchors.fill: parent; source: ti; maskEnabled: true; maskSource: tm; visible: ti.status === Image.Ready }
        Rectangle { id: tm; anchors.fill: parent; radius: parent.radius; visible: false; layer.enabled: true }
        Ico { anchors.centerIn: parent; visible: ti.status !== Image.Ready; cp: 0xF0387; size: parent.size * 0.45; color: Theme.faint }
    }
    component Cover: Item {
        id: cv
        property string art; property string line1; property string line2; property bool round: false
        signal open(); signal play()
        Rectangle {
            id: cbox; x: 8; y: 8; width: parent.width - 16; height: width; radius: cv.round ? width / 2 : Theme.r(18); color: Theme.card
            scale: ca.pressed ? 0.97 : ca.containsMouse ? 1.02 : 1; Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Image { id: ci; anchors.fill: parent; source: mv.pic(cv.art); sourceSize: Qt.size(400, 400); fillMode: Image.PreserveAspectCrop; asynchronous: true; visible: false }
            MultiEffect { anchors.fill: parent; source: ci; maskEnabled: true; maskSource: cm; visible: ci.status === Image.Ready }
            Rectangle { id: cm; anchors.fill: parent; radius: parent.radius; visible: false; layer.enabled: true }
            Ico { anchors.centerIn: parent; visible: ci.status !== Image.Ready; cp: cv.round ? 0xF0803 : 0xF0025; size: parent.width * 0.3; color: Theme.faint }
            MouseArea { id: ca; anchors.fill: parent; hoverEnabled: true; onClicked: cv.open() }
            Btn { anchors { right: parent.right; bottom: parent.bottom; margins: cv.round ? parent.width * 0.12 : 10 } on: true; implicitHeight: 44; icon: 0xF040A; iconSize: 22; tip: "Play"
                opacity: ca.containsMouse || hovered ? 1 : 0; property bool hovered: false; Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                onClicked: cv.play() }
        }
        Txt { anchors { top: cbox.bottom; topMargin: 8; left: cbox.left; right: cbox.right } horizontalAlignment: cv.round ? Text.AlignHCenter : Text.AlignLeft; text: cv.line1; weight: 620 }
        Txt { anchors { top: cbox.bottom; topMargin: 28; left: cbox.left; right: cbox.right } horizontalAlignment: cv.round ? Text.AlignHCenter : Text.AlignLeft; text: cv.line2; font.pixelSize: Theme.small; color: Theme.dim }
    }
    component SongList: ListView {
        id: sl
        property var list: []; property bool showAlbum: true; property bool numbered: false
        clip: true; model: list; ScrollBar.vertical: Bar {}
        delegate: Rectangle {
            id: sr; required property var modelData; required property int index
            readonly property bool now: Music.song.path === modelData.path
            width: sl.width; height: 52; radius: Theme.r(14); color: sa.containsMouse ? Theme.hover : "transparent"
            Txt { id: sn; x: 6; width: 30; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; visible: sl.numbered; text: sr.modelData.track || ""; color: sr.now ? Theme.accent : Theme.faint; font.pixelSize: Theme.small }
            Thumb { id: st; x: sl.numbered ? 48 : 8; anchors.verticalCenter: parent.verticalCenter; art: sr.modelData.cover; visible: !sl.numbered }
            Ico { anchors.centerIn: st; visible: sr.now; cp: Music.playing ? 0xF057E : 0xF03E4; size: 18; color: Theme.accent; z: 2 }
            Column { anchors { left: sl.numbered ? sn.right : st.right; leftMargin: 14; right: alb.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                Txt { width: parent.width; text: sr.modelData.title; weight: 560; color: sr.now ? Theme.accent : Theme.text }
                Txt { width: parent.width; text: sr.modelData.artist || "Unknown artist"; font.pixelSize: Theme.small; color: Theme.dim } }
            Txt { id: alb; anchors { right: len.left; rightMargin: 16; verticalCenter: parent.verticalCenter } width: sl.showAlbum ? Math.min(280, sl.width * 0.3) : 0; visible: sl.showAlbum; text: sr.modelData.album || ""; color: Theme.dim; font.pixelSize: Theme.small }
            Txt { id: len; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } width: 44; horizontalAlignment: Text.AlignRight; text: mv.clock(sr.modelData.length); color: Theme.faint; font.pixelSize: Theme.small }
            MouseArea { id: sa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                onDoubleClicked: (m) => { if (m.button === Qt.LeftButton) { Music.shuffle = false; Music.play(sl.list, sr.index); } }
                onClicked: (m) => { if (m.button === Qt.RightButton) { songMenu.song = sr.modelData; songMenu.list = sl.list; songMenu.at = sr.index; songMenu.popup(); } } }
        }
    }
    Pop { id: songMenu; property var song: ({}); property var list: []; property int at: 0
        Act { text: "Play"; cp: 0xF040A; onTriggered: Music.play(songMenu.list, songMenu.at) }
        Act { text: "Play next"; cp: 0xF0411; onTriggered: Music.playNext([songMenu.song]) }
        Act { text: "Add to queue"; cp: 0xF0412; onTriggered: Music.enqueue([songMenu.song]) }
        Sep {}
        Act { text: "Go to the album"; cp: 0xF0025; enabled: !!songMenu.song.albumKey; onTriggered: { const a = Music.albums.find(x => x.key === songMenu.song.albumKey); if (a) { mv.artist = null; mv.showAlbum(a); } } }
        Act { text: "Show in Files"; cp: 0xF0256; onTriggered: Sys.newWindow(songMenu.song.path.slice(0, songMenu.song.path.lastIndexOf("/"))) }
    }
    Sheet {
        id: folders; title: "Music folders"
        Txt { width: parent.width; wrapMode: Text.Wrap; color: Theme.dim; text: "Songs in these folders, and folders inside them, are in the library." }
        Repeater { model: Music.folders
            Rectangle { required property string modelData; width: parent.width; height: 44; radius: Theme.r(14); color: Theme.card
                Ico { id: fi; x: 12; anchors.verticalCenter: parent.verticalCenter; cp: 0xF135A; color: Theme.dim }
                Txt { anchors { left: fi.right; leftMargin: 10; right: fx.left; verticalCenter: parent.verticalCenter } text: modelData.replace(/^\/home\/[^/]+/, "~"); elide: Text.ElideMiddle }
                Btn { id: fx; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } implicitHeight: 32; plain: true; icon: 0xF0156; tip: "Leave out"; onClicked: Music.removeFolder(modelData) } } }
        buttons: [
            Btn { label: "Look again"; icon: 0xF0450; plain: true; onClicked: Music.rescan() },
            Btn { label: "Add a folder"; icon: 0xF0415; onClicked: addFolder.open() },
            Btn { label: "Done"; on: true; onClicked: folders.close() }
        ]
    }
    FolderDialog { id: addFolder; onAccepted: Music.addFolder(Sys.local([selectedFolder])[0]) }
}
