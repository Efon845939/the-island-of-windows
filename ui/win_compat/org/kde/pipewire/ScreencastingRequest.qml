import QtQuick

QtObject {
    property string uuid: ""
    property string outputName: ""
    property int nodeId: 0
    property int pointerMode: 0
    function createForWindow(uuid) {}
    function createForOutput(name) {}
}
