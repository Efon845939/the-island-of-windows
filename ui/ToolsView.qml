// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as C
import org.kde.kirigami as K
import "IslandStyle.js" as Style
import "I18n.js" as I18n
ColumnLayout {
    id: view
    objectName:"linuxToolsView"
    required property var rootItem
    readonly property var backend: rootItem.tools
    property string section: ""
    property var pending: null
    property var history: ({})
    property real sampleTime: 0
    property string query: ""
    property bool _resetScrollPending: true
    readonly property bool customSection: section === "timer" || section === "prayer"
    readonly property string prayerDetailText: {
        const p = rootItem && rootItem.prayer ? rootItem.prayer : null;
        if (p && p.pendingActive && p.primaryPending) {
            return p.overdueHours >= 1
                ? (String(p.primaryPending.label || "") + " · " + p.overdueHours + "h overdue")
                : (String(p.primaryPending.label || "") + " · Pending");
        }
        if (p && p.pillText) return String(p.pillText);
        if (p && p.nextPrayer) return "Next " + String(p.nextPrayer.label || "") + " · " + String(p.nextPrayer.time || "");
        return "Prayer · StandBy & Log";
    }
    readonly property var sections: [
        {key:"updates",title:I18n.t(rootItem,"tools.updates"),icon:"system-software-update",detail:"DNF · Pacman · Flatpak"},
        {key:"cleaner",title:I18n.t(rootItem,"tools.cache"),icon:"edit-clear-all",detail:"Caches & reclaimable size"},
        {key:"packages",title:I18n.t(rootItem,"tools.apps"),icon:"package-x-generic",detail:"System · Flatpak · Homebrew"},
        {key:"uninstaller",title:"Uninstall Apps",icon:"user-trash",detail:"Installed applications"},
        {key:"processes",title:I18n.t(rootItem,"tools.procs"),icon:"utilities-system-monitor",detail:"CPU · Memory · Terminate"},
        {key:"ports",title:I18n.t(rootItem,"tools.ports"),icon:"network-server",detail:"TCP · UDP · Owner PID"},
        {key:"system",title:"System Monitor",icon:"computer",detail:"CPU · GPU · RAM · Network"},
        {key:"timer",title:I18n.t(rootItem,"tools.timer"),icon:"chronometer",detail:"Timer · Stopwatch"},
        {key:"downloads",title:"Downloads",icon:"folder-downloads",detail:"Recent files & downloads"},
        {key:"devices",title:"Devices",icon:"preferences-desktop-peripherals",detail:"Battery · Bluetooth · USB"},
        {key:"prayer",title:I18n.t(rootItem,"nav.prayer"),icon:"mosque",detail:prayerDetailText},
        {key:"clipboard",title:I18n.t(rootItem,"clip.title"),icon:"clipboard",detail:"Copied text & images",tab:8}
    ]
    readonly property var current: sections.find(item=>item.key===section)
    readonly property var items: backend.data.kind===section ? backend.data.items || [] : []
    readonly property var filtered: {
        const list = items || [];
        const q = String(query || "").trim().toLocaleLowerCase();
        if (!q) return list;
        if (section === "packages" && String(backend.data.searchQuery || "").trim().toLocaleLowerCase() === q) {
            return list;
        }
        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        return list.filter(item => {
            const hay = (String(item.title || "") + " " + String(item.subtitle || "") + " " + String(item.detail || "")).toLocaleLowerCase();
            return tokens.every(tok => hay.indexOf(tok) >= 0);
        });
    }
    ListModel { id: filteredModel }
    function syncFilteredModel() {
        const next = view.filtered || [];
        const resetScroll = view._resetScrollPending;
        view._resetScrollPending = false;
        const savedY = list.contentY;
        const scalarKeys = ["itemId", "title", "subtitle", "detail", "icon", "action", "actionLabel", "hasValue", "numValue"];
        for (let i = 0; i < next.length; i++) {
            const item = next[i] || {};
            const hasVal = item.value !== undefined && item.value !== null && !isNaN(Number(item.value));
            const rec = {
                rowKey: String(item.id || (view.section + ":" + (item.title || "") + ":" + i)),
                itemId: String(item.id || ""),
                title: String(item.title || ""),
                subtitle: String(item.subtitle || ""),
                detail: String(item.detail || ""),
                icon: String(item.icon || ""),
                action: String(item.action || ""),
                actionLabel: String(item.actionLabel || ""),
                hasValue: hasVal,
                numValue: hasVal ? Number(item.value) : 0
            };
            if (i < filteredModel.count) {
                const existing = filteredModel.get(i);
                if (existing.rowKey !== rec.rowKey) filteredModel.setProperty(i, "rowKey", rec.rowKey);
                for (let k = 0; k < scalarKeys.length; k++) {
                    const key = scalarKeys[k];
                    if (existing[key] !== rec[key]) filteredModel.setProperty(i, key, rec[key]);
                }
            } else {
                filteredModel.append(rec);
            }
        }
        while (filteredModel.count > next.length) {
            filteredModel.remove(filteredModel.count - 1);
        }
        if (resetScroll) {
            list.contentY = 0;
        } else if (savedY > 0 && !list.dragging && !list.flicking) {
            Qt.callLater(() => {
                const maxY = Math.max(0, list.contentHeight - list.height);
                const clamped = Math.min(savedY, maxY);
                if (Math.abs(list.contentY - clamped) > 1 && !list.dragging && !list.flicking) {
                    list.contentY = clamped;
                }
            });
        }
    }
    onFilteredChanged: syncFilteredModel()
    onQueryChanged: {
        _resetScrollPending = true;
        syncFilteredModel();
    }
    Connections { target:view.backend; function onConfirmationReady(item) { view.pending=item; }
        function onChanged() {
            const data=view.backend.data;
            if(data.kind==="system" && data.timestamp && data.timestamp!==view.sampleTime){
                view.sampleTime=data.timestamp;const next=Object.assign({},view.history);
                for(const item of (data.items || [])){if(item.value!==undefined)next[item.title]=(next[item.title]||[]).concat([item.value]).slice(-30);}
                view.history=next;
            }
            if(!view.backend.busy && !view.backend.error && !view.pending && view.section && !view.customSection && data.kind!==view.section)Qt.callLater(()=>view.backend.refresh(view.section));
        } }
    spacing: 10
    function open(key) {
        _resetScrollPending = true;
        section = key;
        query = "";
        pending = null;
        backend.dismiss();
        syncFilteredModel();
        if (key !== "timer" && key !== "prayer") backend.refresh(key);
    }
    function consumeToolsSection() {
        if (rootItem.toolsSection) {
            const key = rootItem.toolsSection;
            rootItem.toolsSection = "";
            if (sections.some(item => item.key === key && item.tab === undefined)) open(key);
            return true;
        }
        return false;
    }
    // The home CPU/RAM meter or resource guard asks for a section directly; consume the request once.
    Component.onCompleted: {
        if (!consumeToolsSection()) syncFilteredModel();
    }
    onVisibleChanged: if (visible) consumeToolsSection()
    Connections {
        target: rootItem
        function onToolsSectionChanged() {
            view.consumeToolsSection();
        }
    }
    Timer { interval: 3000; repeat: true; running: view.visible && view.rootItem.islandVisible && ["processes","ports","system","downloads","devices"].includes(view.section) && !list.dragging && !list.flicking; onTriggered: if(!view.backend.busy && !view.pending)view.backend.refresh(view.section) }
    RowLayout {
        visible: view.section!==""
        Layout.fillWidth: true
        NotchPillButton { textScale: rootItem.setting("fontScale",115); text: "‹ " + I18n.t(rootItem, "nav.tools"); onClicked: {view.section="";view.pending=null;} }
        Text { Layout.fillWidth: true; text: view.current ? view.current.title : ""; color: Style.textPrimary; font.family: Style.fontText; font.pixelSize: Style.px(Style.sizeBody, rootItem.setting("fontScale",115)); font.weight: Font.DemiBold }
        C.BusyIndicator { running: view.backend.busy; visible: running; implicitWidth: 22; implicitHeight: 22 }
        IslandButton { text:I18n.t(rootItem,"common.refresh"); iconName:"reset"; implicitWidth:28; implicitHeight:28; visible:!view.customSection; enabled:!view.backend.busy; onClicked:view.backend.refresh(view.section) }
    }
    GridLayout {
        objectName: "toolsGrid"
        visible: view.section===""
        columns: 2; columnSpacing: 10; rowSpacing: 8
        Layout.fillWidth: true; Layout.fillHeight: true
        Repeater {
            model: view.sections
            delegate: C.AbstractButton {
                required property var modelData
                objectName: "toolsTile_" + modelData.key
                Layout.fillWidth: true; Layout.preferredWidth: 0; Layout.fillHeight: true; Layout.minimumHeight: 58
                scale: down ? 0.97 : 1
                Behavior on scale { enabled:!view.rootItem.reduceMotion; SpringAnimation {spring:5;damping:0.85} }
                background: Rectangle { radius:Style.radiusTile; color:parent.down?Style.fillPress:parent.hovered?Style.fillHover:Style.fill; border.color:parent.hovered?Style.strokeHover:Style.stroke }
                contentItem: RowLayout {
                    spacing:12
                    IslandIcon {iconName:({updates:"reset",cleaner:"sparkles",packages:"package",uninstaller:"trash",processes:"chart",ports:"network",system:"chart",timer:"timer",downloads:"download",devices:"device",prayer:"mosque",clipboard:"clipboard"})[modelData.key] || "sparkles";Layout.preferredWidth:24;Layout.preferredHeight:24;Layout.leftMargin:14;tint:modelData.key==="prayer" ? ((view.rootItem && Number(view.rootItem.prayerOverdueHours || 0) >= 1) ? "#ff6b63" : "#f0c36d") : Style.gold}
                    ColumnLayout { Layout.fillWidth:true; spacing:3
                        Text {text:modelData.title;color:Style.textPrimary;font.family:Style.fontText;font.pixelSize: Style.px(Style.sizeBody, rootItem.setting("fontScale",115));font.weight:Font.Medium}
                        Text {text:modelData.detail;color:Style.textSecondary;font.family:Style.fontText;font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale",115));Layout.fillWidth:true;elide:Text.ElideRight}
                    }
                }
                onClicked: {
                    if (modelData.tab !== undefined) view.rootItem.activeTab = modelData.tab;
                    else view.open(modelData.key);
                }
            }
        }
    }
    Text { visible:view.section!=="" && !view.customSection && view.backend.data.kind===view.section; text:view.backend.data.summary||""; color:Style.textSecondary;font.family:Style.fontText;font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale",115));Layout.fillWidth:true;wrapMode:Text.WordWrap }
    Text { visible:text!=="" && view.section!=="" && !view.customSection; text:view.backend.error||view.backend.message|| (view.backend.data.kind===view.section ? view.backend.data.note||"" : "");color:view.backend.error?"#ff8b86":Style.textSecondary;font.family:Style.fontText;font.pixelSize: Math.round(11 * rootItem.setting("fontScale", 115) / 100);Layout.fillWidth:true;wrapMode:Text.WordWrap;maximumLineCount:4;elide:Text.ElideRight }
    NotchPillButton { textScale: rootItem.setting("fontScale",115); visible:view.section==="updates";text:"Sunucudan denetle";enabled:!view.backend.busy;onClicked:{view._resetScrollPending=true;view.backend.act("updates","checkUpdates","");} }
    RowLayout {
        visible:view.section==="packages"
        NotchPillButton { textScale: rootItem.setting("fontScale",115);text:"Kurulu uygulamalar";enabled:!view.backend.busy;onClicked:{view._resetScrollPending=true;view.query="";view.backend.refresh("packages")}}
        NotchPillButton { textScale: rootItem.setting("fontScale",115);text:"Depoda ara";enabled:!view.backend.busy && view.query.trim().length>=2;onClicked:{view._resetScrollPending=true;view.backend.act("packages","search",view.query)}}
    }
    C.TextField {
        visible:view.section!=="" && !view.customSection && !view.pending
        Layout.fillWidth:true;implicitHeight:32
        placeholderText:"Ad, uygulama, PID veya port ara…";color:Style.textPrimary;placeholderTextColor:Style.textTertiary
        text:view.query;onTextEdited:view.query=text;selectByMouse:true
        onAccepted: if (view.section==="packages" && view.query.trim().length>=2 && !view.backend.busy) { view._resetScrollPending=true; view.backend.act("packages","search",view.query); }
        background:Rectangle {radius:Style.radiusField;color:Style.fill;border.color:parent.activeFocus?Style.gold:Style.stroke}
    }
    Rectangle {
        visible:!!view.pending
        Layout.fillWidth:true;Layout.fillHeight:true;radius:Style.radiusCard;color:Style.fill;border.color:Style.strokeHover
        ColumnLayout {
            anchors.fill:parent;anchors.margins:18;spacing:14
            Text {Layout.fillWidth:true;text:view.pending ? view.pending.title : "";color:Style.textPrimary;font.family:Style.fontText;font.pixelSize: Style.px(17, rootItem.setting("fontScale",115));font.weight:Font.DemiBold;wrapMode:Text.WordWrap}
            Text {Layout.fillWidth:true;Layout.fillHeight:true;verticalAlignment:Text.AlignTop;text:view.pending ? (view.pending.confirmation || view.pending.subtitle) : "";color:Style.textBody;font.family:Style.fontText;font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115));wrapMode:Text.WordWrap}
            RowLayout {
                Layout.alignment:Qt.AlignRight
                NotchPillButton { textScale: rootItem.setting("fontScale",115);text:I18n.t(rootItem,"common.cancel");onClicked:view.pending=null}
                NotchPillButton { textScale: rootItem.setting("fontScale",115);text:view.pending ? view.pending.actionLabel : "";enabled:!view.backend.busy;onClicked:{const item=view.pending;view.pending=null;view.backend.act(view.section,item.action,item.id);}}
            }
        }
    }
    ColumnLayout {
        visible: view.section === "processes" && !view.pending && rootItem && rootItem.resourceGuardPausedPids && rootItem.resourceGuardPausedPids.length > 0
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: (rootItem && rootItem.resourceGuardPausedPids) ? rootItem.resourceGuardPausedPids : []
            delegate: Rectangle {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: Style.radiusField
                color: Style.goldFill
                border.width: 1
                border.color: "#55f0c36d"
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: "❄ " + String(modelData.comm || modelData.name || "Process")
                        color: Style.gold
                        font.family: Style.fontText
                        font.pixelSize: Style.px(Style.sizeCaption, rootItem.setting("fontScale", 115))
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    NotchPillButton {
                        textScale: rootItem.setting("fontScale", 115)
                        text: I18n.t(rootItem, "rg.resume")
                        onClicked: if (rootItem && typeof rootItem.runResourceGuardAction === "function") rootItem.runResourceGuardAction("resume", String(modelData.id || ""))
                    }
                }
            }
        }
    }
    ListView {
        id: list
        objectName: "toolsList"
        visible:view.section!=="" && !view.customSection && !view.pending
        Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:8
        model:filteredModel
        delegate:Rectangle {
            id:row
            required property string rowKey
            required property string itemId
            required property string title
            required property string subtitle
            required property string detail
            required property string icon
            required property string action
            required property string actionLabel
            required property bool hasValue
            required property real numValue
            width:list.width
            implicitHeight:Math.max(view.section==="system" ? 94 : 78, rowContentCol.implicitHeight + 24)
            height:implicitHeight
            radius:Style.radiusField;color:Style.fill;border.color:Style.stroke
            RowLayout {
                anchors.fill:parent;anchors.margins:12;spacing:10
                K.Icon {visible:["packages","uninstaller","updates"].includes(view.section);source:row.icon||"application-x-executable";Layout.preferredWidth:24;Layout.preferredHeight:24}
                IslandIcon {visible:!["packages","uninstaller","updates"].includes(view.section);iconName:view.section==="ports"?"network":view.section==="cleaner"?"sparkles":view.section==="downloads"?"download":"chart";tint:Style.gold;Layout.preferredWidth:24;Layout.preferredHeight:24}
                ColumnLayout {
                    id: rowContentCol
                    Layout.fillWidth:true;spacing:3
                    Text {Layout.fillWidth:true;text:row.title;textFormat:Text.PlainText;color:Style.textPrimary;font.family:Style.fontText;font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115));font.weight:Font.Medium;elide:Text.ElideRight}
                    Text {Layout.fillWidth:true;text:row.subtitle;textFormat:Text.PlainText;color:Style.textSecondary;font.family:Style.fontText;font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale",115));elide:Text.ElideRight}
                    MetricSpark {visible:view.section==="system" && row.hasValue;Layout.fillWidth:true;Layout.preferredHeight:16;values:view.history[row.title]||[]}
                    Text {visible:!!row.detail;Layout.fillWidth:true;text:row.detail;textFormat:Text.PlainText;color:Style.textBody;font.family:Style.fontText;font.pixelSize: Style.px(Style.sizeMicro, rootItem.setting("fontScale",115));elide:Text.ElideRight}
                }
                NotchPillButton { textScale: rootItem.setting("fontScale",115);
                    visible:!!row.action;enabled:!view.backend.busy
                    text:row.actionLabel||I18n.t(rootItem,"common.open")
                    onClicked:{
                        const item={id:row.itemId,title:row.title,subtitle:row.subtitle,detail:row.detail,icon:row.icon,action:row.action,actionLabel:row.actionLabel};
                        if(["open","reveal"].includes(item.action))view.backend.act(view.section,item.action,item.id);
                        else if(item.action==="uninstall" && item.id.startsWith("rpm:"))view.backend.act(view.section,"previewRemove",item.id);
                        else view.pending=Object.assign({},item,{confirmation:item.action==="terminate" ? "This process will be terminated. Unsaved work may be lost. You can force-kill if it does not respond." : item.action==="clean" ? "This cache will be moved to Trash and rebuilt automatically when needed." : (item.action==="update" || item.action==="install") ? item.subtitle+"\n\nSelected package and dependencies will be updated or installed via PolicyKit if elevation is needed." : item.action==="uninstall" ? item.subtitle+"\n\nUninstalls the package while keeping your personal configuration and data." : item.subtitle});
                    }
                }
                NotchPillButton { textScale: rootItem.setting("fontScale",115);visible:row.action==="terminate";text:"Force";enabled:!view.backend.busy;onClicked:view.pending={id:row.itemId,title:row.title,subtitle:row.subtitle,action:"force",actionLabel:"Force kill",confirmation:"Process will exit immediately (SIGKILL). Unsaved data may be lost."}}
            }
        }
        Text {anchors.centerIn:parent;visible:filteredModel.count===0 && !view.backend.busy;text:view.backend.error?I18n.t(rootItem,"common.unavailable"):"No matching items";color:Style.textSecondary;font.family:Style.fontText;font.pixelSize: Style.px(Style.sizeLabel, rootItem.setting("fontScale",115))}
    }
    Loader { visible:view.section==="timer";active:visible;Layout.fillWidth:true;Layout.fillHeight:true;sourceComponent:Component{TimerView{rootItem:view.rootItem}} }
    Loader { visible:view.section==="prayer";active:visible;Layout.fillWidth:true;Layout.fillHeight:true;sourceComponent:Component{PrayerView{rootItem:view.rootItem}} }
}
