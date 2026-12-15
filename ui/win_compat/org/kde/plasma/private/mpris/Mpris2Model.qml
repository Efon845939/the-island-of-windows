import QtQml.Models

ListModel {
    readonly property var currentPlayer: (typeof winMediaBridge !== "undefined" && winMediaBridge) ? winMediaBridge : null
}
