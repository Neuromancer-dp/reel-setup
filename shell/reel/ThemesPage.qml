import QtQuick
import Quickshell
import Quickshell.Widgets
import qs
import qs.parts

// Settings > Themes
Column {
    id: page
    width: parent ? parent.width : 0
    spacing: 20
    readonly property var cfg: Ui.cfg

    // a strip of buttons that wraps
    component Picks: Flow {
        id: ps
        property var options: []
        property var value
        property bool faces: false      // write each label in the font it stands for
        signal picked(var v)
        x: 18; width: parent.width - 36; spacing: 6
        Repeater {
            model: ps.options
            Rectangle {
                id: pk
                required property var modelData
                readonly property bool on: ps.value === modelData[0]
                width: pl.implicitWidth + 28; height: 36; radius: Theme.r(on ? 18 : 10)
                color: on ? Theme.accent : pm.containsMouse ? Theme.cardHi : Theme.alpha(Theme.cardHi, 0.55)
                Txt { id: pl; anchors.centerIn: parent; text: pk.modelData[1]; weight: 620; font.pixelSize: ps.faces ? 15 : 13; font.family: ps.faces && pk.modelData[0] ? pk.modelData[0] : Theme.font; color: pk.on ? Theme.inkAccent : Theme.text }
                MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ps.picked(pk.modelData[0]) }
            }
        }
    }

    Seg { options: [["looks", "Looks"], ["mix", "Mix your own"], ["palettes", "Palettes"], ["make", "Make a palette"]]; value: Themes.tab; onPicked: (v) => Themes.tab = v }

    // --- looks
    Section {
        visible: Themes.tab === "looks"
        Item {
            width: parent.width; height: shelf.implicitHeight + 16
            Grid {
                id: shelf
                x: 14; y: 6; columns: 3; spacing: 12
                readonly property real cell: (parent.width - 28 - 24) / 3
                Repeater {
                    model: Themes.myLooks.concat(Themes.looks)
                    ClippingRectangle {
                        id: lk
                        required property var modelData
                        readonly property bool own: modelData.id.startsWith("mine-")
                        readonly property bool on: page.cfg.look === modelData.id
                        readonly property var sp: Themes.spec(Themes.find(modelData.set.theme), modelData.set.themeAccent) || { bg: "#101216", fg: "#ffffff", accent: String(Theme.accent), warm: String(Theme.warm) }
                        width: shelf.cell; height: 142; color: sp.bg
                        radius: Math.min(24, 18 * modelData.set.shape + 2)
                        border.width: on ? 3 : 1; border.color: on ? Theme.accent : Theme.alpha(Theme.text, 0.12)
                        Image { visible: lk.modelData.set.theme === "" || lk.own; anchors.fill: parent; source: visible ? Ui.fileUrl(lk.modelData.wall || Theme.wallpaper) : ""; sourceSize.width: 400; fillMode: Image.PreserveAspectCrop; asynchronous: true; opacity: 0.55 }
                        Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: Theme.alpha(Qt.color(lk.sp.accent), 0.24) } GradientStop { position: 1; color: Theme.alpha(Qt.color(lk.sp.warm), 0.05) } } }
                        Fall { anchors.fill: parent; kind: lk.modelData.set.effect; amount: kind === "code" ? 12 : kind === "rain" || kind === "stars" || kind === "snow" ? 16 : 8; running: lm.containsMouse; t: 3; a: lk.sp.accent; b: lk.sp.warm; opacity: 0.75 }
                        Column { x: 16; y: 14; spacing: 1; width: parent.width - 32
                            Text { width: parent.width; elide: Text.ElideRight; text: lk.modelData.name; color: lk.sp.fg; font.family: lk.modelData.set.headFont || Theme.font; font.pixelSize: 21; font.weight: Font.Bold; textFormat: Text.PlainText }
                            Txt { width: parent.width; text: lk.modelData.info; font.pixelSize: 12; color: lk.sp.fg; opacity: 0.72 } }
                        // a tiny strip in its colours
                        Rectangle {
                            anchors { left: parent.left; bottom: parent.bottom; margins: 14 } width: 128; height: 28; radius: 14 * Math.min(1, lk.modelData.set.shape)
                            color: Theme.alpha(Qt.color(lk.sp.fg), 0.13)
                            Row { x: 9; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                                Rectangle { width: 34; height: 12; radius: 6 * Math.min(1, lk.modelData.set.shape); color: lk.sp.accent }
                                Repeater { model: [lk.sp.warm, lk.sp.fg, lk.sp.fg]; Rectangle { required property var modelData; required property int index; width: 12; height: 12; radius: 6 * Math.min(1, lk.modelData.set.shape); color: modelData; opacity: index ? 0.45 : 1 } } }
                        }
                        MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Themes.setLook(lk.modelData) }
                        Rectangle { visible: lk.on; anchors { right: parent.right; bottom: parent.bottom; margins: 14 } width: 28; height: 28; radius: 14; color: lk.sp.accent; Ico { anchors.centerIn: parent; cp: 0xF012C; size: 16; color: lk.sp.bg } }
                        Btn { visible: lk.own && lm.containsMouse || dl.hov; id: dl; property bool hov: hh.hovered; HoverHandler { id: hh } icon: 0xF0A7A; implicitHeight: 32; iconSize: 15; anchors { right: parent.right; top: parent.top; margins: 10 } onClicked: Themes.removeLook(lk.modelData.id) }
                    }
                }
            }
        }
        Opt { name: "Keep what you have now"; info: "Saves colours, shapes, headings, effect and wallpaper as your own look"
            Field { id: ln; width: 190; implicitHeight: 40; color: Theme.cardHi; icon: 0xF03EB; hint: "Name it"; onAccepted: sv.go() }
            Btn { id: sv; label: "Save"; on: true; function go() { Themes.saveLook(ln.text); ln.text = ""; } onClicked: go() } }
    }

    // --- fine tuning
    Section {
        visible: Themes.tab === "mix"
        Opt { name: "Colours"; info: page.cfg.anime && page.cfg.animeColour !== "wall" ? "Anime mode's palette is on top right now. Picking a theme replaces it." : Themes.current ? Themes.current.name : "From your wallpaper"
            Repeater {
                model: Themes.current && Themes.current.c ? [8, 9, 10, 11, 12, 13, 14] : []
                Rectangle { id: ac; required property var modelData; readonly property bool on: (page.cfg.themeAccent >= 8 ? page.cfg.themeAccent : Themes.current.a) === modelData
                    width: 30; height: 30; radius: Theme.r(15); color: Themes.current.c[modelData]; border.width: on ? 3 : 0; border.color: Theme.text; scale: am.containsMouse ? 1.15 : 1; Behavior on scale { NumberAnimation { duration: 120 } }
                    MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Themes.useAccent(ac.modelData) } }
            }
            Btn { visible: page.cfg.theme !== ""; label: "Use wallpaper"; icon: 0xF02E9; color: Theme.cardHi; onClicked: Themes.use("") }
        }
        Opt { name: "Tint the wallpaper"; info: "Shifts your picture towards the theme's colours. The file itself isn't touched."; enabled: page.cfg.theme !== ""; opacity: enabled ? 1 : 0.4
            Seg { options: [[0, "Off"], [45, "Soft"], [80, "Strong"]]; value: page.cfg.tint; onPicked: (v) => { page.cfg.tint = v; Ui.recolour(); } } }
        Opt { name: "Shape"; info: "Corners of panels, buttons and windows"
            Seg { options: [[0, "Sharp"], [0.45, "Crisp"], [1, "Round"], [1.25, "Bubbly"]]; value: page.cfg.shape; onPicked: (v) => { page.cfg.shape = v; page.cfg.corner = Math.round(16 * v); } } }
        Opt { name: "Headings"; info: Anime.pop ? "Anime mode's manga font is on top right now" : "" }
        Picks { faces: true; options: Themes.fonts; value: page.cfg.headFont; onPicked: (v) => page.cfg.headFont = v }
        Opt { name: "Desktop effect"; info: Anime.petals ? "Anime mode's petals are on top right now" : "Stops when windows cover the desktop" }
        Picks { options: Themes.effects; value: page.cfg.effect; onPicked: (v) => page.cfg.effect = v }
        Item { width: 1; height: 10 }
    }

    // --- palette maker
    Section {
        id: maker
        visible: Themes.tab === "make"
        property var draft: ({ id: "", name: "", bg: "#17142a", fg: "#e8e3ff", accent: "#b7a3ff", warm: "#ffa8cf" })
        property string slot: "accent"
        function put(k, v) { let d = Object.assign({}, draft); d[k] = v; draft = d; }
        function load(d) { draft = Object.assign({ id: "", name: "" }, d); nm.text = draft.name; }
        function surprise() {
            let h = Math.random(), dark = Math.random() < 0.7, x = (a) => (h + a + 1) % 1, j = Math.random() * 0.16 - 0.08, far = [0.33, 0.5, 0.42, 0.12][Math.floor(Math.random() * 4)], H = (a, s, l) => Anime.hex(Qt.hsla(a, s, l, 1));
            load(dark ? { bg: H(h, 0.35, 0.09), fg: H(h, 0.3, 0.91), accent: H(x(j), 0.82, 0.7), warm: H(x(far), 0.75, 0.72) } : { bg: H(h, 0.55, 0.95), fg: H(h, 0.35, 0.18), accent: H(x(j), 0.65, 0.44), warm: H(x(far), 0.6, 0.45) });
        }
        // any text with colour codes in it, such as a coolors.co link
        function paste(s) {
            let c = (s.match(/[0-9a-f]{6}/ig) || []).map(v => "#" + v.toLowerCase());
            if (c.length < 2) return false;
            let l = c.slice().sort((a, b) => Themes.lum(a) - Themes.lum(b)), bg = l[0], fg = l[l.length - 1];
            if (Themes.lum(bg) > 0.22) bg = Anime.hex(Qt.darker(bg, 1 + Themes.lum(bg) * 5));
            if (Themes.lum(fg) < 0.75) fg = Anime.hex(Qt.lighter(fg, 1.5));
            let mid = l.slice(1, -1).sort((a, b) => Qt.color(b).hsvSaturation * Qt.color(b).hsvValue - Qt.color(a).hsvSaturation * Qt.color(a).hsvValue);
            load({ bg: bg, fg: fg, accent: mid[0] || l[l.length - 1], warm: mid[1] || mid[0] || l[0] });
            return true;
        }
        Item {
            width: parent.width; height: 292
            Picker { id: pick; x: 18; y: 8; width: 270; height: 224; color: maker.draft[maker.slot]; onPicked: (h) => maker.put(maker.slot, h) }
            Field { x: 18; y: 242; width: 270; implicitHeight: 40; color: Theme.cardHi; icon: 0xF0423; hint: "Hex code"; text: maker.draft[maker.slot]; input.onTextEdited: { let t = "#" + input.text.replace("#", ""); if (/^#[0-9a-f]{6}$/i.test(t)) maker.put(maker.slot, t.toLowerCase()); } }
            Column {
                x: 308; y: 8; width: parent.width - x - 18; spacing: 10
                Row { spacing: 8
                    Repeater { model: [["bg", "Background"], ["fg", "Text"], ["accent", "Accent"], ["warm", "Second"]]
                        Rectangle { id: sl; required property var modelData; readonly property bool on: maker.slot === modelData[0]
                            width: (maker.width - 326 - 24) / 4; height: 44; radius: Theme.r(16); color: on ? Theme.accentSoft : Theme.cardHi
                            Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: Theme.r(11); color: maker.draft[sl.modelData[0]]; border.width: 1; border.color: Theme.alpha(Theme.text, 0.3) }
                            Txt { x: 37; width: parent.width - 39; height: parent.height; text: sl.modelData[1]; font.pixelSize: 11; weight: 620; color: sl.on ? Theme.inkSoft : Theme.text }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: maker.slot = sl.modelData[0] } } } }
                // live preview
                Rectangle { width: parent.width; height: 122; radius: Theme.r(20); color: maker.draft.bg; border.width: 1; border.color: Theme.alpha(Theme.text, 0.12)
                    Column { x: 18; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                        Txt { text: maker.draft.name || "This is your palette"; round: 100; font.pixelSize: 21; weight: 720; color: maker.draft.fg }
                        Txt { text: "Easy to read, hopefully"; font.pixelSize: 13; color: maker.draft.fg; opacity: 0.7 }
                        Item { width: 1; height: 6 }
                        Row { spacing: 8
                            Rectangle { width: 84; height: 30; radius: Theme.r(15); color: maker.draft.accent; Txt { anchors.centerIn: parent; text: "Button"; font.pixelSize: 12; weight: 680; color: Themes.lum(maker.draft.accent) > 0.5 ? "#141414" : "#ffffff" } }
                            Rectangle { width: 120; height: 10; radius: Theme.r(5); anchors.verticalCenter: parent.verticalCenter; color: Theme.alpha(Qt.color(maker.draft.fg), 0.16); Rectangle { width: 74; height: 10; radius: Theme.r(5); color: maker.draft.warm } } } } }
                Row { spacing: 8
                    Btn { icon: 0xF049D; label: "Surprise me"; color: Theme.cardHi; onClicked: maker.surprise() }
                    Btn { icon: 0xF0301; label: "Use current"; color: Theme.cardHi; onClicked: maker.load({ bg: Anime.hex(Theme.surface), fg: Anime.hex(Theme.text), accent: Anime.hex(Theme.accent), warm: Anime.hex(Theme.warm) }) }
                    Btn { icon: 0xF04E1; label: "Flip"; color: Theme.cardHi; onClicked: { let d = maker.draft; maker.load(Object.assign({}, d, { bg: d.fg, fg: d.bg })); } } }
                Row { spacing: 8
                    Field { id: nm; width: 180; implicitHeight: 40; color: Theme.cardHi; icon: 0xF03EB; hint: "Name"; input.onTextEdited: maker.put("name", text) }
                    Btn { label: maker.draft.id ? "Save changes" : "Save and use"; on: true; onClicked: maker.load(Themes.savePalette(maker.draft)) }
                    Btn { visible: maker.draft.id !== ""; label: "New"; color: Theme.cardHi; onClicked: maker.load({ bg: maker.draft.bg, fg: maker.draft.fg, accent: maker.draft.accent, warm: maker.draft.warm }) } }
            }
        }
        Opt { name: "Paste colours"; info: "A coolors.co link, or any text with hex codes in it"
            Field { id: ps; width: 300; implicitHeight: 40; color: Theme.cardHi; icon: 0xF0192; hint: "coolors.co/…"; input.onTextChanged: if (input.text !== "" && maker.paste(input.text)) Qt.callLater(() => ps.text = "") } }
    }

    // --- library
    Section {
        id: lib
        visible: Themes.tab === "palettes"
        property string kind: "all"
        property int most: 40
        readonly property var found: {
            let q = pf.text.trim().toLowerCase();
            let l = kind === "mine" ? Themes.mine : Themes.all;
            return l.filter(p => (q === "" || p.name.toLowerCase().indexOf(q) >= 0 || p.id.indexOf(q) >= 0) && (kind === "all" || kind === "mine" || Themes.isDark(p) === (kind === "dark")));
        }
        onFoundChanged: most = 40
        Item { width: parent.width; height: 56
            Field { id: pf; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 280; implicitHeight: 40; color: Theme.cardHi; hint: "Search " + Themes.all.length + " palettes" }
            Seg { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } options: [["all", "All"], ["dark", "Dark"], ["light", "Light"], ["mine", "Yours"]]; value: lib.kind; onPicked: (v) => lib.kind = v } }
        Item {
            width: parent.width; height: Math.max(wallet.implicitHeight, 60) + 14
            Txt { visible: lib.found.length === 0; anchors.centerIn: parent; text: lib.kind === "mine" && pf.text === "" ? "Palettes you make show up here" : "Nothing by that name"; color: Theme.dim }
            Grid {
                id: wallet
                x: 14; y: 6; columns: 4; spacing: 10
                readonly property real cell: (parent.width - 28 - 30) / 4
                Repeater {
                    model: lib.found.slice(0, lib.most)
                    Rectangle {
                        id: pt
                        required property var modelData
                        readonly property var sp: Themes.spec(modelData, -1)
                        readonly property bool on: page.cfg.theme === modelData.id
                        width: wallet.cell; height: 82; radius: Theme.r(18); color: sp.bg
                        border.width: on ? 3 : 1; border.color: on ? Theme.accent : Theme.alpha(Theme.text, 0.12)
                        Txt { x: 14; y: 12; width: parent.width - 28; text: pt.modelData.name; font.pixelSize: 13; weight: 660; color: pt.sp.fg }
                        Row { x: 14; anchors { bottom: parent.bottom; bottomMargin: 14 } spacing: 5
                            Repeater { model: pt.modelData.c ? pt.modelData.c.slice(8, 15) : [pt.sp.accent, pt.sp.warm, pt.sp.fg]; Rectangle { required property var modelData; width: 16; height: 16; radius: Theme.r(8); color: modelData } } }
                        MouseArea { id: ptm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Themes.use(pt.modelData.id) }
                        Row { visible: pt.modelData.id.startsWith("mine-"); spacing: 4; anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
                            Btn { icon: 0xF03EB; implicitHeight: 28; iconSize: 13; onClicked: { maker.load(pt.modelData); maker.slot = "accent"; Themes.tab = "make"; } }
                            Btn { icon: 0xF0A7A; implicitHeight: 28; iconSize: 13; onClicked: Themes.removePalette(pt.modelData.id) } }
                    }
                }
            }
        }
        Item { visible: lib.found.length > lib.most; width: parent.width; height: 56; Btn { anchors.centerIn: parent; label: "Show more (" + (lib.found.length - lib.most) + " left)"; color: Theme.cardHi; onClicked: lib.most += 60 } }
    }
}
