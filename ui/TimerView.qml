import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as C
import "IslandStyle.js" as Style
import "I18n.js" as I18n
ColumnLayout {
    id:view
    required property var rootItem
    readonly property var timer:rootItem.timer
    spacing:18
    RowLayout {
        Layout.alignment:Qt.AlignHCenter
        NotchPillButton { textScale: rootItem.setting("fontScale",115);text:I18n.t(rootItem,"tools.timer");enabled:!view.timer.running;onClicked:{view.timer.reset();view.timer.stopwatch=false}}
        NotchPillButton { textScale: rootItem.setting("fontScale",115);text:"Stopwatch";enabled:!view.timer.running;onClicked:{view.timer.reset();view.timer.stopwatch=true}}
    }
    Text {Layout.alignment:Qt.AlignHCenter;Layout.fillHeight:true;verticalAlignment:Text.AlignVCenter;text:view.timer.format(view.timer.seconds);color:Style.textPrimary;font.family:Style.fontNumbers;font.features:({ "tnum": 1 });font.pixelSize: Math.round(60 * rootItem.setting("fontScale",115) / 100);font.weight:Font.Light}
    RowLayout {
        visible:!view.timer.stopwatch;Layout.alignment:Qt.AlignHCenter
        Text {text:"Min";color:Style.textSecondary;font.family:Style.fontText;font.pixelSize: Math.round(12 * rootItem.setting("fontScale",115) / 100)}
        C.SpinBox {from:1;to:1440;value:Math.round(view.timer.duration/60);enabled:!view.timer.running;onValueModified:{view.timer.reset();view.timer.duration=value*60}}
    }
    RowLayout {
        Layout.alignment:Qt.AlignHCenter
        NotchPillButton { textScale: rootItem.setting("fontScale",115);text:view.timer.running?I18n.t(rootItem,"media.pause"):I18n.t(rootItem,"media.play");onClicked:{if(view.timer.running)view.timer.pause();else{if(!view.timer.stopwatch && view.timer.seconds<=0)view.timer.reset();view.timer.start();}}}
        NotchPillButton { textScale: rootItem.setting("fontScale",115);text:"Reset";onClicked:view.timer.reset()}
        NotchPillButton { textScale: rootItem.setting("fontScale",115);visible:view.timer.stopwatch;text:"Lap";enabled:view.timer.running;onClicked:view.timer.laps=[view.timer.format(view.timer.elapsed)].concat(view.timer.laps).slice(0,20)}
    }
    Text {Layout.fillWidth:true;text:view.timer.laps.length?view.timer.laps.join("   ·   "):"Continues counting even when collapsed.";wrapMode:Text.WordWrap;maximumLineCount:3;elide:Text.ElideRight;color:Style.textTertiary;font.family:Style.fontText;font.pixelSize: Math.round(11 * rootItem.setting("fontScale",115) / 100);horizontalAlignment:Text.AlignHCenter}
}
