// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "IslandStyle.js" as Style

// Compact Discord voice participant chips: circular avatar (PP) + live side voice equalizer bars.
Row {
    id: roster
    required property var rootItem
    property bool compact: true
    property bool mini: false
    property color accentColor: "#58a6ff"
    property int maxVisible: compact ? ((rootItem && rootItem.meetingPlatform === "call") ? 6 : 3) : 6
    property bool mirror: false

    readonly property var participants: (rootItem && rootItem.meetingParticipantsList && typeof rootItem.meetingParticipantsList.length === "number") ? rootItem.meetingParticipantsList : []
    readonly property int totalCount: Math.max(participants.length, (rootItem && rootItem.meetingPlatform === "call" && rootItem.meetingParticipantCount !== undefined && rootItem.meetingParticipantCount > 0) ? Number(rootItem.meetingParticipantCount) : participants.length)
    readonly property int shownCount: Math.min(maxVisible, participants.length)
    readonly property int overflowCount: Math.max(0, totalCount - shownCount)
    readonly property real avatarSize: mini ? 17 : compact ? 20 : 26
    readonly property real barMaxHeight: mini ? 15 : compact ? 18 : 22
    readonly property real numScale: rootItem ? rootItem.setting("fontScale", 115) : 115

    spacing: mini ? 4 : compact ? 5 : 8

    Repeater {
        model: roster.shownCount
        delegate: Item {
            id: chip
            required property int index
            readonly property var entry: roster.participants[index] || ({})
            readonly property bool isSelf: entry.self === true
            readonly property bool selfDeaf: isSelf && (entry.deafened === true)
            readonly property bool isDeafened: isSelf ? selfDeaf : (entry.deafened === true)
            readonly property bool selfMuted: isSelf && (selfDeaf || entry.muted === true || !!(roster.rootItem && roster.rootItem.audio && roster.rootItem.audio.micMuted === true) || (roster.rootItem && roster.rootItem.meetingMicActive === false))
            readonly property bool isMuted: isDeafened || (isSelf ? selfMuted : (entry.muted === true))
            readonly property int peerSlotIdx: (entry.peerIndex !== undefined) ? Number(entry.peerIndex) : Math.max(0, chip.index - 1)
            readonly property var liveState: roster.rootItem ? roster.rootItem.livePillState : null
            readonly property bool useLivePeerWeights: !isSelf && roster.rootItem && roster.rootItem.meetingPlatform === "call" && liveState && liveState.peerWeights && liveState.peerWeights.length > 0 && peerSlotIdx < liveState.peerWeights.length
            readonly property real weight: isSelf ? 1.0 : Math.max(0, Math.min(1, useLivePeerWeights ? Number(liveState.peerWeights[peerSlotIdx]) : Number(entry.weight !== undefined ? entry.weight : 1.0)))
            readonly property var rawBands: liveState ? (isSelf ? liveState.selfBands : liveState.peerBands) : [0, 0, 0, 0]
            readonly property real scaleFactor: isMuted ? 0.0 : weight
            readonly property real _r0: Number(rawBands[0] || 0)
            readonly property real _r1: Number(rawBands[1] || 0)
            readonly property real _r2: Number(rawBands[2] || 0)
            readonly property real _r3: Number(rawBands[3] || 0)
            // Emphasize speech formants (avoid sub-bass dropouts on calls) with a gentle visual speech curve.
            readonly property real b0: Math.max(0, Math.min(1, Math.pow(Math.max(0, Math.max(_r0, _r1 * 0.72) * scaleFactor), 0.78)))
            readonly property real b1: Math.max(0, Math.min(1, Math.pow(Math.max(0, Math.max(_r1, _r2 * 0.86) * scaleFactor), 0.78)))
            readonly property real b2: Math.max(0, Math.min(1, Math.pow(Math.max(0, Math.max(_r2, _r3 * 0.82, _r1 * 0.56) * scaleFactor), 0.78)))
            readonly property real energy: Math.max(b0, b1, b2)
            readonly property bool speaking: !isMuted && energy > 0.14
            readonly property color chipAccent: isSelf ? "#30d158" : (entry.tint ? String(entry.tint) : roster.accentColor)

            objectName: (roster.mirror ? "mirrorDiscordChip_" : (roster.compact ? "discordPillChip_" : "homeDiscordChip_")) + index
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            width: chipRow.implicitWidth
            height: roster.avatarSize

            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: roster.mini ? 2.5 : roster.compact ? 3 : 4

                Item {
                    width: roster.avatarSize
                    height: roster.avatarSize
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        visible: avatarImg.status !== Image.Ready
                        color: chip.chipAccent
                        opacity: chip.isMuted ? 0.55 : 0.90
                        IslandIcon {
                            anchors.centerIn: parent
                            width: Math.round(parent.width * 0.56)
                            height: width
                            iconName: "user"
                            tint: "#ffffff"
                        }
                    }

                    RoundedImage {
                        id: avatarImg
                        objectName: (roster.mirror ? "mirrorDiscordAvatar_" : (roster.compact ? "discordPillAvatar_" : "homeDiscordAvatar_")) + chip.index
                        anchors.fill: parent
                        radius: width / 2
                        source: chip.entry.avatar ? String(chip.entry.avatar) : ""
                        opacity: chip.isMuted ? 0.62 : 1.0
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "transparent"
                        border.width: chip.speaking ? 1.6 : 1.0
                        border.color: chip.speaking ? chip.chipAccent : "#36ffffff"
                    }

                    Rectangle {
                        objectName: (roster.mirror ? "mirrorDiscordMute_" : (roster.compact ? "discordPillMute_" : "homeDiscordMute_")) + chip.index
                        visible: chip.isMuted
                        readonly property string badgeIcon: chip.isDeafened ? "headphones-off" : "mic-off"
                        width: roster.mini ? 10 : roster.compact ? 11 : 13
                        height: width
                        radius: width / 2
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: roster.compact ? -2 : -1
                        anchors.bottomMargin: -1
                        color: "#ff453a"
                        border.width: 1.2
                        border.color: "#e60a0a0c"
                        IslandIcon {
                            anchors.centerIn: parent
                            width: Math.round(parent.width * 0.68)
                            height: width
                            iconName: parent.badgeIcon
                            tint: "#ffffff"
                        }
                    }
                }

                Row {
                    id: barsRow
                    objectName: (roster.mirror ? "mirrorDiscordBars_" : (roster.compact ? "discordPillBars_" : "homeDiscordBars_")) + chip.index
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: roster.mini ? 1.3 : roster.compact ? 1.6 : 2.2
                    readonly property real activeEnergy: chip.energy
                    readonly property bool speaking: chip.speaking

                    Repeater {
                        model: 3
                        delegate: Rectangle {
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: roster.mini ? 2.0 : roster.compact ? 2.2 : 2.6
                            radius: width / 2
                            color: Qt.rgba(chip.chipAccent.r, chip.chipAccent.g, chip.chipAccent.b, chip.speaking ? 1.0 : chip.isMuted ? 0.28 : 0.66)
                            readonly property real restH: chip.isMuted ? 2.4 : (index === 1 ? 4.4 : 3.0)
                            readonly property real bv: index === 0 ? chip.b0 : (index === 1 ? chip.b1 : chip.b2)
                            readonly property real share: index === 1 ? 1.0 : (index === 0 ? 0.84 : 0.90)
                            readonly property real barEnergy: Math.min(1, bv * share)
                            height: restH + (roster.barMaxHeight - restH) * barEnergy
                            Behavior on height { enabled: !roster.rootItem || roster.rootItem.reduceMotion !== true; NumberAnimation { duration: 48; easing.type: Easing.OutQuad } }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        objectName: roster.mirror ? "mirrorDiscordOverflow" : (roster.compact ? "discordPillOverflow" : "homeDiscordOverflow")
        visible: roster.overflowCount > 0
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: Math.max(18, ovText.implicitWidth + 6)
        height: roster.avatarSize
        radius: height / 2
        color: "#22ffffff"
        border.width: 1
        border.color: "#2cffffff"
        Text {
            id: ovText
            anchors.centerIn: parent
            text: "+" + roster.overflowCount
            textFormat: Text.PlainText
            color: Style.textSecondary
            font.family: Style.fontNumbers
            font.pixelSize: Style.px(9, roster.numScale)
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }
    }
}
