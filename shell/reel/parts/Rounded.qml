import QtQuick
import Quickshell.Widgets
import qs
// Image with real rounded corners
ClippingRectangle {
    id: r
    property alias source: im.source
    property alias img: im
    property int decode: 256
    radius: Theme.inner
    color: Theme.card
    Image { id: im; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: r.decode; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } }
}
