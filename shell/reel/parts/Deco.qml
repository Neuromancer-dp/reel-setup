import QtQuick
import qs
// Manga dots and a pale blossom for a panel's top right corner
Item {
    id: d
    width: 420; height: 260; visible: Anime.on
    Canvas {
        anchors.fill: parent
        readonly property string tint: String(Theme.accent)
        onTintChanged: requestPaint()
        onPaint: { let c = getContext("2d"); c.reset(); c.fillStyle = Theme.accent;
            for (let y = 0; y < height; y += 13) for (let x = (y / 13) % 2 * 6.5; x < width; x += 13) { let f = 1 - Math.hypot((width - x) / width, y / height); if (f > 0) { c.globalAlpha = 0.32 * f; c.beginPath(); c.arc(x, y, 4.6 * f, 0, 7); c.fill(); } } }
    }
    Blob { anchors { right: parent.right; top: parent.top; rightMargin: -46; topMargin: -46 } width: 170; height: 170; lobes: 5; depth: 0.1; turn: 14; color: Theme.alpha(Theme.accent, 0.16) }
}
