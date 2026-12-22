import QtQuick
import Quickshell
import qs
// The mascot. A picture per mood, one shown at a time; the drawn catgirl also blinks.
Item {
    id: c
    property string mood: "open"
    property string outfit: Anime.outfit
    readonly property bool drawn: outfit === "drawn"
    readonly property bool smiles: drawn || Anime.outfits.some(o => o[0] === outfit && o[2])
    readonly property string shown: mood === "happy" && smiles ? "happy" : drawn ? mood : "open"
    width: height * (drawn ? 0.88 : 1); height: 150
    Repeater {
        model: c.drawn ? ["open", "shut", "happy"] : c.smiles ? ["open", "happy"] : ["open"]
        Image {
            required property string modelData
            anchors.fill: parent
            source: c.drawn ? Anime.face(modelData) : Ui.fileUrl(Quickshell.shellPath("assets/mascots/" + c.outfit + "-" + modelData + ".png"))
            sourceSize: c.drawn ? Qt.size(Math.ceil(c.width * 2), Math.ceil(c.height * 2)) : undefined
            fillMode: Image.PreserveAspectFit; verticalAlignment: Image.AlignBottom
            visible: c.shown === modelData; smooth: true; mipmap: true
        }
    }
}
