import QtQuick
import qs
import qs.parts
// Every day of the year as a dot
Panel {
    id: w
    implicitWidth: 460; implicitHeight: 190
    readonly property int yr: Ui.now.getFullYear()
    readonly property int total: Math.round((Date.UTC(yr + 1, 0, 1) - Date.UTC(yr, 0, 1)) / 864e5)
    readonly property int today: Math.round((Date.UTC(yr, Ui.now.getMonth(), Ui.now.getDate()) - Date.UTC(yr, 0, 1)) / 864e5)
    Txt { x: 24; y: 14; text: w.yr; font.pixelSize: 20; weight: 750; round: 100; color: Theme.accent }
    Txt { anchors { right: parent.right; rightMargin: 24 } y: 17; text: w.total - w.today - 1 + " days left"; color: Theme.dim }
    Canvas {
        x: 24; y: 50; width: parent.width - 48; height: 122
        readonly property var sig: [w.today, String(Theme.accent), String(Theme.text)]
        onSigChanged: requestPaint()
        onPaint: {
            let c = getContext("2d"); c.reset();
            let cols = 37, step = width / cols;
            for (let i = 0; i < w.total; i++) {
                let now = i === w.today;
                c.fillStyle = now ? Theme.warm : i < w.today ? Theme.accent : Theme.alpha(Theme.text, 0.16);
                c.beginPath(); c.arc((i % cols + 0.5) * step, (Math.floor(i / cols) + 0.5) * step, now ? 5.2 : 3.6, 0, Math.PI * 2); c.fill();
            }
        }
    }
}
