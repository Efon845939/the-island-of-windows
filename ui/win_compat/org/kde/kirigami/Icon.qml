import QtQuick

Item {
    id: iconRoot
    property var source: ""
    property string fallback: "sparkles"
    property color color: "#f5f5f7"
    property bool isMask: false
    property bool selected: false
    property bool active: false

    implicitWidth: 22
    implicitHeight: 22

    readonly property string srcStr: String(source || fallback || "")
    readonly property bool useDirectImage: srcStr.indexOf("image://") === 0
        || srcStr.indexOf("file:") === 0
        || srcStr.indexOf("data:") === 0
        || srcStr.indexOf("qrc:") === 0
        || srcStr.indexOf("/") === 0
        || /\.(png|jpg|jpeg|webp|svg|ico)$/i.test(srcStr)

    function mappedVectorName(raw) {
        const s = String(raw || "").trim().toLowerCase();
        if (!s) return "sparkles";
        if (s.indexOf("volume-muted") >= 0 || s.indexOf("audio-volume-muted") >= 0) return "volume-mute";
        if (s.indexOf("volume-low") >= 0) return "volume-low";
        if (s.indexOf("volume-medium") >= 0) return "volume-mid";
        if (s.indexOf("volume") >= 0 || s.indexOf("audio-x-generic") >= 0) return "volume-high";
        if (s.indexOf("mic") >= 0 || s.indexOf("microphone") >= 0) return s.indexOf("muted") >= 0 ? "mic-off" : "mic";
        if (s.indexOf("battery") >= 0) return "battery";
        if (s.indexOf("wifi") >= 0 || s.indexOf("wireless") >= 0) return "wifi";
        if (s.indexOf("network-wired") >= 0 || s.indexOf("ethernet") >= 0) return "ethernet";
        if (s.indexOf("network-server") >= 0 || s.indexOf("globe") >= 0) return "globe";
        if (s.indexOf("bluetooth") >= 0) return "bluetooth";
        if (s.indexOf("brightness") >= 0) return "brightness";
        if (s.indexOf("notification") >= 0 || s.indexOf("bell") >= 0) return "bell";
        if (s.indexOf("calendar") >= 0) return "calendar";
        if (s.indexOf("weather") >= 0 || s.indexOf("cloud") >= 0) return "cloud";
        if (s.indexOf("clear") >= 0 || s.indexOf("trash") >= 0 || s.indexOf("delete") >= 0) return "trash";
        if (s.indexOf("refresh") >= 0 || s.indexOf("reset") >= 0) return "reset";
        if (s.indexOf("folder") >= 0) return "folder";
        if (s.indexOf("terminal") >= 0 || s.indexOf("utilities-terminal") >= 0) return "terminal";
        if (s.indexOf("cpu") >= 0 || s.indexOf("processor") >= 0) return "cpu";
        if (s.indexOf("memory") >= 0) return "cpu";
        if (s.indexOf("drive") >= 0 || s.indexOf("disk") >= 0) return "tools";
        if (s.indexOf("video") >= 0 || s.indexOf("camera") >= 0) return "camera";
        if (s.indexOf("lock") >= 0) return "lock";
        if (s.indexOf("power") >= 0 || s.indexOf("shutdown") >= 0) return "power";
        if (s.indexOf("search") >= 0 || s.indexOf("find") >= 0) return "search";
        if (s.indexOf("setting") >= 0 || s.indexOf("configure") >= 0) return "settings";
        if (s.indexOf("close") >= 0 || s.indexOf("cancel") >= 0) return "close";
        if (s.indexOf("play") >= 0) return "play";
        if (s.indexOf("pause") >= 0) return "pause";
        if (s.indexOf("application-x-executable") >= 0) return "window";
        if (s.indexOf("text-x-generic") >= 0) return "clipboard";
        if (s.indexOf("package") >= 0 || s.indexOf("update") >= 0) return "download";
        return s;
    }

    Image {
        anchors.fill: parent
        visible: iconRoot.useDirectImage
        source: iconRoot.useDirectImage ? iconRoot.srcStr : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }

    Loader {
        id: vectorLoader
        anchors.fill: parent
        active: !iconRoot.useDirectImage && iconRoot.srcStr !== ""
        source: Qt.resolvedUrl("../../../../IslandIcon.qml")
        onLoaded: {
            item.iconName = Qt.binding(function() { return iconRoot.mappedVectorName(iconRoot.srcStr); });
            item.tint = Qt.binding(function() { return iconRoot.color; });
        }
    }
}
