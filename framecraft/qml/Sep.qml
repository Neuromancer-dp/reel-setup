import QtQuick
import QtQuick.Controls.Basic
import Framecraft
MenuSeparator { property bool shown: true; visible: shown; height: shown ? 9 : 0; padding: 4; leftPadding: 12; rightPadding: 12; contentItem: Rectangle { implicitHeight: 1; color: Theme.alpha(Theme.line, 0.7) } }
