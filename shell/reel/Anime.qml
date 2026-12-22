pragma Singleton
import QtQuick
import Quickshell
import "Chibi.js" as Art

// Anime mode. One switch (Ui.cfg.anime); everything it adds hangs off these flags, so off means off.
Singleton {
    id: root
    readonly property bool on: Ui.cfg.anime
    readonly property bool text: on && Ui.cfg.animeText
    readonly property bool pop: on && Ui.cfg.animeFont
    readonly property bool chibi: on && Ui.cfg.animeChibi
    readonly property bool petals: on && Ui.cfg.animePetals
    readonly property bool ears: on && Ui.cfg.animeEars
    readonly property string font: "Mochiy Pop One"

    function hex(c) { return "#" + [c.r, c.g, c.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join(""); }
    readonly property var look: ({ sakura: ["#ffa9c9", "#c4457c", "#ff5f93", "#4a4a7a"], miku: ["#5fd6cf", "#1f8f95", "#ff7fa8", "#3d5566"], yume: ["#c3aefc", "#6a4fc0", "#ff9ecb", "#434a80"] })[Ui.cfg.animeColour]
        || [hex(Theme.accent), hex(Theme.accentSoft), "#ff7fa8", "#434a70"]
    // wardrobe: id, label, whether there's a second, happy picture (assets/mascots)
    readonly property var outfits: [["classic", "Miku", true], ["sakura", "Sakura", true], ["snow", "Snow", true], ["mochi", "Mochi", true], ["maid", "Maid café", true], ["witch", "Witch", true], ["senbon", "Senbonzakura", true], ["kimono", "Kimono", false], ["neko", "Catgirl", false], ["santa", "Santa", false], ["drawn", "Original", true]]
    readonly property int day: Math.floor((Ui.now.getTime() / 60000 - Ui.now.getTimezoneOffset()) / 1440)
    readonly property string outfit: {
        let o = Ui.cfg.animeOutfit;
        if (o === "daily") return Ui.now.getMonth() === 11 && Ui.now.getDate() >= 24 && Ui.now.getDate() <= 25 ? "santa" : outfits[day % (outfits.length - 1)][0];
        if (o === "match") return ({ sakura: "sakura", yume: "snow" })[Ui.cfg.animeColour] || "classic";
        return outfits.some(x => x[0] === o) ? o : "classic";
    }
    function url(svg) { return "data:image/svg+xml;base64," + Qt.btoa(Array.from(svg, c => c.charCodeAt(0))); }
    function face(mood) { return url(Art.svg(look[0], look[1], look[2], look[3], mood)); }
    readonly property string bit: url(Ui.cfg.animeColour === "miku" ? Art.note("#7fe5de") : Art.petal(Ui.cfg.animeColour === "yume" ? "#d5c6ff" : "#ffbdd4", Ui.cfg.animeColour === "yume" ? "#9d84e8" : "#ee86ab"))

    function set(v) { if (Ui.cfg.anime === v) return; Ui.cfg.anime = v; Ui.recolour(); if (v) say("よろしくね！", "Nice to meet you!"); }
    function setColour(v) { Ui.cfg.animeColour = v; Ui.recolour(); }

    // --- words
    function t(en, jp) { return text ? jp : en; }
    function num(n) { return text && n > 0 && n <= 10 ? "一二三四五六七八九十".charAt(n - 1) : String(n); }
    readonly property string weekday: "日月火水木金土".charAt(Ui.now.getDay())
    readonly property var pages: ({ look: "見た目", strip: "ストリップ", widgets: "ウィジェット", anime: "アニメモード", windows: "ウィンドウ", display: "画面", notes: "お知らせ", input: "入力", power: "電池", keys: "ショートカット", pc: "このパソコン", about: "リールについて", themes: "テーマ" })
    readonly property var faces: ["(≧▽≦)", "(｡•̀ᴗ-)✧", "(=^･ω･^=)", "ヽ(・∀・)ﾉ", "(´｡• ᵕ •｡`)", "(〃ω〃)"]
    function kao(s) { let n = 0; for (let i = 0; i < s.length; i++) n += s.charCodeAt(i); return faces[n % faces.length]; }

    // word of the day: written, read, meaning
    readonly property var words: [["桜", "sakura", "cherry blossom"], ["猫", "neko", "cat"], ["夢", "yume", "dream"], ["星", "hoshi", "star"], ["月", "tsuki", "moon"], ["空", "sora", "sky"], ["海", "umi", "sea"], ["雪", "yuki", "snow"], ["風", "kaze", "wind"], ["花", "hana", "flower"], ["光", "hikari", "light"], ["音楽", "ongaku", "music"], ["友達", "tomodachi", "friend"], ["魔法", "mahō", "magic"], ["冒険", "bōken", "adventure"], ["勇気", "yūki", "courage"], ["希望", "kibō", "hope"], ["笑顔", "egao", "smiling face"], ["約束", "yakusoku", "promise"], ["奇跡", "kiseki", "miracle"], ["青春", "seishun", "youth"], ["漫画", "manga", "comics"], ["先輩", "senpai", "senior, upperclassman"], ["可愛い", "kawaii", "cute"], ["頑張る", "ganbaru", "to do your best"], ["大好き", "daisuki", "to love something"], ["お茶", "ocha", "tea"], ["お弁当", "obentō", "packed lunch"], ["花火", "hanabi", "fireworks"], ["祭り", "matsuri", "festival"], ["狐", "kitsune", "fox"], ["兎", "usagi", "rabbit"], ["竜", "ryū", "dragon"], ["森", "mori", "forest"], ["雨", "ame", "rain"], ["虹", "niji", "rainbow"], ["朝", "asa", "morning"], ["夜", "yoru", "night"], ["温泉", "onsen", "hot spring"], ["着物", "kimono", "traditional dress"], ["電車", "densha", "train"], ["旅", "tabi", "journey"], ["心", "kokoro", "heart, mind"], ["元気", "genki", "lively, well"], ["木漏れ日", "komorebi", "sunlight through leaves"], ["懐かしい", "natsukashii", "fondly nostalgic"]]
    readonly property var word: words[day % words.length]

    // --- the mascot talks now and then
    property string line: ""
    property string sub: ""
    property string who: "strip"     // which of her is talking: strip or desk
    function say(jp, en, from) { who = from || "strip"; sub = en; line = jp; hush.restart(); }
    Timer { id: hush; interval: 5200; onTriggered: root.line = "" }
    function chat(from) {
        let h = Ui.now.getHours(), l = [["がんばって！", "You can do it!"], ["えへへ", "Hehe"], ["お茶にする？", "Tea break?"], ["お水飲んでね", "Drink some water"], ["すごいね！", "You're amazing!"], ["いっしょにがんばろう", "Let's do our best together"], ["にゃん♪", "Nyan"]];
        if (h >= 23 || h < 5) l = [["もう寝ようよ", "Let's go to sleep"], ["ねむい…", "So sleepy"], ["夜ふかしだね", "Staying up late, huh?"]].concat(l.slice(1, 4));
        else if (h < 11) l.push(["おはよう！", "Good morning!"]);
        if (Ui.playing) l = l.concat([["この曲、好き！", "I love this song!"], ["ノリノリだね♪", "This one's catchy"]]);
        if (Ui.hasBattery && !Ui.charging && Ui.percent <= 25) l = [["お腹すいた…", "I'm hungry (plug me in?)"]];
        let p = l[Math.floor(Math.random() * l.length)];
        say(p[0], p[1], from);
    }
}
