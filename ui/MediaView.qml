// SPDX-License-Identifier: GPL-3.0-or-later
// Linux adaptation of Vorssaint NotchMusicView / NotchLevelSlider organization.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import "IslandStyle.js" as Style
import "I18n.js" as I18n
import "MediaStatus.js" as MediaStatus

RowLayout {
    id: media
    required property var rootItem
    readonly property var player: rootItem.currentPlayer
    readonly property bool live: (rootItem.mediaIsLive === true) || MediaStatus.isLiveTitle(player ? player.track : "")
    readonly property double effLength: live ? 0 : (rootItem.mediaLengthUs !== undefined && rootItem.mediaLengthUs > 0) ? rootItem.mediaLengthUs : (media.player ? media.player.length : 0)
    readonly property double effPos: (rootItem.mediaPositionUs !== undefined && rootItem.mediaPositionUs >= 0) ? rootItem.mediaPositionUs : (media.player ? media.player.position : 0)
    spacing: 22
    function time(value) {
        if (rootItem.formatMediaTime) return rootItem.formatMediaTime(value);
        const seconds = Math.max(0, Math.floor((value || 0) / 1000000));
        return Math.floor(seconds / 60) + ":" + (seconds % 60 < 10 ? "0" : "") + seconds % 60;
    }
    Timer {
        interval: 1000; repeat: true
        running: rootItem.islandVisible && media.visible && !!media.player && rootItem.isPlaying
        onTriggered: if (media.player) media.player.updatePosition()
    }
    ColumnLayout {
        Layout.preferredWidth: 160; Layout.fillHeight: true
        spacing: 12
        Item {
            visible: rootItem.setting("showThumbnails",true)
            Layout.preferredWidth: 160; Layout.preferredHeight: 160
            Rectangle { anchors.fill: parent; radius: 28; color: Style.solidHigh }
            Rectangle { id: coverMask; anchors.fill: parent; radius: 28; color: "black"; layer.enabled: cover.status === Image.Ready && cover.visible; visible: false }
            Image {
                id: cover
                anchors.fill: parent
                source: media.player ? media.player.artUrl : ""
                sourceSize: Qt.size(320, 320)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready
                layer.enabled: status === Image.Ready && visible
                layer.effect: MultiEffect {
                    maskEnabled: true; maskSource: coverMask
                    maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
                }
            }
            Kirigami.Icon { anchors.centerIn: parent; width: 44; height: 44; source: "audio-x-generic"; visible: cover.status !== Image.Ready; color: Style.gold; isMask: true }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            IslandButton {
                text: rootItem.audio.muted ? "Unmute" : "Mute"; implicitWidth: 24; implicitHeight: 24
                iconName: rootItem.audio.muted ? "audio-volume-muted" : "audio-volume-high"
                enabled: rootItem.audio.available; reducedMotion: rootItem.reduceMotion
                onClicked: rootItem.audio.toggleMute()
            }
            NotchLevelSlider {
                Layout.fillWidth: true; from: 0; to: 100; value: rootItem.audio.percent
                enabled: rootItem.audio.available; Accessible.name: I18n.t(rootItem, "sound.system")
                onMoved: rootItem.audio.setPercent(value)
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true; Layout.fillHeight: true
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: media.player ? media.player.track || "Untitled track" : ""; color: Style.textPrimary; font.family: Style.fontDisplay; font.pixelSize: Math.round(23 * rootItem.setting("fontScale",115) / 100); font.weight: Font.DemiBold; elide: Text.ElideRight; textFormat: Text.PlainText }
            Text { text: media.player ? media.player.identity : ""; color: Style.textTertiary; font.family: Style.fontText; font.pixelSize: Math.round(11 * rootItem.setting("fontScale",115) / 100); textFormat: Text.PlainText }
        }
        Text { Layout.fillWidth: true; text: media.player ? media.player.artist : ""; color: Style.textSecondary; font.family: Style.fontText; font.pixelSize: Math.round(16 * rootItem.setting("fontScale",115) / 100); elide: Text.ElideRight; textFormat: Text.PlainText }
        NotchLevelSlider {
            id: seek
            scrollable: false
            Layout.fillWidth: true
            from: 0; to: Math.max(1, media.effLength > 0 ? media.effLength : 1)
            value: Math.min(to, Math.max(0, media.effPos))
            enabled: !!media.player && media.player.canSeek && media.effLength > 0
            Accessible.name: "Track position"
            onMoved: if (media.player && media.player.canSeek) {
                const target = Math.round(value);
                media.player.position = target;
                if (rootItem.seekMediaPosition) rootItem.seekMediaPosition(target);
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: media.live ? I18n.t(rootItem, "media.live_badge") : (rootItem.mediaPositionKnown === false && rootItem.mediaPositionEstimated !== true) ? "—" : media.time(media.effPos); color: Style.textTertiary; font.family: Style.fontNumbers; font.pixelSize: Style.px(11, rootItem.setting("fontScale",115)); font.features: ({ "tnum": 1 }) }
            Item { Layout.fillWidth: true }
            Text { text: media.live ? "" : (rootItem.mediaMetaPending === true && !(media.effLength > 0)) ? "—" : (rootItem.mediaPositionKnown === false && rootItem.mediaPositionEstimated !== true) ? (media.effLength > 0 ? media.time(media.effLength) : "") : (media.effLength > 0 && media.effPos <= media.effLength + 5000000) ? ("−" + media.time(Math.max(0, media.effLength - media.effPos)) + " · " + media.time(media.effLength)) : ""; color: Style.textTertiary; font.family: Style.fontNumbers; font.pixelSize: Style.px(11, rootItem.setting("fontScale",115)); font.features: ({ "tnum": 1 }) }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter; spacing: 26
            IslandButton {
                text: I18n.t(rootItem, "media.prev"); iconName: "media-skip-backward"; reducedMotion: rootItem.reduceMotion
                enabled: !!(media.player && media.player.canGoPrevious)
                onClicked: media.player.Previous()
            }
            IslandButton {
                implicitWidth: 52; implicitHeight: 52; prominent: true
                text: rootItem.isPlaying ? I18n.t(rootItem, "media.pause") : I18n.t(rootItem, "media.play"); iconName: rootItem.isPlaying ? "media-playback-pause" : "media-playback-start"
                reducedMotion: rootItem.reduceMotion
                enabled: !!(media.player && media.player.canControl && (rootItem.isPlaying ? media.player.canPause : media.player.canPlay))
                onClicked: media.player.PlayPause()
            }
            IslandButton {
                text: I18n.t(rootItem, "media.next"); iconName: "media-skip-forward"; reducedMotion: rootItem.reduceMotion
                enabled: !!(media.player && media.player.canGoNext)
                onClicked: media.player.Next()
            }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            NotchPillButton { textScale: rootItem.setting("fontScale",115); text: "Lyrics"; onClicked:{rootItem.mediaDetailMode="lyrics";rootItem.activeTab=7;} }
            NotchPillButton { textScale: rootItem.setting("fontScale",115); text: "Up Next"; onClicked:{rootItem.mediaDetailMode="queue";rootItem.activeTab=7;} }
            NotchPillButton { textScale: rootItem.setting("fontScale",115); text: I18n.t(rootItem, "nav.sound"); onClicked: rootItem.activeTab = 2 }
        }
    }
}
