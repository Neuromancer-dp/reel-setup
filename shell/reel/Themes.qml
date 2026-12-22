pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Palettes and complete looks. Ui.cfg.theme is "" (follow the wallpaper), a library id, or one of the user's own.
Singleton {
    id: root
    readonly property var cfg: Ui.cfg
    property string tab: "looks"
    property var library: []       // base16 schemes from tinted-theming: { id, name, dark, f, a, w, c[16] }; f is the text, a and w the accents
    FileView { path: Quickshell.shellPath("assets/palettes.json"); blockLoading: true; onLoaded: root.library = JSON.parse(text()) }

    // Reel's own: background, text, accent, second accent
    readonly property var originals: [
        ["oled", "Midnight OLED", "#000000", "#f2f2f2", "#ffffff", "#9aa0a6"], ["paper", "Ink on paper", "#f6f1e7", "#26221d", "#b3392f", "#3d5a80"], ["deepsea", "Deep sea", "#04141f", "#d3f0f5", "#37d5d6", "#ff9e7a"],
        ["bubblegum", "Bubblegum", "#ffeaf4", "#5a2445", "#e8408f", "#2f8fd0"], ["synthwave", "Synthwave sunset", "#1a0b2e", "#f8e6ff", "#ff4fa3", "#33e1ff"], ["unit01", "Unit 01", "#160f26", "#e9e3f7", "#8be04e", "#a56bff"],
        ["emberglow", "Emberglow", "#160b08", "#f9e4d6", "#ff7a3c", "#ffc857"], ["cde", "Grey desktop", "#c3c7cb", "#000000", "#000082", "#008080"], ["matcha", "Matcha latte", "#f1f4e4", "#2e3a24", "#5f8b3c", "#a8683a"], ["lavender", "Lavender haze", "#17142a", "#e8e3ff", "#b7a3ff", "#ffa8cf"],
        ["mint", "Mint chip", "#0f1d1a", "#dcf5ec", "#6fe3b8", "#c98f6b"], ["peach", "Peach fuzz", "#fff1e8", "#4a2c22", "#e0673d", "#b0508a"], ["aurora", "Aurora", "#0a1620", "#e0f3f1", "#5ff0b0", "#b18cff"],
        ["blackgold", "Black and gold", "#0e0c08", "#f3ead4", "#e2b64a", "#c7855a"], ["blueprint", "Blueprint", "#0b2a5b", "#e8f1ff", "#8fd0ff", "#ffd479"], ["cherrycola", "Cherry cola", "#1c0a0e", "#fbe3e4", "#ff4d5e", "#e8a15c"], ["cottoncandy", "Cotton candy", "#eef4ff", "#2f3558", "#5b7cf0", "#e666a8"]]
        .map(o => ({ id: o[0], name: o[1], bg: o[2], fg: o[3], accent: o[4], warm: o[5] }))

    readonly property var mine: cfg.myPalettes || []
    readonly property var all: mine.concat(originals, library)
    function lum(h) { let c = Qt.color(h); return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b; }
    function isDark(p) { return p.c ? p.dark : lum(p.bg) < lum(p.fg); }
    function find(id) { return all.find(p => p.id === id) || null; }
    // what wall.py needs to colour everything
    function spec(p, accent) {
        if (!p) return null;
        if (!p.c) return { bg: p.bg, fg: p.fg, accent: p.accent, warm: p.warm };
        let c = p.c, a = accent >= 8 ? accent : p.a;
        return { bg: c[0], fg: c[p.f], accent: c[a], warm: c[a === p.w ? p.a : p.w], bad: c[8], ansi: [0, 8, 11, 10, 13, 14, 12, 5, 3, 8, 11, 10, 13, 14, 12, 7].map(i => c[i]) };
    }
    readonly property var current: find(cfg.theme)
    readonly property string arg: { let s = spec(current, cfg.themeAccent); return s ? JSON.stringify(s) : ""; }

    // --- changing things
    function onTop() { if (cfg.anime && cfg.animeColour !== "wall") cfg.animeColour = "wall"; }    // a picked theme beats anime mode's palette
    function use(id) { onTop(); cfg.themeAccent = -1; cfg.theme = id; cfg.look = ""; Ui.recolour(); }
    function useAccent(i) { onTop(); cfg.themeAccent = i; Ui.recolour(); }
    function savePalette(p) {
        let q = Object.assign({}, p, { id: p.id || "mine-" + Date.now(), name: (p.name || "").trim().slice(0, 28) || "My palette" });
        let i = mine.findIndex(m => m.id === q.id), l = mine.slice();
        if (i >= 0) l[i] = q; else l.unshift(q);
        cfg.myPalettes = l;
        use(q.id);
        return q;
    }
    function removePalette(id) { let was = cfg.theme === id; cfg.myPalettes = mine.filter(m => m.id !== id); if (was) use(""); }

    // --- looks: colours, shapes, headings and what drifts across the desktop
    readonly property var keys: ["theme", "themeAccent", "tint", "shape", "headFont", "effect", "glass", "corner"]
    function mk(id, name, info, theme, accent, tint, shape, font, effect, glass) { return { id: id, name: name, info: info, set: { theme: theme, themeAccent: accent, tint: tint, shape: shape, headFont: font, effect: effect, glass: glass, corner: Math.round(16 * Math.min(1.25, shape)) } }; }
    readonly property var looks: [
        mk("reel", "Reel", "Colours from your wallpaper", "", -1, 0, 1, "", "none", 0.62),
        mk("mocha", "Midnight mocha", "Catppuccin under the stars", "catppuccin-mocha", -1, 45, 1.25, "Fredoka", "stars", 0.66),
        mk("tokyo", "Tokyo rain", "Neon on wet streets", "tokyo-night-dark", -1, 45, 1, "Space Grotesk", "rain", 0.6),
        mk("synth", "Synthwave", "Drive into the sunset", "synthwave", -1, 80, 0.45, "Orbitron", "stars", 0.58),
        mk("rose", "Rosé garden", "Soft and a little romantic", "rose-pine", -1, 45, 1.25, "Quicksand", "petals", 0.64),
        mk("matrix", "Digital rain", "Follow the white rabbit", "digital-rain", -1, 80, 0, "VT323", "code", 0.74),
        mk("winter", "Nordic winter", "Quiet, cold and clear", "nord", -1, 45, 1, "", "snow", 0.62),
        mk("cabin", "Forest cabin", "Everforest and fireflies", "everforest-dark-medium", -1, 45, 1, "Outfit", "fireflies", 0.7),
        mk("cassette", "Cassette deck", "Warm, brown and analogue", "gruvbox-dark-hard", -1, 45, 0.45, "Space Grotesk", "leaves", 0.8),
        mk("sea", "Deep sea", "Down where it glows", "deepsea", -1, 80, 1.25, "Fredoka", "bubbles", 0.55),
        mk("castle", "Vampire castle", "Dracula by candlelight", "dracula", -1, 45, 0.45, "Cinzel", "embers", 0.68),
        mk("wave", "Great wave", "Kanagawa ink and blossom", "kanagawa", -1, 45, 1, "Cinzel", "petals", 0.7),
        mk("unit", "Unit 01", "Get in the robot", "unit01", -1, 45, 0, "Orbitron", "none", 0.72),
        mk("forge", "Dragon forge", "Sparks in the dark", "emberglow", -1, 80, 0.45, "Cinzel", "embers", 0.66),
        mk("aurora", "Aurora", "Green light over ice", "aurora", -1, 45, 1.25, "Space Grotesk", "snow", 0.5),
        mk("gum", "Bubblegum", "Sweet, loud and light", "bubblegum", -1, 45, 1.25, "Fredoka", "bubbles", 0.7),
        mk("latte", "Latte morning", "Catppuccin with the curtains open", "catppuccin-latte", -1, 0, 1.25, "Quicksand", "none", 0.78),
        mk("ink", "Ink on paper", "A page you can live in", "paper", -1, 80, 0.45, "Bricolage Grotesque", "none", 0.86),
        mk("tea", "Matcha house", "Tea, leaves, sunlight", "matcha", -1, 45, 1, "Outfit", "leaves", 0.76),
        mk("nine", "Start me up", "It is 1995 again", "cde", -1, 0, 0, "Pixelify Sans", "none", 1),
        mk("oled", "Lights out", "Pure black, no fuss", "oled", -1, 45, 1, "", "none", 0.9)]
    readonly property var myLooks: cfg.myLooks || []
    function setLook(l) {
        // Reel's own look goes back to the glass and corners the user had
        if (cfg.look === "" && cfg.theme === "" || cfg.look === "reel") cfg.lookBase = { glass: cfg.glass, corner: cfg.corner };
        let v = Object.assign({}, l.set, l.id === "reel" ? cfg.lookBase || {} : {});
        onTop();
        for (let k of keys) if (v[k] !== undefined) cfg[k] = v[k];
        cfg.look = l.id;
        if (l.wall && l.wall !== Theme.wallpaper) Ui.setWallpaper(l.wall, 0.5, 0.5); else Ui.recolour();
    }
    function saveLook(name) {
        let s = {}; for (let k of keys) s[k] = cfg[k];
        let l = { id: "mine-" + Date.now(), name: name.trim().slice(0, 28) || "My look", info: "Saved with its wallpaper", set: s, wall: Theme.wallpaper };
        cfg.myLooks = [l].concat(myLooks); cfg.look = l.id;
    }
    function removeLook(id) { cfg.myLooks = myLooks.filter(l => l.id !== id); if (cfg.look === id) cfg.look = ""; }
    function byId(id) {
        let l = looks.concat(myLooks).find(x => x.id === id);
        if (l) { setLook(l); return true; }
        if (id === "random") { let p = all[Math.floor(Math.random() * all.length)]; use(p.id); return true; }
        if (id === "wallpaper" || find(id)) { use(id === "wallpaper" ? "" : id); return true; }
        return false;
    }

    // --- effects over the wallpaper
    readonly property var effects: [["none", "None"], ["petals", "Petals"], ["snow", "Snow"], ["rain", "Rain"], ["stars", "Stars"], ["fireflies", "Fireflies"], ["leaves", "Leaves"], ["embers", "Embers"], ["bubbles", "Bubbles"], ["notes", "Notes"], ["code", "Digital rain"]]
    readonly property var fonts: [["", "Reel"], ["Fredoka", "Bubbly"], ["Space Grotesk", "Grotesk"], ["Quicksand", "Soft"], ["Outfit", "Clean"], ["Bricolage Grotesque", "Quirky"], ["Fraunces", "Serif"], ["Cinzel", "Fantasy"], ["Orbitron", "Sci-fi"], ["VT323", "Terminal"], ["Pixelify Sans", "Pixel"], ["Mochiy Pop One", "Manga"]]
    readonly property string fx: Anime.petals ? (cfg.animeColour === "miku" ? "notes" : "petals") : cfg.effect
}
