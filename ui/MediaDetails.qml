import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as C
import "IslandStyle.js" as Style
import "I18n.js" as I18n
ColumnLayout {
    id:view
    required property var rootItem
    readonly property var extra:rootItem.mediaExtras
    readonly property bool lyricsMode:rootItem.mediaDetailMode==="lyrics"
    spacing:12
    Component.onCompleted:{if(lyricsMode)extra.loadLyrics();else extra.loadQueue();}
    // The page Loader keeps this view loaded (visible) after the island window hides; poll only while it is shown.
    Timer{interval:1000;running:view.visible && rootItem.islandVisible && !!rootItem.currentPlayer;repeat:true;onTriggered:if(rootItem.currentPlayer)rootItem.currentPlayer.updatePosition()}
    Text {Layout.fillWidth:true;text:rootItem.currentPlayer ? rootItem.currentPlayer.track : "";color:Style.textPrimary;font.family:Style.fontText;font.weight:Font.DemiBold;font.pixelSize:Math.round(17*rootItem.setting("fontScale",115)/100);elide:Text.ElideRight;textFormat:Text.PlainText}
    RowLayout {
        Layout.fillWidth:true
        NotchPillButton{ textScale: rootItem.setting("fontScale",115);text:"‹ " + I18n.t(rootItem,"nav.media");onClicked:rootItem.activeTab=0}
        Item{Layout.fillWidth:true}
        C.BusyIndicator{implicitWidth:24;implicitHeight:24;running:view.lyricsMode?view.extra.loading:view.extra.queue.busy;visible:running}
        NotchPillButton{ textScale: rootItem.setting("fontScale",115);text:I18n.t(rootItem,"common.refresh");onClicked:{if(view.lyricsMode)view.extra.loadLyrics(true);else view.extra.loadQueue();}}
    }
    C.ScrollView {
        id:lyricsScroll
        visible:view.lyricsMode && !view.extra.lines.length;Layout.fillWidth:true;Layout.fillHeight:true;contentWidth:availableWidth;clip:true
        C.ScrollBar.vertical.policy:C.ScrollBar.AlwaysOff
        C.ScrollBar.horizontal.policy:C.ScrollBar.AlwaysOff
        Text {width:lyricsScroll.availableWidth;text:view.extra.error||view.extra.lyrics||(view.extra.lines.map(line=>line.text).join("\n"))||(view.extra.loading?"Searching lyrics…":"");textFormat:Text.PlainText;color:Style.textBody;wrapMode:Text.WordWrap;font.family:Style.fontText;font.pixelSize:Math.round(17*rootItem.setting("fontScale",115)/100);lineHeight:1.5}
    }
    ListView {
        id:syncedLyrics
        visible:view.lyricsMode && view.extra.lines.length>0
        Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:14
        model:view.extra.lines
        currentIndex:{const seconds=rootItem.currentPlayer?rootItem.currentPlayer.position/1000000:0;let found=0;for(let i=0;i<view.extra.lines.length;i++){if(view.extra.lines[i].time<=seconds)found=i;else break;}return found;}
        onCurrentIndexChanged:positionViewAtIndex(currentIndex,ListView.Center)
        delegate:Text {required property var modelData;required property int index;width:syncedLyrics.width;text:modelData.text;textFormat:Text.PlainText;wrapMode:Text.WordWrap;color:index===syncedLyrics.currentIndex?Style.textPrimary:Style.textTertiary;font.family:Style.fontDisplay;font.pixelSize:Math.round(20*rootItem.setting("fontScale",115)/100);font.weight:index===syncedLyrics.currentIndex?Font.DemiBold:Font.Normal}
    }
    ListView {
        id:queueList;visible:!view.lyricsMode;Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:8
        model:view.extra.queue.data.items||[]
        delegate:C.AbstractButton {
            required property var modelData
            width:queueList.width;implicitHeight:56
            background:Rectangle{radius:Style.radiusField;color:parent.down?Style.fillPress:parent.hovered?Style.fillHover:Style.fill;border.color:Style.stroke}
            contentItem:Column{spacing:4;leftPadding:12;topPadding:8
                Text{text:modelData.title;color:Style.textPrimary;font.family:Style.fontText;font.pixelSize:Math.round(13*rootItem.setting("fontScale",115)/100);width:queueList.width-24;elide:Text.ElideRight;textFormat:Text.PlainText}
                Text{text:modelData.subtitle;color:Style.textSecondary;font.family:Style.fontText;font.pixelSize:Math.round(11*rootItem.setting("fontScale",115)/100);textFormat:Text.PlainText}
            }
            onClicked:view.extra.queue.act("queue","playTrack",modelData.id)
        }
    }
    Text {Layout.fillWidth:true;text:view.lyricsMode?"LRCLIB · Sends track and artist name on request.":view.extra.queue.error||view.extra.queue.data.summary||"";color:Style.textTertiary;font.family:Style.fontText;font.pixelSize:Math.round(10*rootItem.setting("fontScale",115)/100);wrapMode:Text.WordWrap}
}
