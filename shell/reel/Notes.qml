pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs

// Notification server and history
Singleton {
    id: root
    property var popups: []          // newest first
    property int unread: 0
    readonly property var all: server.trackedNotifications.values
    // mako starts itself when an app notifies before Reel is up. Ask it to leave;
    // this server then takes over straight away.
    Timer { running: true; interval: 1500; repeat: true; property int n: 0; onTriggered: { if (++n >= 4) running = false; Quickshell.execDetached(["systemctl", "--user", "stop", "mako.service"]); } }
    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: (n) => {
            n.tracked = true;
            n.closed.connect(() => root.popups = root.popups.filter(p => p !== n));
            if (n.lastGeneration) return;
            if (!n.transient) root.unread++;
            if (Ui.cfg.dnd && n.urgency !== NotificationUrgency.Critical) return;
            root.popups = [n].concat(root.popups).slice(0, 4);
        }
    }
    function hide(n) {
        popups = popups.filter(p => p !== n);
        if (n && n.transient) n.expire();
    }
    function clear() { for (let n of all.slice()) n.dismiss(); unread = 0; }
    function activate(n) {
        let a = n.actions.find(a => a.identifier === "default");
        if (a) a.invoke(); else n.dismiss();
    }
}
