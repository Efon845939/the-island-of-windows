import QtQuick
import QtQuick.Window

Window {
    id: dlg
    enum Flag {
        NoBackground = 0,
        Normal = 1,
        Notification = 2,
        CriticalNotification = 3,
        OnScreenDisplay = 4,
        AppletPopup = 5
    }

    property int location: 0
    property int type: Dialog.Notification
    property int backgroundHints: Dialog.NoBackground
    property bool outputOnly: false
    property bool hideOnWindowDeactivate: false
    property Item mainItem: null
    property var visualParent: null
    property rect margins: Qt.rect(0, 0, 0, 0)
    signal windowDeactivated()

    color: "transparent"
    visible: false
    flags: Qt.FramelessWindowHint
        | Qt.Tool
        | Qt.WindowStaysOnTopHint
        | (outputOnly ? Qt.WindowTransparentForInput : 0)
        | ((type !== Dialog.AppletPopup && !hideOnWindowDeactivate) ? Qt.WindowDoesNotAcceptFocus : 0)

    width: mainItem ? Math.max(1, Math.ceil(mainItem.width)) : 1
    height: mainItem ? Math.max(1, Math.ceil(mainItem.height)) : 1

    function _attachMainItem() {
        if (mainItem && dlg.contentItem && mainItem.parent !== dlg.contentItem) {
            mainItem.parent = dlg.contentItem;
        }
    }

    onMainItemChanged: _attachMainItem()
    onActiveChanged: {
        if (!active) {
            windowDeactivated();
            if (hideOnWindowDeactivate && visible) {
                visible = false;
            }
        }
    }
    Component.onCompleted: _attachMainItem()
}
