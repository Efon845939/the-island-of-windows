import QtQuick

Text {
    property int level: 1
    color: "#f5f5f7"
    font.pixelSize: level === 1 ? 20 : level === 2 ? 16 : level === 3 ? 14 : 13
    font.weight: Font.DemiBold
    wrapMode: Text.WordWrap
}
