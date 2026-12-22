import QtQuick
import qs
Text {
    property int weight: 450
    property int round: 0
    color: Theme.text
    font.family: round === 100 && Anime.pop ? Anime.font : round === 100 && Theme.head ? Theme.head : Theme.font
    font.pixelSize: Theme.body
    font.variableAxes: ({ "wght": weight, "ROND": round })
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
}
