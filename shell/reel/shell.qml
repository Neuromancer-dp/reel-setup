//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
import QtQuick
import Quickshell
import qs

ShellRoot {
    readonly property bool warm: Night.on    // starts the night light schedule with the shell
    Variants {
        model: Quickshell.screens
        Scope {
            id: per
            required property var modelData
            Backdrop { screen: per.modelData }
            Backdrop { screen: per.modelData; overview: true }
            Reel { screen: per.modelData }
            LazyLoader { active: per.modelData === Quickshell.screens[0]; Widgets { screen: per.modelData } }
        }
    }
    Toasts {}
    Greeting {}
    LazyLoader { active: Ui.settings; Settings {} }
}
