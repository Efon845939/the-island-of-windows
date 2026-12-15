pragma Singleton
import QtQuick

QtObject {
    enum Values {
        NoBackground = 0,
        StandardBackground = 1,
        TranslucentBackground = 2,
        PassiveStatus = 0,
        ActiveStatus = 1,
        NeedsAttentionStatus = 2,
        Floating = 0,
        Desktop = 1,
        TopEdge = 3,
        BottomEdge = 4,
        LeftEdge = 5,
        RightEdge = 6
    }
}
