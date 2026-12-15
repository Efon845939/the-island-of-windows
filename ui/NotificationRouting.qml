import QtQuick
import plasma.applet.org.kde.plasma.notifications as NativeNotifications

// Reuse Plasma's notification server and history; only its extra popups are hidden.
QtObject {
    id: routing
    property var popups: NativeNotifications.Globals.popupNotificationsModel
    property bool originalShowNotifications: true
    property bool originalShowJobs: true
    // The popups model may not exist yet at startup; apply once it is set.
    function hidePopups() {
        if (!popups) return;
        originalShowNotifications = popups.showNotifications;
        originalShowJobs = popups.showJobs;
        popups.showNotifications = false;
        popups.showJobs = false;
    }
    Component.onCompleted: hidePopups()
    onPopupsChanged: hidePopups()
    Component.onDestruction: {
        if (popups) {
            popups.showNotifications = originalShowNotifications;
            popups.showJobs = originalShowJobs;
        }
    }
}
