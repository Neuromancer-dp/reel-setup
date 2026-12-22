import QtQuick
import Quickshell.Widgets
import qs
import qs.parts
ClippingRectangle {
    id: w
    implicitWidth: 320; implicitHeight: 170; radius: Theme.r(30); color: Theme.alpha(Theme.surface, Math.min(1, Theme.glass + 0.12))
    Deco { anchors { right: parent.right; top: parent.top } }
    Column { x: 24; anchors.verticalCenter: parent.verticalCenter; spacing: 3
        Txt { text: "今日の言葉  Word of the day"; font.pixelSize: 12; weight: 620; color: Theme.dim }
        Txt { text: Anime.word[0]; font.pixelSize: 50; round: 100; color: Theme.accent }
        Txt { text: Anime.word[1]; font.pixelSize: 17; weight: 700 }
        Txt { text: Anime.word[2]; color: Theme.dim } }
}
