import QtQuick
Item {
    id: marquee
    property string text: ""
    property bool scrolling: false
    property real speed: 32
    property bool reducedMotion: false
    readonly property bool overflowing: first.implicitWidth > width
    property real offset: 0
    clip: true
    onTextChanged: offset = 0
    onScrollingChanged: if (!scrolling) offset = 0
    Row {
        x: -marquee.offset; y: (marquee.height - height) / 2; spacing: 32
        Text { id: first; text: marquee.text; textFormat: Text.PlainText; color: "#efeff3"; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
        Text { visible: marquee.overflowing && marquee.scrolling && !marquee.reducedMotion; text: marquee.text; textFormat: Text.PlainText; color: "#efeff3"; font.pixelSize: 12 }
    }
    SequentialAnimation {
        id: travel
        running: marquee.scrolling && marquee.overflowing && !marquee.reducedMotion
        loops: Animation.Infinite
        PropertyAction { target: marquee; property: "offset"; value: 0 }
        PauseAnimation { duration: 1400 }
        NumberAnimation { target: marquee; property: "offset"; to: first.implicitWidth + 32; duration: Math.max(1000, (first.implicitWidth + 32) / Math.max(1, marquee.speed) * 1000) }
    }
}
