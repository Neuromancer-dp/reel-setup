import QtQuick
import Framecraft
Text {
    property int weight: 450
    property bool heading: false
    color: Theme.text
    font.family: heading && Theme.head ? Theme.head : Theme.font
    font.pixelSize: Theme.body
    font.variableAxes: ({ "wght": weight })
    font.weight: heading && Theme.head ? weight : Font.Normal
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
}
