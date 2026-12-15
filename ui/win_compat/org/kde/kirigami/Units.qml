pragma Singleton
import QtQuick

QtObject {
    readonly property int smallSpacing: 4
    readonly property int mediumSpacing: 8
    readonly property int largeSpacing: 16
    readonly property int gridUnit: 18
    readonly property int shortDuration: 150
    readonly property int longDuration: 250
    readonly property int iconSizesSmall: 16
    readonly property int iconSizesMedium: 22
    readonly property int iconSizesLarge: 32
    readonly property var iconSizes: ({ small: 16, smallMedium: 22, medium: 32, large: 48 })
}
