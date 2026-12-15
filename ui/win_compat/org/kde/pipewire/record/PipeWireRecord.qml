import QtQuick

QtObject {
    property int nodeId: 0
    property string output: ""
    property bool active: false
    property int state: 0
    property string encoder: ""
    function start() {}
    function stop() {}
}
