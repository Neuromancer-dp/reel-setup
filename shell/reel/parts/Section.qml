import QtQuick
import qs
// A titled card holding option rows
Column {
    id: s
    property string title: ""
    default property alias rows: inner.data
    width: parent ? parent.width : 0
    spacing: 10
    Txt { text: s.title; visible: text !== ""; weight: 680; color: Theme.accent; leftPadding: 6 }
    Rectangle {
        width: parent.width; height: inner.implicitHeight + 16; radius: Theme.r(22); color: Theme.card
        Column { id: inner; y: 8; width: parent.width }
    }
}
