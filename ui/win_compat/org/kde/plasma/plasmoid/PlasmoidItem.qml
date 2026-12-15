import QtQuick

Item {
    property int backgroundHints: 0
    property int status: 1
    property var preferredRepresentation: null
    property Component compactRepresentation: null
    property Component fullRepresentation: null
    property Item compactRepresentationItem: null
    property bool expanded: false
    property bool activationTogglesExpanded: false
}
