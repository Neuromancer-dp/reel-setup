import QtQuick
import Framecraft
Row { property string k; property string val; width: parent ? parent.width : 0; spacing: 10
    Txt { width: 84; text: k; color: Theme.faint; font.pixelSize: 13 }
    TextEdit { width: parent.width - 94; text: val; readOnly: true; selectByMouse: true; wrapMode: Text.WrapAnywhere; color: Theme.text; selectionColor: Theme.accent; selectedTextColor: Theme.inkAccent; font.family: Theme.font; font.pixelSize: 13; textFormat: TextEdit.PlainText }
}
