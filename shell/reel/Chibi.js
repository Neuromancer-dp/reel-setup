.pragma library
// The mascot, drawn as SVG so she takes the theme's colours.
// mood: open, shut, happy
function svg(hair, dark, pop, skirt, mood) {
    let ink = "#3b2a3a";
    let eye = (x) => mood === "open"
        ? `<ellipse cx="${x}" cy="66" rx="6" ry="8.4" fill="${ink}"/><ellipse cx="${x}" cy="69.5" rx="4.4" ry="4.6" fill="${dark}"/><circle cx="${x - 2}" cy="62" r="2.5" fill="#fff"/><circle cx="${x + 2.4}" cy="70" r="1.3" fill="#fff"/><path d="M${x - 7.5} 59.5 q7.5 -5.5 15 0" stroke="${ink}" stroke-width="2.4" fill="none" stroke-linecap="round"/>`
        : mood === "happy"
        ? `<path d="M${x - 6} 68 q6 -8.5 12 0" stroke="${ink}" stroke-width="3" fill="none" stroke-linecap="round"/>`
        : `<path d="M${x - 6} 65 q6 6 12 0" stroke="${ink}" stroke-width="2.8" fill="none" stroke-linecap="round"/>`;
    let mouth = mood === "happy" ? `<path d="M54.5 76 q5.5 1.6 11 0 q-0.6 8 -5.5 8 q-4.9 0 -5.5 -8z" fill="#c9465f"/><path d="M57 81.6 q3 -2.4 6 0 q-1.2 2.2 -3 2.2 t-3 -2.2z" fill="#ff9fb0"/>`
        : mood === "shut" ? `<circle cx="60" cy="78" r="1.8" fill="#c9465f"/>`
        : `<path d="M54 76.5 q3 3.6 6 0 q3 3.6 6 0" stroke="${ink}" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round"/>`;
    let tail = `<path d="M27 44 C2 46 -4 92 8 134 C11 139 15 136 16 131 C19 137 24 134 25 127 C34 106 40 78 38 54 Z" fill="${hair}"/><path d="M22 58 C12 78 10 102 14 124" stroke="${dark}" stroke-width="2" fill="none" opacity=".35" stroke-linecap="round"/>`;
    let ear = `<path d="M30 34 L25 7 Q25 3 29 5 L52 20 Z" fill="${hair}"/><path d="M32 28 L30 13 L43 21 Z" fill="${pop}"/>`;
    let tie = `<g transform="translate(28 44)"><path d="M0 0 L-9 -7 Q-12 0 -9 7Z M0 0 L9 -7 Q12 0 9 7Z" fill="${pop}"/><circle r="3.6" fill="#fff"/></g>`;
    let flip = (s) => `<g transform="translate(120 0) scale(-1 1)">${s}</g>`;
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-6 0 132 150" width="528" height="600">
${tail}${flip(tail)}${ear}${flip(ear)}
<path d="M24 60 C22 26 42 14 60 14 C78 14 98 26 96 60 C96 78 90 90 82 94 L38 94 C30 90 24 78 24 60Z" fill="${hair}"/>
<rect x="49" y="122" width="8.5" height="23" rx="4" fill="#ffe3d6"/><rect x="62.5" y="122" width="8.5" height="23" rx="4" fill="#ffe3d6"/>
<rect x="48.5" y="131" width="9.5" height="15" rx="4" fill="${ink}"/><rect x="62" y="131" width="9.5" height="15" rx="4" fill="${ink}"/>
<path d="M46 98 Q36 102 34 114 Q34 119 39 118 L48 108Z M74 98 Q84 102 86 114 Q86 119 81 118 L72 108Z" fill="#fff"/>
<circle cx="37" cy="117" r="3.8" fill="#ffe3d6"/><circle cx="83" cy="117" r="3.8" fill="#ffe3d6"/>
<path d="M46 92 L74 92 L77 114 L43 114Z" fill="#fff"/>
<path d="M44 111 L76 111 L85 127 Q80 131 75 127 Q70 131 65 127 Q60 131 55 127 Q50 131 45 127 Q40 131 35 127Z" fill="${skirt}"/>
<path d="M46 90 L74 90 L76 101 L60 107 L44 101Z" fill="${skirt}"/><path d="M47 98.5 L60 103.6 L73 98.5" stroke="#fff" stroke-width="1.5" fill="none"/>
<path d="M60 104 L51 98.5 Q49 105 52 110Z M60 104 L69 98.5 Q71 105 68 110Z" fill="${pop}"/><circle cx="60" cy="104.4" r="2.8" fill="${pop}"/>
<path d="M31 60 C31 44 44 36 60 36 C76 36 89 44 89 60 C89 80 76 90 60 90 C44 90 31 80 31 60Z" fill="#ffeadf"/>
<ellipse cx="38.5" cy="76" rx="5.6" ry="3.2" fill="#ff9db0" opacity=".75"/><ellipse cx="81.5" cy="76" rx="5.6" ry="3.2" fill="#ff9db0" opacity=".75"/>
${eye(47)}${eye(73)}${mouth}
<path d="M27 72 C24 40 38 18 60 18 C82 18 96 40 93 72 C89 66 88 58 86 50 C84 55 80 57 77 57 C77 52 75 47 73 43 C70 53 63 58 57 58 C59 53 59 48 58 44 C53 53 46 57 41 57 C41 54 40 52 39 49 C34 56 31 64 27 72Z" fill="${hair}"/>
<path d="M39 34 Q60 19 81 34" stroke="#fff" stroke-width="4.5" opacity=".38" fill="none" stroke-linecap="round"/>
<path d="M58 15 Q60 2 70 4 Q64 8 63 15Z" fill="${hair}"/>
${tie}${flip(tie)}</svg>`;
}
// a cherry blossom petal, and a music note for Miku colours
function petal(a, b) { return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40" width="80" height="80"><path d="M20 38 C6 30 3 14 13 3 Q16 5 20 9 Q24 5 27 3 C37 14 34 30 20 38Z" fill="${a}"/><path d="M20 36 C18 28 18 20 20 13" stroke="${b}" stroke-width="1.6" fill="none" opacity=".6"/></svg>`; }
function note(a) { return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40" width="80" height="80"><ellipse cx="13" cy="31" rx="8" ry="6" transform="rotate(-20 13 31)" fill="${a}"/><path d="M18.5 30 V5 Q24 13 32 14 Q34 20 29 24 Q29 17 21.5 15 V30Z" fill="${a}"/></svg>`; }
// what drifts over the wallpaper: a is the main colour, b the second
function fx(kind, a, b) {
    let w = (s) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40" width="80" height="80">${s}</svg>`;
    let glow = (c, core) => w(`<defs><radialGradient id="g"><stop offset="0" stop-color="${core}"/><stop offset=".22" stop-color="${c}"/><stop offset=".45" stop-color="${c}" stop-opacity=".35"/><stop offset="1" stop-color="${c}" stop-opacity="0"/></radialGradient></defs><circle cx="20" cy="20" r="20" fill="url(#g)"/>`);
    switch (kind) {
    case "petals": return petal(a, b);
    case "notes": return note(a);
    case "snow": return w(`<defs><radialGradient id="g"><stop offset="0" stop-color="#fff"/><stop offset=".55" stop-color="#fff" stop-opacity=".9"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient></defs><circle cx="20" cy="20" r="17" fill="url(#g)"/>`);
    case "rain": return w(`<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${a}" stop-opacity="0"/><stop offset="1" stop-color="${a}"/></linearGradient></defs><rect x="19.2" y="0" width="1.7" height="40" fill="url(#g)"/>`);
    case "stars": return w(`<path d="M20 2 Q21.5 18.5 38 20 Q21.5 21.5 20 38 Q18.5 21.5 2 20 Q18.5 18.5 20 2Z" fill="${a}"/>`);
    case "fireflies": return glow(b, "#fffbe0");
    case "embers": return glow(a, "#fff1d0");
    case "leaves": return w(`<path d="M20 38 C4 30 6 12 20 2 C34 12 36 30 20 38Z" fill="${b}"/><path d="M20 39 V8 M20 27 L12 20 M20 22 L28 15" stroke="${a}" stroke-width="1.5" fill="none" opacity=".7"/>`);
    case "bubbles": return w(`<circle cx="20" cy="20" r="17" fill="${a}" fill-opacity=".14" stroke="${a}" stroke-width="1.6" stroke-opacity=".85"/><path d="M10 16 Q12 9 18 8" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".9"/>`);
    }
    return w("");
}
