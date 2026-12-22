import QtQuick
import qs
import qs.parts
Item {
    id: w
    property bool preview: false
    implicitWidth: 820; implicitHeight: 150
    readonly property string a: preview ? "The words glide by here" : Music.found ? (Music.idx < 0 || Music.line === "" ? "♪" : Music.line) : ""
    readonly property string b: preview ? "with the next line underneath" : Music.next
    onAChanged: rise.restart()
    Column {
        id: c
        width: parent.width; anchors.verticalCenter: parent.verticalCenter; spacing: 6
        Txt { id: big; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: w.a; font.pixelSize: 38; weight: 760; round: 100; color: Theme.onWall; wrapMode: Text.Wrap; maximumLineCount: 2; style: Text.Raised; styleColor: Theme.wallShade }
        Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: w.b; font.pixelSize: 20; weight: 560; color: Theme.onWallAccent; opacity: 0.9; style: Text.Raised; styleColor: Theme.wallShade }
    }
    ParallelAnimation {
        id: rise
        NumberAnimation { target: c; property: "anchors.verticalCenterOffset"; from: 22; to: 0; duration: 380; easing.type: Easing.OutCubic }
        NumberAnimation { target: big; property: "opacity"; from: 0.15; to: 1; duration: 320 }
    }
}
