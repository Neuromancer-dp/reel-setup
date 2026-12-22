import QtQuick
import Quickshell.Widgets
import qs
import qs.parts
ClippingRectangle {
    id: w
    property bool live: true
    implicitWidth: 200; implicitHeight: 200; radius: Theme.r(60); color: Theme.alpha(Theme.surface, Math.min(1, Theme.glass + 0.12))
    Timer { running: w.live && Ui.hasBattery; interval: 5000; repeat: true; triggeredOnStart: true; onTriggered: Ui.readWatts() }
    // a slowly tipping blob makes the liquid surface; it moves only when the level does
    Blob { x: -100; width: 400; height: 400; y: w.height * (1 - Ui.percent / 100) - 8; lobes: 10; depth: 0.015; turn: Ui.percent * 9; color: Ui.charging ? Theme.warm : Ui.percent <= 15 ? Theme.bad : Theme.accent
        Behavior on y { NumberAnimation { duration: 900; easing.type: Easing.OutBack } } Behavior on turn { NumberAnimation { duration: 900 } } }
    readonly property color ink: Ui.percent > 55 ? (Ui.charging ? Theme.inkWarm : Theme.inkAccent) : Theme.text
    Column { anchors.centerIn: parent; spacing: -4
        Txt { text: Ui.percent + "%"; font.pixelSize: 48; weight: 790; round: 100; color: w.ink; anchors.horizontalCenter: parent.horizontalCenter }
        Txt { text: Ui.charging ? "Charging" + (Ui.wattText ? " " + Ui.wattText : "") : Ui.wattText || "On battery"; weight: 650; color: w.ink; opacity: 0.85; anchors.horizontalCenter: parent.horizontalCenter } }
}
