import QtQuick
import Framecraft
Text {
    property int cp: 0
    property int size: 18
    text: String.fromCodePoint(cp || 0x20)
    font.family: Theme.iconFont; font.pixelSize: size
    color: Theme.text
    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
}
