import QtQuick
import qs
// Shared big-picture view for Gallery and Booru: wheel zooms, drag pans.
Item {
    id: v
    property string source: ""
    property string fallback: ""        // small version shown until the big one is ready
    property string caption: ""
    property bool open: false
    property real zoom: 1
    default property alias actions: acts.data
    signal prev()
    signal next()
    signal closed()
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 160 } }
    onSourceChanged: reset()
    function reset() { zoom = 1; pic.x = 0; pic.y = 0; }
    function zoomBy(f) { zoom = Math.max(1, Math.min(8, zoom * f)); if (zoom === 1) reset(); }
    Rectangle { anchors.fill: parent; radius: Theme.r(20); color: Theme.surface }
    Item {
        id: frame
        anchors { fill: parent; bottomMargin: 58 }
        clip: true
        Item {
            id: pic
            width: parent.width; height: parent.height
            scale: v.zoom
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Image { anchors.fill: parent; fillMode: Image.PreserveAspectFit; source: v.open ? v.fallback : ""; asynchronous: true; visible: big.status !== Image.Ready; autoTransform: true }
            Image {
                id: big
                anchors.fill: parent; fillMode: Image.PreserveAspectFit; asynchronous: true; autoTransform: true; mipmap: true
                source: v.open ? v.source : ""
                sourceSize: v.zoom > 1.5 ? undefined : Qt.size(frame.width, frame.height)
                retainWhileLoading: true
            }
        }
        MouseArea {
            anchors.fill: parent
            drag.target: v.zoom > 1 ? pic : null
            onDoubleClicked: v.zoom > 1 ? v.reset() : v.zoomBy(2.5)
            onWheel: (w) => v.zoomBy(w.angleDelta.y > 0 ? 1.2 : 1 / 1.2)
        }
        Btn { anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } implicitHeight: 48; icon: 0xF0141; onClicked: v.prev() }
        Btn { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } implicitHeight: 48; icon: 0xF0142; onClicked: v.next() }
    }
    Item {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 48
        Btn { id: back; anchors.verticalCenter: parent.verticalCenter; icon: 0xF0156; onClicked: v.closed() }
        Txt { anchors { left: back.right; right: acts.left; leftMargin: 14; rightMargin: 14; verticalCenter: parent.verticalCenter } text: v.caption; color: Theme.dim }
        Row { id: acts; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 8 }
    }
}
