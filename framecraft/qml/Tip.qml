import QtQuick
import QtQuick.Controls.Basic
import Framecraft
ToolTip {
    id: t
    delay: 600; timeout: 6000; padding: 8; leftPadding: 12; rightPadding: 12
    contentItem: Txt { text: t.text; font.pixelSize: Theme.small; elide: Text.ElideNone }
    background: Rectangle { color: Theme.solidCard; radius: Theme.r(10); border.width: 1; border.color: Theme.alpha(Theme.line, 0.6) }
}
