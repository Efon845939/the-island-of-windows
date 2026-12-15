import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as C
import "IslandStyle.js" as Style
import "I18n.js" as I18n
import "native" as Native
RowLayout {
    id:chat
    required property var rootItem
    readonly property var assistant:rootItem.assistant
    onVisibleChanged: if (visible && assistant && !assistant.busy && typeof assistant.refreshOllama === "function") assistant.refreshOllama()
    readonly property var conversation:assistant.messages.filter(m=>(m.role==="user" || m.role==="assistant") && !m.tool_calls && m.content)
    // Saved chats list instead of the thread (same space, so the tab keeps its height).
    property bool historyOpen:false
    // Chat whose delete button was pressed once; a second press within 3 s deletes it.
    property string armedChat:""
    property bool _localTerminalOpen:false
    property string _localSideMode:""
    property var openedToolTabs:[]
    readonly property string sideMode:(rootItem && "assistantSideMode" in rootItem)?String(rootItem.assistantSideMode||""):_localSideMode
    readonly property bool terminalOpen:(rootItem && "assistantTerminalOpen" in rootItem)?(rootItem.assistantTerminalOpen===true):_localTerminalOpen
    readonly property string activeSideTab:(sideMode!=="")?sideMode:(chat.terminalOpen?"terminal":((assistant && assistant.browserOpen)?"browser":""))
    readonly property bool sidePanelVisible:activeSideTab!==""
    function _ensureToolTab(kind){
        if(!kind || kind==="browser")return;
        if(openedToolTabs.indexOf(kind)<0)openedToolTabs=openedToolTabs.concat([kind]);
    }
    function _removeToolTab(kind){
        const idx=openedToolTabs.indexOf(kind);
        if(idx>=0){
            const copy=openedToolTabs.slice();
            copy.splice(idx,1);
            openedToolTabs=copy;
        }
    }
    function setSideMode(m){
        const next=String(m||"");
        if(next && next!=="browser")_ensureToolTab(next);
        if(rootItem && "assistantSideMode" in rootItem)rootItem.assistantSideMode=next;
        else _localSideMode=next;
        if(rootItem && "assistantTerminalOpen" in rootItem){
            if(next==="terminal" && !rootItem.assistantTerminalOpen)rootItem.assistantTerminalOpen=true;
            else if(next!=="terminal" && rootItem.assistantTerminalOpen)rootItem.assistantTerminalOpen=false;
        }else{
            _localTerminalOpen=(next==="terminal");
        }
        if(next==="browser" && assistant && !assistant.browserOpen && typeof assistant.openBrowser==="function"){
            assistant.openBrowser("__restore__");
        }
        if(next==="launcher")Qt.callLater(function(){if(launcherUrlInput.visible)launcherUrlInput.forceActiveFocus();});
    }
    function openSideLauncher(){
        if(sideMode==="launcher"){return;}
        _ensureToolTab("launcher");
        setSideMode("launcher");
    }
    function chooseFromLauncher(targetKind, urlOrQuery){
        const wasLauncher=(activeSideTab==="launcher");
        if(wasLauncher)_removeToolTab("launcher");
        if(targetKind==="browser"){
            if(assistant && "browserViewportW" in assistant){
                const ew=Math.max(240,Math.round(sideWorkspacePane.browserPaneW-18));
                const eh=Math.max(180,Math.round((sideWorkspacePane.height>180?sideWorkspacePane.height:(sideWorkspacePane.browserPaneH-76))-88));
                assistant.browserViewportW=ew;assistant.browserViewportH=eh;
            }
            const q=String(urlOrQuery||"").trim();
            if(q && assistant.browserOpen && typeof assistant.browserNewTab==="function")assistant.browserNewTab(q);
            else if(q && typeof assistant.openBrowser==="function")assistant.openBrowser(q);
            else if(assistant && !assistant.browserOpen && typeof assistant.openBrowser==="function")assistant.openBrowser("__restore__");
            setSideMode("browser");
            return;
        }
        setSideMode(targetKind);
    }
    function closeSideTab(kind, browserIdx){
        if(kind==="browser"){
            const bTabs=(assistant && assistant.browserTabs)?assistant.browserTabs:[];
            if(bTabs.length>1 && typeof assistant.browserCloseTab==="function"){
                assistant.browserCloseTab(browserIdx);
                return;
            }
            if(assistant && assistant.browserOpen && typeof assistant.closeBrowser==="function")assistant.closeBrowser();
            if(openedToolTabs.length>0)setSideMode(openedToolTabs[openedToolTabs.length-1]);
            else setSideMode("launcher");
            return;
        }
        _removeToolTab(kind);
        if(activeSideTab===kind){
            if(openedToolTabs.length>0)setSideMode(openedToolTabs[openedToolTabs.length-1]);
            else if(assistant && assistant.browserOpen)setSideMode("browser");
            else closeSidePanel();
        }
    }
    function closeSidePanel(){
        if(assistant && assistant.browserOpen && typeof assistant.closeBrowser==="function")assistant.closeBrowser();
        openedToolTabs=[];
        setSideMode("");
    }
    readonly property var sideTabModel:{
        const list=[];
        if(assistant && assistant.browserOpen && Array.isArray(assistant.browserTabs)){
            for(let i=0;i<assistant.browserTabs.length;i++){
                const b=assistant.browserTabs[i]||{};
                list.push({
                    kind:"browser",
                    browserIndex:Number(b.index!==undefined?b.index:i),
                    title:String(b.title||b.url||"Tarayıcı"),
                    active:chat.activeSideTab==="browser" && !!b.active
                });
            }
        }
        for(let j=0;j<openedToolTabs.length;j++){
            const k=openedToolTabs[j];
            list.push({
                kind:k,
                browserIndex:-1,
                title:k==="terminal"?"Terminal":(k==="files"?"Dosyalar":(k==="sidechat"?"Yan Sohbet":"Yeni Sekme")),
                active:chat.activeSideTab===k
            });
        }
        return list;
    }
    function toggleInlineTerminal(){
        if(chat.terminalOpen)closeSideTab("terminal",-1);
        else setSideMode("terminal");
    }
    onTerminalOpenChanged:{
        if(terminalOpen){
            _ensureToolTab("terminal");
            if(sideMode!=="terminal"){
                if(rootItem && "assistantSideMode" in rootItem)rootItem.assistantSideMode="terminal";
                else _localSideMode="terminal";
            }
            const rootDir=(assistant && assistant.fileRoots && assistant.fileRoots.length)?String(assistant.fileRoots[0]):"";
            if(!inlineTerm.running)inlineTerm.start(rootDir);
            Qt.callLater(function(){if(chat.terminalOpen && termInput.visible)termInput.forceActiveFocus();});
        }else{
            inlineTerm.stop();
        }
    }
    Connections {
        target:chat.assistant
        ignoreUnknownSignals:true
        function onBrowserOpenChanged(){
            if(assistant.browserOpen && chat.activeSideTab===""){
                chat.setSideMode("browser");
            }else if(!assistant.browserOpen && chat.sideMode==="browser"){
                if(chat.openedToolTabs.length>0)chat.setSideMode(chat.openedToolTabs[chat.openedToolTabs.length-1]);
                else chat.setSideMode("");
            }
        }
    }
    Component.onDestruction:inlineTerm.stop()
    Native.IslandTerminal {
        id:inlineTerm
        onOutputTextChanged:Qt.callLater(function(){
            if(typeof termScroll!=="undefined" && termScroll && termScroll.contentHeight>termScroll.height)termScroll.contentY=termScroll.contentHeight-termScroll.height;
        })
    }
    Timer {interval:3000;running:chat.armedChat!=="";onTriggered:chat.armedChat=""}
    readonly property var trMonths:["Oca","Şub","Mar","Nis","May","Haz","Tem","Ağu","Eyl","Eki","Kas","Ara"]
    function when(ms){
        if(!ms)return "";
        const d=new Date(ms);const now=new Date();
        const day=new Date(now.getFullYear(),now.getMonth(),now.getDate()).getTime();
        const clock=Qt.formatTime(d,"HH:mm");
        if(ms>=day)return "Bugün "+clock;
        if(ms>=day-86400000)return "Dün "+clock;
        return d.getDate()+" "+trMonths[d.getMonth()]+(d.getFullYear()!==now.getFullYear()?" "+d.getFullYear():"")+" "+clock;
    }
    function serverLabel(id){const s=(assistant.servers||[]).find(x=>x.id===id);return s?s.name:id}
    readonly property real fontScale:rootItem.setting("fontScale",115)/100
    function fs(px){return Math.round(px*fontScale)}
    // Black and white palette (Beşiktaş theme): near-black ground, grey panels, white accent.
    readonly property color panel:Style.solidLow
    readonly property color smoke:Style.solidHigh
    readonly property color edge:Style.track
    readonly property color gold:Style.gold
    readonly property color steel:Style.textSecondary
    readonly property color ink:Style.ink
    readonly property color muted:Style.textTertiary
    // Red only for real errors (Style.danger); everything else stays black and white.
    readonly property color alert:Style.danger
    spacing:chat.sidePanelVisible?10:0

    // Icon-only control. Inline components cannot see this file's ids, so colours come from Style here.
    component IconTap: C.AbstractButton {
        id:tap
        property string iconName:""
        // Set instead of iconName for the chat glyphs (history, compose) IslandIcon lacks.
        property string glyphName:""
        property real iconRotation:0
        property bool active:false
        property bool reducedMotion:false
        implicitWidth:30;implicitHeight:30
        hoverEnabled:true
        Accessible.name:text
        scale:down?0.965:hovered?1.022:1
        Behavior on scale {enabled:!tap.reducedMotion;SpringAnimation {spring:5;damping:0.8;mass:1}}
        background:Rectangle {
            radius:height/2
            color:tap.down?Style.fillPress:tap.hovered || tap.visualFocus?Style.fillHover:Style.fill
            border.width:tap.visualFocus?1.5:0
            border.color:Style.gold
            opacity:tap.enabled?1:0.4
        }
        contentItem:Item {
            IslandIcon {visible:!tap.glyphName;anchors.centerIn:parent;width:16;height:16;rotation:tap.iconRotation;iconName:tap.iconName || "sparkles";tint:tap.active?Style.gold:Style.textSecondary;opacity:tap.enabled?1:0.4}
            ChatGlyph {visible:!!tap.glyphName;anchors.centerIn:parent;width:16;height:16;iconName:tap.glyphName || "history";tint:tap.active?Style.gold:Style.textSecondary;opacity:tap.enabled?1:0.4}
        }
    }

    // Runs the user's "AI Arka Planı Kapat" script. It force-closes running AI apps, so it takes two clicks.
    Native.LinuxTools {id:aiCleaner;helper:Qt.resolvedUrl("../code/linux_tools.py");Component.onCompleted:refresh("aiclean")}
    property bool cleanArmed:false
    Timer {interval:3000;running:chat.cleanArmed;onTriggered:chat.cleanArmed=false}

    Binding {target:chat.assistant;property:"composing";value:entry.activeFocus || entry.text.length>0}

    ColumnLayout {
        id:chatColumn
        Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumWidth:320;clip:true;spacing:10

    RowLayout {
        Layout.fillWidth:true;spacing:10
        AiLogoMark {
            objectName:"assistantHeaderLogo"
            Layout.preferredWidth:22;Layout.preferredHeight:22
            markSize:22
            agent:"Ollama"
            stateName:assistant.repairing?"command":"thinking"
            animated:(assistant.busy || assistant.repairing) && !rootItem.reduceMotion
            accentColor:assistant.busy || assistant.repairing?chat.gold:chat.steel
        }
        ColumnLayout {
            Layout.fillWidth:true;spacing:2
            Text {text:assistant.repairing?"Applying network repair…":assistant.busy && assistant.loadingModel?"Loading model…":assistant.busy?"Responding…":chat.historyOpen?I18n.t(rootItem,"ai.history"):I18n.t(rootItem,"ai.title");color:chat.ink;font.pixelSize:chat.fs(15);font.weight:Font.Medium}
            Text {
                Layout.fillWidth:true;color:chat.muted;font.pixelSize:chat.fs(10);elide:Text.ElideRight
                // While the first reply byte is awaited the thread shows the wait; the header names the model.
                text:assistant.busy && assistant.waitingFirst?assistant.model+" · local":assistant.status || (chat.historyOpen?(assistant.chats.length?assistant.chats.length+" local chats":I18n.t(rootItem,"ai.no_history"))
                    :assistant.warming?"Loading model into memory…"
                    :((assistant.serverName && assistant.serverName!=="Ollama"?assistant.serverName+" · ":"")+"Runs locally · "+(assistant.webMode?"Web":"Offline")+(assistant.autonomousMode?" · "+I18n.t(rootItem,"ai.auto_mode"):assistant.filesOpen?" · "+I18n.t(rootItem,"ai.folders_open",assistant.fileRoots.length):"")))
            }
        }
        IconTap {
            objectName:"assistantSidePanelBtn"
            text:"Yan Panel";glyphName:"sidepanel";active:chat.sidePanelVisible;reducedMotion:rootItem.reduceMotion
            onClicked:{
                if(chat.sidePanelVisible)chat.closeSidePanel();
                else chat.openSideLauncher();
            }
        }
        IconTap {
            visible:!chat.cleanArmed && aiCleaner.data.available===true
            text:"Stop local AI daemon";iconName:"power";reducedMotion:rootItem.reduceMotion
            onClicked:chat.cleanArmed=true
        }
        NotchPillButton {
            visible:chat.cleanArmed
            text:"Stop AI background service?";textScale:rootItem.setting("fontScale",115);reducedMotion:rootItem.reduceMotion
            onClicked:{chat.cleanArmed=false;aiCleaner.act("aiclean","run","")}
        }
        IconTap {
            text:chat.historyOpen?I18n.t(rootItem,"ai.back_chat"):I18n.t(rootItem,"ai.history");glyphName:"history";active:chat.historyOpen;reducedMotion:rootItem.reduceMotion
            onClicked:{chat.armedChat="";chat.historyOpen=!chat.historyOpen}
        }
        IconTap {
            text:I18n.t(rootItem,"ai.new_chat");glyphName:"compose";reducedMotion:rootItem.reduceMotion
            enabled:!assistant.repairing && (assistant.messages.length>0 || assistant.busy || !!assistant.error || chat.historyOpen)
            onClicked:{chat.historyOpen=false;chat.armedChat="";assistant.newChat();entry.forceActiveFocus()}
        }
    }

    RowLayout {
        Layout.fillWidth:true;spacing:8
        // Local AI server. Only servers that answered on 127.0.0.1 are selectable; the rest are greyed.
        C.ComboBox {
            id:serverBox
            objectName:"serverBox"
            Layout.preferredWidth:Math.round(132*chat.fontScale/1.15);implicitHeight:32
            readonly property var entries:assistant.servers || []
            model:entries
            currentIndex:entries.findIndex(s=>s.id===assistant.serverId)
            enabled:!assistant.busy && !assistant.repairing && !assistant.capturing
            Accessible.name:"Yerel yapay zekâ sunucusu"
            hoverEnabled:true
            opacity:enabled?1:0.5
            function usable(entry){return !!entry && entry.up===true}
            onActivated:function(index){
                const entry=entries[index];
                if(!usable(entry)){currentIndex=Qt.binding(()=>entries.findIndex(s=>s.id===assistant.serverId));return;}
                assistant.selectServer(entry.id,"",true);
            }
            onPressedChanged:if(pressed && !assistant.detecting)assistant.detectServers()
            background:Rectangle {
                radius:Style.radiusField;color:serverBox.hovered || serverBox.popup.visible?chat.smoke:chat.panel
                border.width:1;border.color:serverBox.visualFocus || serverBox.popup.visible?chat.gold:chat.edge
            }
            contentItem:Text {
                leftPadding:11;rightPadding:24
                text:assistant.serverName || "Ollama";color:chat.ink;font.pixelSize:chat.fs(12)
                verticalAlignment:Text.AlignVCenter;elide:Text.ElideRight
            }
            indicator:IslandIcon {
                x:serverBox.width-width-9;y:(serverBox.height-height)/2;width:13;height:13
                iconName:"chevron";tint:chat.steel;rotation:serverBox.popup.visible?180:0
            }
            delegate:C.ItemDelegate {
                id:serverOption
                required property var modelData
                required property int index
                readonly property bool usable:serverBox.usable(modelData)
                width:ListView.view?ListView.view.width:serverBox.width
                implicitHeight:40
                enabled:usable
                highlighted:serverBox.highlightedIndex===index && usable
                hoverEnabled:true
                Accessible.name:modelData.name+(usable?"":" çalışmıyor")
                contentItem:Column {
                    leftPadding:8;spacing:1
                    Text {
                        text:serverOption.modelData.name;font.pixelSize:chat.fs(12)
                        color:!serverOption.usable?chat.muted:serverOption.modelData.id===assistant.serverId?chat.gold:chat.ink
                    }
                    Text {
                        font.pixelSize:chat.fs(9);color:chat.muted
                        text:serverOption.modelData.needsKey?"anahtar gerekli"
                            :serverOption.usable?(serverOption.modelData.models && serverOption.modelData.models.length?serverOption.modelData.models.length+" model":"model yok")
                            :!serverOption.modelData.checked && assistant.detecting?"aranıyor…":"çalışmıyor"
                    }
                }
                background:Rectangle {radius:8;color:serverOption.usable && (serverOption.highlighted || serverOption.hovered)?Style.solidHover:"transparent"}
            }
            popup:C.Popup {
                y:serverBox.height+4;width:Math.max(serverBox.width,150);padding:4
                implicitHeight:Math.min(contentItem.implicitHeight+8,220)
                contentItem:ListView {
                    clip:true;implicitHeight:contentHeight;boundsBehavior:Flickable.StopAtBounds
                    model:serverBox.popup.visible?serverBox.delegateModel:null
                    currentIndex:serverBox.highlightedIndex
                }
                background:Rectangle {radius:Style.radiusField;color:chat.panel;border.width:1;border.color:chat.edge}
            }
        }
        C.ComboBox {
            id:modelBox
            Layout.fillWidth:true;Layout.minimumWidth:140;implicitHeight:32
            model:assistant.models
            currentIndex:assistant.models.indexOf(assistant.model)
            enabled:!assistant.busy && !assistant.repairing
            onActivated:function(index){assistant.pickModelByUser(assistant.models[index])}
            Accessible.name:"Yerel yapay zekâ modeli"
            hoverEnabled:true
            opacity:enabled?1:0.5
            background:Rectangle {
                radius:Style.radiusField;color:modelBox.hovered || modelBox.popup.visible?chat.smoke:chat.panel
                border.width:1;border.color:modelBox.visualFocus || modelBox.popup.visible?chat.gold:chat.edge
            }
            contentItem:Text {
                leftPadding:12;rightPadding:30
                text:modelBox.displayText || assistant.model || "Model yok";color:chat.ink;font.pixelSize:chat.fs(12)
                verticalAlignment:Text.AlignVCenter;elide:Text.ElideRight
            }
            indicator:IslandIcon {
                x:modelBox.width-width-10;y:(modelBox.height-height)/2;width:14;height:14
                iconName:"chevron";tint:chat.steel;rotation:modelBox.popup.visible?180:0
            }
            delegate:C.ItemDelegate {
                id:option
                required property var modelData
                required property int index
                width:ListView.view?ListView.view.width:modelBox.width
                implicitHeight:30
                highlighted:modelBox.highlightedIndex===index
                hoverEnabled:true
                contentItem:Text {
                    leftPadding:8;text:option.modelData;elide:Text.ElideRight;verticalAlignment:Text.AlignVCenter
                    color:option.index===modelBox.currentIndex?chat.gold:chat.ink;font.pixelSize:chat.fs(12)
                }
                background:Rectangle {radius:8;color:option.highlighted || option.hovered?Style.solidHover:"transparent"}
            }
            popup:C.Popup {
                y:modelBox.height+4;width:modelBox.width;padding:4
                implicitHeight:Math.min(contentItem.implicitHeight+8,220)
                contentItem:ListView {
                    clip:true;implicitHeight:contentHeight;boundsBehavior:Flickable.StopAtBounds
                    model:modelBox.popup.visible?modelBox.delegateModel:null
                    currentIndex:modelBox.highlightedIndex
                }
                background:Rectangle {radius:Style.radiusField;color:chat.panel;border.width:1;border.color:chat.edge}
            }
        }
        IconTap {text:I18n.t(rootItem, "ai.refresh");iconName:"reset";active:!!assistant.detecting;reducedMotion:rootItem.reduceMotion;enabled:!assistant.busy;onClicked:assistant.refresh()}
    }

    RowLayout {
        Layout.fillWidth:true;spacing:6;visible:!chat.historyOpen
        C.AbstractButton {
            id:thinkBtn
            objectName:"assistantThinkingToggle"
            readonly property bool canThink:!!assistant.modelThinks
            readonly property bool on:assistant.thinkingMode===true && canThink
            implicitWidth:thinkLbl.implicitWidth+18;implicitHeight:32
            hoverEnabled:true;enabled:!assistant.busy && !assistant.repairing && canThink
            opacity:canThink?1:0.45
            Accessible.name: canThink?I18n.t(rootItem, "ai.think_mode"):I18n.t(rootItem, "ai.no_thinking")
            onClicked:assistant.toggleThinking()
            background:Rectangle {
                radius:Style.radiusField
                color:thinkBtn.on?Style.goldFill:thinkBtn.down?Style.fillPress:thinkBtn.hovered?Style.fillHover:chat.panel
                border.width:1;border.color:thinkBtn.on?Style.gold:thinkBtn.visualFocus?chat.gold:chat.edge
            }
            contentItem:Text {
                id:thinkLbl
                horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
                text:thinkBtn.on?I18n.t(rootItem, "ai.think_mode_on"):I18n.t(rootItem, "ai.think_mode")
                textFormat:Text.PlainText
                color:thinkBtn.on?chat.gold:chat.steel
                font.pixelSize:chat.fs(11);font.weight:thinkBtn.on?Font.DemiBold:Font.Medium
            }
        }
        C.AbstractButton {
            id:webBtn
            objectName:"assistantWebToggle"
            readonly property bool on:assistant.webMode===true
            implicitWidth:webLbl.implicitWidth+18;implicitHeight:32
            hoverEnabled:true;enabled:!assistant.busy && !assistant.repairing
            Accessible.name: I18n.t(rootItem, "ai.web_mode")
            onClicked:assistant.toggleWeb()
            background:Rectangle {
                radius:Style.radiusField
                color:webBtn.on?Style.goldFill:webBtn.down?Style.fillPress:webBtn.hovered?Style.fillHover:chat.panel
                border.width:1;border.color:webBtn.on?Style.gold:webBtn.visualFocus?chat.gold:chat.edge
            }
            contentItem:Text {
                id:webLbl
                horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
                text:webBtn.on?I18n.t(rootItem, "ai.web_mode_on"):I18n.t(rootItem, "ai.web_mode")
                textFormat:Text.PlainText
                color:webBtn.on?chat.gold:chat.steel
                font.pixelSize:chat.fs(11);font.weight:webBtn.on?Font.DemiBold:Font.Medium
            }
        }
        C.AbstractButton {
            id:autoBtn
            objectName:"assistantAutonomousToggle"
            readonly property bool on:assistant.autonomousMode===true
            implicitWidth:autoLbl.implicitWidth+18;implicitHeight:32
            hoverEnabled:true;enabled:!assistant.busy && !assistant.repairing
            Accessible.name: I18n.t(rootItem, "ai.auto_mode")
            onClicked:assistant.toggleAutonomous()
            background:Rectangle {
                radius:Style.radiusField
                color:autoBtn.on?Style.goldFill:autoBtn.down?Style.fillPress:autoBtn.hovered?Style.fillHover:chat.panel
                border.width:1;border.color:autoBtn.on?Style.gold:autoBtn.visualFocus?chat.gold:chat.edge
            }
            contentItem:Text {
                id:autoLbl
                horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
                text:autoBtn.on?I18n.t(rootItem, "ai.auto_mode_on"):I18n.t(rootItem, "ai.auto_mode")
                textFormat:Text.PlainText
                color:autoBtn.on?chat.gold:chat.steel
                font.pixelSize:chat.fs(11);font.weight:autoBtn.on?Font.DemiBold:Font.Medium
            }
        }
        Item { Layout.fillWidth:true }
    }

    // Plain Flickable: no scrollbar and no style frame line. Wheel and touchpad still scroll.
    Flickable {
        id:history
        visible:!chat.historyOpen
        Layout.fillWidth:true;Layout.fillHeight:true
        clip:true;contentWidth:width;contentHeight:thread.height
        boundsBehavior:Flickable.StopAtBounds;flickableDirection:Flickable.VerticalFlick
        property bool stick:true
        function toEnd(){contentY=Math.max(0,contentHeight-height)}
        onContentHeightChanged:if(stick)toEnd()
        onHeightChanged:if(stick)toEnd()
        onContentYChanged:stick=contentY>=contentHeight-height-24
        Connections {
            target:chat.assistant
            function onMessagesChanged(){history.stick=true;Qt.callLater(history.toEnd)}
            function onBusyChanged(){history.stick=true;Qt.callLater(history.toEnd)}
        }
        Column {
            id:thread
            width:history.width;spacing:12
            Repeater {
                model:chat.conversation
                delegate:Item {
                    id:turn
                    required property var modelData
                    readonly property bool mine:modelData.role==="user"
                    width:thread.width
                    height:mine?bubble.height:reply.implicitHeight
                    Rectangle {
                        id:bubble
                        visible:turn.mine
                        anchors.right:parent.right;anchors.rightMargin:1
                        width:Math.min(turn.width*0.86,Math.max(bubbleText.implicitWidth,shotLabel.visible?shotLabel.implicitWidth:0)+24)
                        height:bubbleColumn.implicitHeight+16
                        radius:Style.radiusField;color:chat.panel;border.width:1;border.color:chat.edge
                        Column {
                            id:bubbleColumn
                            x:12;y:8;width:parent.width-24;spacing:3
                            Text {id:shotLabel;visible:!!turn.modelData.hadImage;text:"Ekran görüntüsüyle";color:chat.gold;font.pixelSize:chat.fs(10)}
                            Text {id:bubbleText;width:parent.width;text:turn.modelData.content;textFormat:Text.PlainText;wrapMode:Text.Wrap;color:chat.ink;font.pixelSize:chat.fs(13)}
                        }
                    }
                    Text {
                        id:reply
                        visible:!turn.mine;width:turn.width
                        text:turn.mine?"":chat.cleanReply(turn.modelData.content);textFormat:Text.PlainText;wrapMode:Text.Wrap
                        color:chat.ink;font.pixelSize:chat.fs(13);lineHeight:1.2
                    }
                }
            }
            Rectangle {
                id:thinkingBox
                visible:!!assistant.thinkingText
                width:parent.width
                height:thinkingCol.implicitHeight+16
                radius:Style.radiusField;color:chat.panel;border.width:1;border.color:chat.edge
                property bool expanded:false
                Column {
                    id:thinkingCol
                    x:12;y:8;width:parent.width-24;spacing:4
                    RowLayout {
                        width:parent.width;spacing:6
                        Text {
                            Layout.fillWidth:true
                            text:I18n.t(rootItem,"ai.thinking_label")+(assistant.busy && !assistant.response?"…":"")
                            color:chat.gold;font.pixelSize:chat.fs(11);font.weight:Font.DemiBold
                        }
                        C.AbstractButton {
                            implicitWidth:toggleThinkLbl.implicitWidth+12;implicitHeight:20
                            hoverEnabled:true
                            onClicked:thinkingBox.expanded=!thinkingBox.expanded
                            background:Rectangle {radius:6;color:parent.hovered?Style.fillHover:"transparent"}
                            contentItem:Text {
                                id:toggleThinkLbl
                                text:thinkingBox.expanded?"▲":"▼";color:chat.steel;font.pixelSize:chat.fs(10)
                                horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
                            }
                        }
                    }
                    Text {
                        visible:thinkingBox.expanded || (assistant.busy && !assistant.response)
                        width:parent.width
                        text:String(assistant.thinkingText || "")
                        textFormat:Text.PlainText;wrapMode:Text.Wrap
                        maximumLineCount:thinkingBox.expanded?40:6;elide:Text.ElideRight
                        color:chat.muted;font.pixelSize:chat.fs(11);lineHeight:1.15
                    }
                }
            }
            Text {
                visible:assistant.busy || !chat.conversation.length;width:parent.width
                text:chat.cleanReply(assistant.response)||(assistant.busy?assistant.status:"Bir şey sor. Yanıtlar bu bilgisayarda üretilir; ekranını göstermek için ekran düğmesini kullan.")
                textFormat:Text.PlainText;wrapMode:Text.Wrap
                color:assistant.response?chat.ink:chat.muted;font.pixelSize:chat.fs(13);lineHeight:1.2
            }
            Text {visible:!!assistant.note;width:parent.width;text:assistant.note;textFormat:Text.PlainText;wrapMode:Text.Wrap;color:chat.steel;font.pixelSize:chat.fs(11)}
            Text {visible:!!assistant.error;width:parent.width;text:assistant.error;textFormat:Text.PlainText;wrapMode:Text.Wrap;color:chat.alert;font.pixelSize:chat.fs(11)}
        }
    }

    // Saved chats: tap a row to reopen it, the bin twice to delete it. No scrollbar; wheel and touchpad scroll.
    Flickable {
        id:chatList
        visible:chat.historyOpen
        Layout.fillWidth:true;Layout.fillHeight:true
        clip:true;contentWidth:width;contentHeight:chatRows.height
        boundsBehavior:Flickable.StopAtBounds;flickableDirection:Flickable.VerticalFlick
        Column {
            id:chatRows
            width:chatList.width;spacing:6
            Text {
                visible:!assistant.chats.length;width:parent.width;topPadding:6
                text:"Henüz kayıtlı sohbet yok. Her sohbet burada saklanır (en çok 50, yalnızca metin; ekran görüntüleri saklanmaz).";wrapMode:Text.Wrap
                color:chat.muted;font.pixelSize:chat.fs(12);lineHeight:1.15
            }
            Repeater {
                model:assistant.chats
                delegate:C.AbstractButton {
                    id:row
                    required property var modelData
                    readonly property bool current:modelData.id===assistant.chatId
                    readonly property bool armed:chat.armedChat===modelData.id
                    width:chatRows.width;implicitHeight:46
                    hoverEnabled:true
                    Accessible.name:modelData.title || "Adsız sohbet"
                    onClicked:{chat.armedChat="";assistant.openChat(modelData.id);chat.historyOpen=false}
                    // The open chat: a white bar at the left edge (the "on" mark) instead of a bright fill,
                    // so its date line stays readable over a light wallpaper.
                    background:Rectangle {
                        radius:Style.radiusField
                        color:row.down?Style.fillPress:row.hovered || row.visualFocus || row.current?Style.fillHover:Style.fill
                        border.width:row.visualFocus?Style.focusWidth:0;border.color:Style.gold
                        Rectangle {visible:row.current;x:5;y:10;width:3;height:parent.height-20;radius:1.5;color:Style.gold}
                    }
                    contentItem:RowLayout {
                        spacing:6
                        ColumnLayout {
                            Layout.fillWidth:true;Layout.leftMargin:15;spacing:1
                            Text {Layout.fillWidth:true;text:row.modelData.title || "Adsız sohbet";textFormat:Text.PlainText;elide:Text.ElideRight;maximumLineCount:1;color:Style.textPrimary;font.pixelSize:chat.fs(12);font.weight:row.current?Font.DemiBold:Font.Medium}
                            Text {Layout.fillWidth:true;text:chat.when(row.modelData.updated)+" · "+row.modelData.count+" mesaj"+(row.modelData.server && row.modelData.server!=="ollama"?" · "+chat.serverLabel(row.modelData.server):"")+(row.modelData.model?" · "+row.modelData.model:"");textFormat:Text.PlainText;elide:Text.ElideRight;color:chat.steel;font.pixelSize:chat.fs(10)}
                        }
                        Text {visible:row.armed;text:"Silinsin mi?";color:Style.textPrimary;font.pixelSize:chat.fs(10);font.weight:Font.Medium}
                        IconTap {
                            Layout.rightMargin:6;implicitWidth:28;implicitHeight:28
                            text:row.armed?"Sohbeti sil":"Sohbeti silmek için iki kez bas";iconName:"trash";active:row.armed;reducedMotion:rootItem.reduceMotion
                            onClicked:{if(row.armed){chat.armedChat="";assistant.deleteChat(row.modelData.id)}else chat.armedChat=row.modelData.id}
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        visible:!!assistant.pendingRepair
        Layout.fillWidth:true;Layout.preferredHeight:repairCard.implicitHeight+20
        radius:Style.radiusField;color:chat.panel;border.width:1;border.color:Style.solidEdge
        ColumnLayout {
            id:repairCard;anchors.fill:parent;anchors.margins:10;spacing:7
            Text {Layout.fillWidth:true;text:assistant.pendingRepair?assistant.pendingRepair.title:"";color:chat.gold;font.pixelSize:chat.fs(13);font.weight:Font.DemiBold;wrapMode:Text.Wrap}
            Text {Layout.fillWidth:true;text:assistant.pendingRepair?assistant.pendingRepair.reason+"\n"+assistant.pendingRepair.detail:"";color:chat.steel;font.pixelSize:chat.fs(10);maximumLineCount:3;elide:Text.ElideRight;wrapMode:Text.Wrap}
            RowLayout {
                Layout.alignment:Qt.AlignRight
                NotchPillButton {textScale:rootItem.setting("fontScale",115);reducedMotion:rootItem.reduceMotion;text:"Vazgeç";onClicked:assistant.pendingRepair=null}
                NotchPillButton {textScale:rootItem.setting("fontScale",115);reducedMotion:rootItem.reduceMotion;text:"Onayla ve uygula";enabled:!assistant.busy && !assistant.repairing;onClicked:assistant.approveRepair()}
            }
        }
    }

    // A file change the model proposed. The diff comes from the helper, not from the model's own words.
    Rectangle {
        visible:!!assistant.pendingEdit
        Layout.fillWidth:true;Layout.preferredHeight:editCard.implicitHeight+20
        radius:Style.radiusField;color:chat.panel;border.width:1;border.color:Style.solidEdge
        ColumnLayout {
            id:editCard;anchors.fill:parent;anchors.margins:10;spacing:6
            Text {Layout.fillWidth:true;text:assistant.pendingEdit?(assistant.pendingEdit.mode==="append"?(assistant.pendingEdit.exists?"Dosyaya ekleme":"Yeni dosya"):(assistant.pendingEdit.exists?"Dosya değişikliği":"Yeni dosya")):"";color:chat.gold;font.pixelSize:chat.fs(13);font.weight:Font.DemiBold}
            Text {Layout.fillWidth:true;text:assistant.pendingEdit?chat.shown(assistant.pendingEdit.path):"";textFormat:Text.PlainText;color:chat.ink;font.pixelSize:chat.fs(10);wrapMode:Text.WrapAnywhere}
            Text {visible:!!assistant.pendingEdit && !!assistant.pendingEdit.reason;Layout.fillWidth:true;text:assistant.pendingEdit?"Modelin gerekçesi (model yazdı, doğrulanmadı): "+chat.shown(assistant.pendingEdit.reason):"";textFormat:Text.PlainText;color:chat.steel;font.pixelSize:chat.fs(10);maximumLineCount:2;elide:Text.ElideRight;wrapMode:Text.Wrap}
            // Scrolls: the whole change can be read before approving.
            Flickable {
                id:diffView
                Layout.fillWidth:true;Layout.preferredHeight:Math.min(diffLines.implicitHeight,150)
                clip:true;contentWidth:width;contentHeight:diffLines.implicitHeight
                boundsBehavior:Flickable.StopAtBounds;flickableDirection:Flickable.VerticalFlick
                Column {
                    id:diffLines;width:diffView.width
                    Repeater {
                        model:assistant.pendingEdit?assistant.pendingEdit.diff:[]
                        delegate:Text {
                            required property string modelData
                            width:diffLines.width;text:chat.shown(modelData);textFormat:Text.PlainText;wrapMode:Text.WrapAnywhere
                            font.family:Style.fontMono;font.pixelSize:chat.fs(10);font.strikeout:modelData.charAt(0)==="-"
                            color:modelData.charAt(0)==="+"?Style.textPrimary:modelData.charAt(0)==="-"?chat.muted:modelData.indexOf("@@")===0?chat.muted:chat.steel
                        }
                    }
                }
            }
            RowLayout {
                Layout.alignment:Qt.AlignRight
                NotchPillButton {textScale:rootItem.setting("fontScale",115);reducedMotion:rootItem.reduceMotion;text:"Vazgeç";onClicked:assistant.pendingEdit=null}
                NotchPillButton {textScale:rootItem.setting("fontScale",115);reducedMotion:rootItem.reduceMotion;text:"Onayla ve yaz";enabled:!assistant.busy;onClicked:assistant.approveEdit()}
            }
        }
    }

    // Quick helper banner when no folder access is configured yet so local AI can immediately edit/create files.
    Rectangle {
        visible:!assistant.filesOpen && !assistant.autonomousMode && !chat.historyOpen && assistant.serverId==="ollama"
        Layout.fillWidth:true;Layout.preferredHeight:34
        radius:Style.radiusField;color:chat.panel;border.width:1;border.color:chat.edge
        RowLayout {
            anchors.fill:parent;anchors.leftMargin:10;anchors.rightMargin:6;spacing:8
            Text {
                Layout.fillWidth:true;elide:Text.ElideRight;color:chat.steel;font.pixelSize:chat.fs(10)
                text:I18n.t(rootItem, "ai.folders_closed")
            }
            NotchPillButton {
                textScale:rootItem.setting("fontScale",115);reducedMotion:rootItem.reduceMotion
                text:I18n.t(rootItem, "ai.open_folders")
                onClicked:assistant.quickEnableFoldersRequested()
            }
        }
    }

    // Screenshot waiting to be sent with the next message.
    Rectangle {
        visible:!!assistant.attachment
        Layout.fillWidth:true;Layout.preferredHeight:34
        radius:Style.radiusField;color:chat.panel;border.width:1;border.color:Style.solidEdge
        RowLayout {
            anchors.fill:parent;anchors.leftMargin:10;anchors.rightMargin:2;spacing:8
            IslandIcon {iconName:"device";Layout.preferredWidth:15;Layout.preferredHeight:15;tint:chat.gold}
            Text {
                Layout.fillWidth:true;elide:Text.ElideRight;color:chat.ink;font.pixelSize:chat.fs(10)
                text:assistant.attachment?"Ekran görüntüsü · "+assistant.attachment.width+" × "+assistant.attachment.height+" · sonraki mesajla gider":""
            }
            IconTap {text:"Ekran görüntüsünü kaldır";iconName:"close";implicitWidth:28;implicitHeight:28;reducedMotion:rootItem.reduceMotion;onClicked:assistant.dropShot()}
        }
    }

    Rectangle {
        Layout.fillWidth:true;Layout.preferredHeight:46;radius:Style.radiusCard;color:chat.panel;border.width:1;border.color:entry.activeFocus?chat.gold:chat.edge
        RowLayout {
            anchors.fill:parent;anchors.leftMargin:12;anchors.rightMargin:8;spacing:6
            C.TextField {
                id:entry;Layout.fillWidth:true
                placeholderText:assistant.attachment?I18n.t(rootItem,"ai.placeholder_shot"):I18n.t(rootItem,"ai.placeholder");placeholderTextColor:chat.muted
                color:chat.ink;selectionColor:Style.fillPress;selectedTextColor:chat.ink;font.pixelSize:chat.fs(13);background:Item{}
                enabled:!assistant.busy && !assistant.repairing;selectByMouse:true;onAccepted:chat.submit()
            }
            IconTap {
                text:assistant.modelSeesImages?I18n.t(rootItem,"ai.share_screen"):I18n.t(rootItem,"ai.no_vision")
                iconName:"device";active:!!assistant.attachment || assistant.capturing;reducedMotion:rootItem.reduceMotion
                enabled:!assistant.busy && !assistant.repairing && !assistant.capturing
                onClicked:assistant.captureScreen()
            }
            IconTap {
                text:assistant.busy?I18n.t(rootItem,"common.stop"):I18n.t(rootItem,"ai.send")
                iconName:assistant.busy?"close":"back";iconRotation:assistant.busy?0:180;active:!assistant.busy && !!entry.text.trim()
                reducedMotion:rootItem.reduceMotion
                enabled:!assistant.repairing && !assistant.capturing && (assistant.busy || (!!assistant.model && !!entry.text.trim()))
                onClicked:{if(assistant.busy)assistant.cancel();else chat.submit();}
            }
        }
    }
    }

    // Draggable divider to resize/scale the unified right side panel smoothly.
    Item {
        id:browserSplitter
        visible:chat.sidePanelVisible
        Layout.preferredWidth:8;Layout.fillHeight:true
        Rectangle {
            anchors.horizontalCenter:parent.horizontalCenter
            anchors.verticalCenter:parent.verticalCenter
            width:splitterMouse.containsMouse || splitterMouse.pressed?3:1
            height:splitterMouse.containsMouse || splitterMouse.pressed?48:parent.height
            radius:1.5
            color:splitterMouse.containsMouse || splitterMouse.pressed?chat.gold:chat.edge
        }
        MouseArea {
            id:splitterMouse
            anchors.fill:parent
            hoverEnabled:true
            cursorShape:Qt.SizeHorCursor
            property real startX:0
            property int startW:300
            onPressed:function(mouse){
                startX=mapToGlobal(mouse.x,mouse.y).x;
                startW=sideWorkspacePane.paneWidth;
            }
            onPositionChanged:function(mouse){
                if(!pressed)return;
                const gx=mapToGlobal(mouse.x,mouse.y).x;
                sideWorkspacePane.setPaneWidth(Math.round(startW+(startX-gx)));
            }
            onDoubleClicked:if(sideWorkspacePane.isWebMode)sideWorkspacePane.toggleMaximizeBrowser()
        }
    }

    // Unified Side Panel (slim 300px for Launcher/SideChat/Terminal/Files, large & freely scalable up to near-fullscreen for Websites)
    Rectangle {
        id:sideWorkspacePane
        objectName:"aiSideWorkspacePane"
        visible:chat.sidePanelVisible
        property int _slimPaneW:300
        property int _localWebW:680
        property int _localWebH:600
        readonly property real _screenW:(rootItem && "screenWidth" in rootItem && Number(rootItem.screenWidth)>0)?Number(rootItem.screenWidth):1920
        readonly property real _screenH:(rootItem && "screenHeight" in rootItem && Number(rootItem.screenHeight)>0)?Number(rootItem.screenHeight):1080
        readonly property real _islandScale:(rootItem && "islandScale" in rootItem && Number(rootItem.islandScale)>0)?Math.max(0.8,Number(rootItem.islandScale)):1.0
        readonly property int maxBrowserW:Math.max(780,Math.floor((_screenW-28)/_islandScale)-392)
        readonly property int maxBrowserH:Math.max(540,Math.floor((_screenH-44)/_islandScale)-40)
        readonly property int browserPaneW:(rootItem && typeof rootItem.setting==="function")?Math.max(340,Math.min(maxBrowserW,Number(rootItem.setting("assistantBrowserWidth",680))||680)):_localWebW
        readonly property int browserPaneH:(rootItem && typeof rootItem.setting==="function")?Math.max(470,Math.min(maxBrowserH,Number(rootItem.setting("assistantBrowserHeight",600))||600)):_localWebH
        readonly property bool isWebMode:chat.activeSideTab==="browser"
        readonly property int paneWidth:isWebMode?browserPaneW:_slimPaneW
        readonly property bool isMaxBrowserSize:isWebMode && browserPaneW>=maxBrowserW-48 && browserPaneH>=maxBrowserH-48
        function _syncSceneSize(){
            if(rootItem && "assistantSidePanelWidth" in rootItem)rootItem.assistantSidePanelWidth=paneWidth;
            if(rootItem && "assistantSidePanelHeight" in rootItem)rootItem.assistantSidePanelHeight=browserPaneH;
        }
        onPaneWidthChanged:_syncSceneSize()
        onBrowserPaneHChanged:_syncSceneSize()
        onVisibleChanged:if(visible)_syncSceneSize()
        Component.onCompleted:_syncSceneSize()
        function setPaneWidth(w){
            if(isWebMode){
                const clampedW=Math.max(340,Math.min(maxBrowserW,Math.round(w)));
                _localWebW=clampedW;
                if(rootItem && typeof rootItem.setSetting==="function")rootItem.setSetting("assistantBrowserWidth",clampedW);
            }else{
                _slimPaneW=Math.max(250,Math.min(460,Math.round(w)));
            }
            _syncSceneSize();
        }
        function setPaneHeight(h){
            const clampedH=Math.max(470,Math.min(maxBrowserH,Math.round(h)));
            _localWebH=clampedH;
            if(rootItem && typeof rootItem.setSetting==="function")rootItem.setSetting("assistantBrowserHeight",clampedH);
            _syncSceneSize();
        }
        function setPaneSize(w,h){
            if(isWebMode){
                const clampedW=Math.max(340,Math.min(maxBrowserW,Math.round(w)));
                const clampedH=Math.max(470,Math.min(maxBrowserH,Math.round(h)));
                _localWebW=clampedW;
                _localWebH=clampedH;
                if(rootItem && typeof rootItem.setSetting==="function"){
                    rootItem.setSetting("assistantBrowserWidth",clampedW);
                    rootItem.setSetting("assistantBrowserHeight",clampedH);
                }
            }else{
                setPaneWidth(w);
            }
            _syncSceneSize();
        }
        function toggleMaximizeBrowser(){
            if(!isWebMode)return;
            if(isMaxBrowserSize)setPaneSize(680,600);
            else setPaneSize(maxBrowserW,maxBrowserH);
        }
        Layout.preferredWidth:paneWidth
        Layout.fillHeight:true
        clip:true
        radius:Style.radiusCard
        color:"#141418"
        border.width:1;border.color:chat.edge

        ColumnLayout {
            anchors.fill:parent;anchors.margins:8;spacing:6

            // Top workspace tab bar (all open Browser tabs + Launcher / Terminal / Files / Side Chat tabs + '+')
            RowLayout {
                Layout.fillWidth:true;spacing:4
                Flickable {
                    Layout.fillWidth:true;Layout.preferredHeight:26;clip:true
                    contentWidth:unifiedTabsRow.implicitWidth;contentHeight:26
                    flickableDirection:Flickable.HorizontalFlick;boundsBehavior:Flickable.StopAtBounds
                    Row {
                        id:unifiedTabsRow;spacing:4
                        Repeater {
                            model:chat.sideTabModel
                            delegate:Rectangle {
                                required property var modelData
                                height:24;width:Math.min(138,Math.max(70,uTabTxt.implicitWidth+30));radius:6
                                color:modelData.active?"#23242d":"#18181f"
                                border.width:1;border.color:modelData.active?chat.gold:chat.edge
                                RowLayout {
                                    anchors.fill:parent;anchors.leftMargin:7;anchors.rightMargin:4;spacing:3
                                    Text {
                                        id:uTabTxt;Layout.fillWidth:true
                                        text:modelData.title
                                        textFormat:Text.PlainText;elide:Text.ElideRight
                                        color:modelData.active?chat.ink:chat.steel;font.pixelSize:chat.fs(9.5)
                                    }
                                    C.AbstractButton {
                                        implicitWidth:14;implicitHeight:14;hoverEnabled:true
                                        onClicked:chat.closeSideTab(modelData.kind,modelData.browserIndex)
                                        background:Rectangle{radius:7;color:parent.hovered?Style.fillHover:"transparent"}
                                        contentItem:Text{text:"×";color:chat.muted;font.pixelSize:chat.fs(9.5);horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                                    }
                                }
                                MouseArea {
                                    anchors.fill:parent;anchors.rightMargin:18
                                    onClicked:{
                                        if(modelData.kind==="browser" && typeof assistant.browserSwitchTab==="function")assistant.browserSwitchTab(modelData.browserIndex);
                                        chat.setSideMode(modelData.kind);
                                    }
                                }
                            }
                        }
                    }
                }
                C.AbstractButton {
                    objectName:"aiSideNewTabBtn"
                    implicitWidth:22;implicitHeight:24;hoverEnabled:true;Accessible.name:"Yeni yan panel sekmesi"
                    onClicked:chat.openSideLauncher()
                    background:Rectangle{radius:6;color:parent.hovered?Style.fillHover:"#1c1c22";border.width:1;border.color:chat.edge}
                    contentItem:Text{text:"+";color:chat.gold;font.pixelSize:chat.fs(12);horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                }
                C.AbstractButton {
                    objectName:"aiSideResizeBtn"
                    implicitWidth:22;implicitHeight:24;hoverEnabled:true;Accessible.name:"Yan panel boyutunu ayarla"
                    onClicked:{
                        if(sideWorkspacePane.isWebMode){
                            if(sideWorkspacePane.browserPaneW<920 || sideWorkspacePane.browserPaneH<720){
                                sideWorkspacePane.setPaneSize(Math.min(sideWorkspacePane.maxBrowserW,1040),Math.min(sideWorkspacePane.maxBrowserH,780));
                            }else if(!sideWorkspacePane.isMaxBrowserSize){
                                sideWorkspacePane.setPaneSize(sideWorkspacePane.maxBrowserW,sideWorkspacePane.maxBrowserH);
                            }else{
                                sideWorkspacePane.setPaneSize(680,600);
                            }
                        }else{
                            sideWorkspacePane.setPaneWidth(sideWorkspacePane.paneWidth>360?290:sideWorkspacePane.paneWidth+80);
                        }
                    }
                    background:Rectangle{radius:6;color:parent.hovered?Style.fillHover:"#1c1c22";border.width:1;border.color:chat.edge}
                    contentItem:Text{text:(sideWorkspacePane.isWebMode?sideWorkspacePane.isMaxBrowserSize:sideWorkspacePane.paneWidth>360)?"▸◂":"◂▸";color:chat.gold;font.pixelSize:chat.fs(9.5);horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                }
                C.AbstractButton {
                    objectName:"aiSideMaximizeBtn"
                    visible:sideWorkspacePane.isWebMode
                    implicitWidth:22;implicitHeight:24;hoverEnabled:true;Accessible.name:sideWorkspacePane.isMaxBrowserSize?"Normal tarayıcı boyutu":"Tarayıcıyı en büyük boyuta al"
                    onClicked:sideWorkspacePane.toggleMaximizeBrowser()
                    background:Rectangle{radius:6;color:sideWorkspacePane.isMaxBrowserSize?"#29261b":(parent.hovered?Style.fillHover:"#1c1c22");border.width:1;border.color:sideWorkspacePane.isMaxBrowserSize?chat.gold:chat.edge}
                    contentItem:Text{text:sideWorkspacePane.isMaxBrowserSize?"⊡":"⤢";color:chat.gold;font.pixelSize:chat.fs(10.5);horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                }
                IconTap {
                    objectName:"aiInlineBrowserCloseBtn"
                    implicitWidth:24;implicitHeight:24
                    text:I18n.t(rootItem,"common.close");iconName:"close";reducedMotion:rootItem.reduceMotion
                    onClicked:{chat.closeSidePanel();entry.forceActiveFocus();}
                }
            }

            // 0) Antigravity-style Side Panel Launcher Menu (Search or enter URL + Open File / Terminal / Browser / Side Question)
            Item {
                id:inlineLauncherPane
                objectName:"aiSideLauncherPane"
                visible:chat.activeSideTab==="launcher"
                Layout.fillWidth:true;Layout.fillHeight:true

                Flickable {
                    anchors.fill:parent;clip:true
                    contentWidth:width;contentHeight:launcherCol.implicitHeight+16
                    boundsBehavior:Flickable.StopAtBounds
                    ColumnLayout {
                        id:launcherCol
                        width:parent.width
                        spacing:10

                        Item {Layout.preferredHeight:8}

                        // Pill search bar matching Antigravity launcher
                        Rectangle {
                            Layout.fillWidth:true;Layout.leftMargin:8;Layout.rightMargin:8;Layout.preferredHeight:34;radius:17
                            color:"#1b1c22"
                            border.width:1.5;border.color:launcherUrlInput.activeFocus?"#5582c4":chat.edge
                            RowLayout {
                                anchors.fill:parent;anchors.leftMargin:12;anchors.rightMargin:10;spacing:8
                                ChatGlyph {Layout.preferredWidth:14;Layout.preferredHeight:14;iconName:"search";tint:chat.muted}
                                C.TextField {
                                    id:launcherUrlInput
                                    objectName:"aiSideLauncherSearchInput"
                                    Layout.fillWidth:true
                                    placeholderText:"URL yaz veya web'de ara…";placeholderTextColor:chat.muted
                                    color:chat.ink;font.pixelSize:chat.fs(11.5);background:Item{}
                                    selectByMouse:true
                                    onAccepted:{
                                        const q=launcherUrlInput.text.trim();
                                        if(q){launcherUrlInput.clear();chat.chooseFromLauncher("browser",q);}
                                    }
                                }
                            }
                        }

                        // Sleek flat menu actions (Open File / Terminal / Browser / Side Question)
                        ColumnLayout {
                            Layout.fillWidth:true;Layout.leftMargin:10;Layout.rightMargin:10;spacing:2
                            C.AbstractButton {
                                objectName:"aiSideLauncherFilesBtn"
                                Layout.fillWidth:true;implicitHeight:30;hoverEnabled:true
                                onClicked:chat.chooseFromLauncher("files","")
                                background:Rectangle{radius:7;color:parent.hovered?"#20222a":"transparent"}
                                contentItem:RowLayout{
                                    anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:8;spacing:10
                                    IslandIcon{Layout.preferredWidth:14;Layout.preferredHeight:14;iconName:"folder";tint:chat.steel}
                                    Text{Layout.fillWidth:true;text:"Open File · Dosya Aç";color:chat.ink;font.pixelSize:chat.fs(11.5);elide:Text.ElideRight}
                                }
                            }
                            C.AbstractButton {
                                objectName:"aiSideLauncherTerminalBtn"
                                Layout.fillWidth:true;implicitHeight:30;hoverEnabled:true
                                onClicked:chat.chooseFromLauncher("terminal","")
                                background:Rectangle{radius:7;color:parent.hovered?"#20222a":"transparent"}
                                contentItem:RowLayout{
                                    anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:8;spacing:10
                                    IslandIcon{Layout.preferredWidth:14;Layout.preferredHeight:14;iconName:"terminal";tint:chat.steel}
                                    Text{Layout.fillWidth:true;text:"Terminal";color:chat.ink;font.pixelSize:chat.fs(11.5);elide:Text.ElideRight}
                                }
                            }
                            C.AbstractButton {
                                objectName:"aiSideLauncherBrowserBtn"
                                Layout.fillWidth:true;implicitHeight:30;hoverEnabled:true
                                onClicked:chat.chooseFromLauncher("browser","")
                                background:Rectangle{radius:7;color:parent.hovered?"#20222a":"transparent"}
                                contentItem:RowLayout{
                                    anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:8;spacing:10
                                    IslandIcon{Layout.preferredWidth:14;Layout.preferredHeight:14;iconName:"network";tint:chat.steel}
                                    Text{Layout.fillWidth:true;text:"Browser · Tarayıcı";color:chat.ink;font.pixelSize:chat.fs(11.5);elide:Text.ElideRight}
                                }
                            }
                            C.AbstractButton {
                                objectName:"aiSideLauncherSideChatBtn"
                                Layout.fillWidth:true;implicitHeight:30;hoverEnabled:true
                                onClicked:chat.chooseFromLauncher("sidechat","")
                                background:Rectangle{radius:7;color:parent.hovered?"#20222a":"transparent"}
                                contentItem:RowLayout{
                                    anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:8;spacing:10
                                    ChatGlyph{Layout.preferredWidth:14;Layout.preferredHeight:14;iconName:"sidechat";tint:chat.steel}
                                    Text{Layout.fillWidth:true;text:"Side Question · Yan Sohbet";color:chat.ink;font.pixelSize:chat.fs(11.5);elide:Text.ElideRight}
                                }
                            }
                        }

                        // Subtle quick shortcuts section below
                        ColumnLayout {
                            Layout.fillWidth:true;Layout.leftMargin:18;Layout.rightMargin:14;Layout.topMargin:6;spacing:4
                            Text {text:"Hızlı Kısayollar";color:chat.muted;font.pixelSize:chat.fs(9.5);font.weight:Font.DemiBold}
                            Repeater {
                                model:[
                                    {label:"Google",url:"https://www.google.com"},
                                    {label:"Roblox",url:"https://www.roblox.com"},
                                    {label:"YouTube",url:"https://www.youtube.com"},
                                    {label:"GitHub",url:"https://github.com"}
                                ]
                                delegate:C.AbstractButton {
                                    required property var modelData
                                    Layout.fillWidth:true;implicitHeight:24;hoverEnabled:true
                                    onClicked:chat.chooseFromLauncher("browser",modelData.url)
                                    background:Rectangle{radius:6;color:parent.hovered?"#1e2027":"transparent"}
                                    contentItem:RowLayout{
                                        anchors.fill:parent;anchors.leftMargin:4;spacing:8
                                        IslandIcon{Layout.preferredWidth:12;Layout.preferredHeight:12;iconName:"globe";tint:chat.muted}
                                        Text{Layout.fillWidth:true;text:modelData.label;color:chat.steel;font.pixelSize:chat.fs(10.5);elide:Text.ElideRight}
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 1) Multi-tab Built-in Browser (instant RAM HTTP frames + DPI + coalesced scroll)
            Item {
                id:inlineBrowserPane
                objectName:"aiInlineBrowserPane"
                visible:chat.activeSideTab==="browser"
                Layout.fillWidth:true;Layout.fillHeight:true
                property int frameTick:0
                property int activeBursts:0
                property int activeSlot:0
                property int shownSeq:0
                property int _aspectResyncSeq:0
                property var _waitXhr:null
                property int _waitGen:0

                function pulseRefresh(){
                    activeBursts=10;
                    if(Number(assistant._httpPort||0)>0 && Number(assistant.browserFrameSeq||0)>0){
                        applyFrameSeq(Number(assistant.browserFrameSeq));
                        ensureWaitLoop();
                    }else{
                        frameTick++;
                    }
                }
                function applyFrameSeq(seq){
                    if(!assistant.browserOpen || seq<=0)return;
                    const src=(typeof assistant.browserFrameSrc==="function")?assistant.browserFrameSrc(seq):("file://"+assistant.browserFramePath+"?t="+seq);
                    if(!src)return;
                    if(seq===shownSeq && (slot0.source!=="" || slot1.source!==""))return;
                    shownSeq=seq;
                    if(activeSlot===0){
                        slot1.source=src;
                        if(slot1.status===Image.Ready)activeSlot=1;
                    }else{
                        slot0.source=src;
                        if(slot0.status===Image.Ready)activeSlot=0;
                    }
                }
                function stopWaitLoop(){
                    _waitGen++;
                    if(_waitXhr){try{_waitXhr.abort();}catch(e){}_waitXhr=null;}
                }
                function ensureWaitLoop(){
                    if(!inlineBrowserPane.visible || !chat.visible || !assistant.browserOpen)return;
                    const port=Number(assistant._httpPort||0);const tok=String(assistant._httpToken||"");
                    if(port<=0 || !tok)return;
                    if(_waitXhr)return;
                    const myGen=_waitGen;
                    const xhr=new XMLHttpRequest();
                    _waitXhr=xhr;
                    const curSeq=Number(assistant.browserFrameSeq||0);
                    const curMeta=Number(assistant.browserMetaEpoch||0);
                    xhr.open("GET","http://127.0.0.1:"+port+"/wait?seq="+curSeq+"&meta="+curMeta+"&tok="+encodeURIComponent(tok));
                    xhr.onreadystatechange=function(){
                        if(xhr.readyState!==XMLHttpRequest.DONE)return;
                        if(_waitXhr===xhr)_waitXhr=null;
                        if(myGen!==_waitGen)return;
                        if(xhr.status===200){
                            try{
                                const res=JSON.parse(xhr.responseText);
                                if(typeof assistant._applyBrowserState==="function")assistant._applyBrowserState(res);
                                if(res.seq)inlineBrowserPane.applyFrameSeq(Number(res.seq));
                            }catch(e){}
                            Qt.callLater(function(){inlineBrowserPane.ensureWaitLoop();});
                        }else if(inlineBrowserPane.visible && assistant.browserOpen){
                            waitRetryTimer.restart();
                        }
                    };
                    xhr.send();
                }

                Timer {id:waitRetryTimer;interval:260;repeat:false;onTriggered:inlineBrowserPane.ensureWaitLoop()}
                // Fallback timer only when loopback HTTP isn't active yet
                Timer {
                    interval:140;repeat:true;running:inlineBrowserPane.visible && !!assistant.browserOpen && chat.visible && Number(assistant._httpPort||0)<=0
                    onTriggered:inlineBrowserPane.frameTick++
                }
                onVisibleChanged:{
                    if(visible){browserViewportBox.syncViewport();}
                    if(visible && assistant.browserOpen){pulseRefresh();browserResizeTimer.restart();}
                    else stopWaitLoop();
                }
                Component.onDestruction:stopWaitLoop()
                Connections {
                    target:chat.assistant
                    ignoreUnknownSignals:true
                    function onBrowserUpdated(){
                        if(Number(assistant._httpPort||0)>0){
                            inlineBrowserPane.applyFrameSeq(Number(assistant.browserFrameSeq||0));
                            inlineBrowserPane.ensureWaitLoop();
                        }else{
                            inlineBrowserPane.pulseRefresh();
                        }
                    }
                    function onBrowserOpenChanged(){
                        if(assistant.browserOpen){
                            browserViewportBox.syncViewport();
                            inlineBrowserPane.pulseRefresh();
                            browserResizeTimer.restart();
                            if(typeof assistant.setBrowserZoom==="function")assistant.setBrowserZoom(Number(assistant.browserZoom||1.0));
                        }else{
                            inlineBrowserPane.stopWaitLoop();
                            slot0.source="";slot1.source="";inlineBrowserPane.shownSeq=0;inlineBrowserPane._aspectResyncSeq=0;
                        }
                    }
                }
                Timer {
                    id:browserResizeTimer;interval:80;repeat:false
                    onTriggered:if(inlineBrowserPane.visible && assistant.browserOpen && typeof assistant.resizeBrowser==="function" && browserViewportBox.width>=240 && browserViewportBox.height>=180){
                        assistant.resizeBrowser(Math.max(240,Math.round(browserViewportBox.width-2)), Math.max(180,Math.round(browserViewportBox.height-2)));
                        inlineBrowserPane.pulseRefresh();
                    }
                }

                ColumnLayout {
                    anchors.fill:parent;spacing:6

                    // Address + Navigation + DPI + Zoom Bar
                    RowLayout {
                        Layout.fillWidth:true;spacing:4
                        IconTap {
                            implicitWidth:24;implicitHeight:24;text:"Geri";iconName:"back";reducedMotion:rootItem.reduceMotion
                            onClicked:{assistant.browserNav("back");inlineBrowserPane.pulseRefresh();}
                        }
                        IconTap {
                            implicitWidth:24;implicitHeight:24;text:"İleri";iconName:"back";iconRotation:180;reducedMotion:rootItem.reduceMotion
                            onClicked:{assistant.browserNav("forward");inlineBrowserPane.pulseRefresh();}
                        }
                        IconTap {
                            implicitWidth:24;implicitHeight:24;text:"Yenile";iconName:"reset";reducedMotion:rootItem.reduceMotion
                            onClicked:{assistant.browserNav("reload");inlineBrowserPane.pulseRefresh();}
                        }
                        Rectangle {
                            Layout.fillWidth:true;Layout.preferredHeight:28;radius:Style.radiusField;clip:true
                            color:"#1c1c22";border.width:1;border.color:browserUrlInput.activeFocus?chat.gold:chat.edge
                            C.TextField {
                                id:browserUrlInput
                                anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:8;clip:true
                                text:String(assistant.browserUrl || "https://www.google.com")
                                placeholderText:"Google'da ara veya URL yaz…";placeholderTextColor:chat.muted
                                color:chat.ink;font.pixelSize:chat.fs(11);background:Item{}
                                selectByMouse:true
                                onAccepted:{browserViewportBox.forceActiveFocus();assistant.openBrowser(browserUrlInput.text);inlineBrowserPane.pulseRefresh();}
                                Connections {
                                    target:chat.assistant;ignoreUnknownSignals:true
                                    function onBrowserUrlChanged(){if(!browserUrlInput.activeFocus)browserUrlInput.text=String(assistant.browserUrl || "https://www.google.com");}
                                }
                            }
                        }
                        C.AbstractButton {
                            objectName:"aiBrowserDpiBtn"
                            implicitWidth:36;implicitHeight:24;hoverEnabled:true
                            Accessible.name:assistant.browserDpi?"DPI koruması açık (ByeDPI / DoH)":"DPI koruması kapalı"
                            onClicked:if(typeof assistant.toggleBrowserDpi==="function")assistant.toggleBrowserDpi()
                            background:Rectangle{
                                radius:6;color:assistant.browserDpi?(parent.hovered?"#29261b":"#1e1d17"):(parent.hovered?Style.fillHover:"#1c1c22")
                                border.width:1;border.color:assistant.browserDpi?chat.gold:chat.edge
                            }
                            contentItem:Text{text:"DPI";color:assistant.browserDpi?chat.gold:chat.muted;font.pixelSize:chat.fs(9.5);font.weight:Font.DemiBold;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                        }
                        C.AbstractButton {
                            implicitWidth:20;implicitHeight:24;hoverEnabled:true;Accessible.name:"Sayfayı küçült"
                            onClicked:if(typeof assistant.setBrowserZoom==="function"){assistant.setBrowserZoom((Number(assistant.browserZoom||1.0))-0.1);inlineBrowserPane.pulseRefresh();}
                            background:Rectangle{radius:6;color:parent.hovered?Style.fillHover:"#1c1c22";border.width:1;border.color:chat.edge}
                            contentItem:Text{text:"−";color:chat.ink;font.pixelSize:chat.fs(11);horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                        }
                        C.AbstractButton {
                            implicitWidth:34;implicitHeight:24;hoverEnabled:true;Accessible.name:"Yakınlaştırmayı sıfırla"
                            onClicked:if(typeof assistant.setBrowserZoom==="function"){assistant.setBrowserZoom(1.0);inlineBrowserPane.pulseRefresh();}
                            background:Rectangle{radius:6;color:parent.hovered?Style.fillHover:"#1c1c22";border.width:1;border.color:chat.edge}
                            contentItem:Text{text:Math.round((Number(assistant.browserZoom||1.0))*100)+"%";color:chat.steel;font.pixelSize:chat.fs(9.5);horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                        }
                        C.AbstractButton {
                            implicitWidth:20;implicitHeight:24;hoverEnabled:true;Accessible.name:"Sayfayı büyüt"
                            onClicked:if(typeof assistant.setBrowserZoom==="function"){assistant.setBrowserZoom((Number(assistant.browserZoom||1.0))+0.1);inlineBrowserPane.pulseRefresh();}
                            background:Rectangle{radius:6;color:parent.hovered?Style.fillHover:"#1c1c22";border.width:1;border.color:chat.edge}
                            contentItem:Text{text:"+";color:chat.ink;font.pixelSize:chat.fs(11);horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                        }
                    }

                    // Flicker-free double-buffered viewport with accurate mouse & wheel delivery
                    Rectangle {
                        id:browserViewportBox
                        Layout.fillWidth:true;Layout.fillHeight:true
                        radius:Style.radiusField;color:"#0d0d11";clip:true
                        border.width:1;border.color:browserViewportBox.activeFocus?chat.gold:chat.edge
                        focus:true
                        function syncViewport(){
                            const vw=Math.round(width-2);
                            const vh=Math.round(height-2);
                            if(vw>=220 && vh>=160 && assistant && "browserViewportW" in assistant){
                                assistant.browserViewportW=vw;
                                assistant.browserViewportH=vh;
                            }
                            if(inlineBrowserPane.visible && assistant && assistant.browserOpen && vw>=240 && vh>=180){
                                browserResizeTimer.restart();
                            }
                        }
                        function checkFrameAspect(img){
                            if(!inlineBrowserPane.visible || !assistant || !assistant.browserOpen || typeof assistant.resizeBrowser!=="function")return;
                            if(img.width<220 || img.height<160 || img.paintedWidth<=0 || img.paintedHeight<=0)return;
                            const boxRatio=img.width/img.height;
                            const imgRatio=img.paintedWidth/img.paintedHeight;
                            if((Math.abs(boxRatio-imgRatio)>0.025 || Math.abs(img.width-img.paintedWidth)>4 || Math.abs(img.height-img.paintedHeight)>4) && inlineBrowserPane._aspectResyncSeq!==inlineBrowserPane.shownSeq){
                                inlineBrowserPane._aspectResyncSeq=inlineBrowserPane.shownSeq;
                                assistant.resizeBrowser(Math.max(240,Math.round(width-2)), Math.max(180,Math.round(height-2)), true);
                            }
                        }
                        Component.onCompleted:syncViewport()
                        onWidthChanged:syncViewport()
                        onHeightChanged:syncViewport()

                        function normPoint(px,py){
                            const activeImg=inlineBrowserPane.activeSlot===0?slot0:slot1;
                            const pw=(activeImg.paintedWidth>10)?activeImg.paintedWidth:width;
                            const ph=(activeImg.paintedHeight>10)?activeImg.paintedHeight:height;
                            const ox=(width-pw)/2;const oy=(height-ph)/2;
                            return {nx:Math.max(0,Math.min(1,(px-ox)/pw)), ny:Math.max(0,Math.min(1,(py-oy)/ph))};
                        }

                        Image {
                            id:slot0
                            anchors.fill:parent;anchors.margins:1
                            fillMode:Image.PreserveAspectFit;smooth:true;cache:true;asynchronous:true
                            z:inlineBrowserPane.activeSlot===0?2:1
                            visible:status===Image.Ready && (inlineBrowserPane.activeSlot===0 || slot1.status!==Image.Ready)
                            onStatusChanged:if(status===Image.Ready && source!==""){
                                if(inlineBrowserPane.activeSlot!==0)inlineBrowserPane.activeSlot=0;
                                browserViewportBox.checkFrameAspect(slot0);
                            }
                        }
                        Image {
                            id:slot1
                            anchors.fill:parent;anchors.margins:1
                            fillMode:Image.PreserveAspectFit;smooth:true;cache:true;asynchronous:true
                            z:inlineBrowserPane.activeSlot===1?2:1
                            visible:status===Image.Ready && (inlineBrowserPane.activeSlot===1 || slot0.status!==Image.Ready)
                            onStatusChanged:if(status===Image.Ready && source!==""){
                                if(inlineBrowserPane.activeSlot!==1)inlineBrowserPane.activeSlot=1;
                                browserViewportBox.checkFrameAspect(slot1);
                            }
                        }
                        // Fallback single-file view only when HTTP loopback hasn't connected yet
                        Image {
                            id:fallbackView
                            anchors.fill:parent;anchors.margins:1
                            fillMode:Image.PreserveAspectFit;smooth:true;cache:false;asynchronous:false
                            visible:slot0.status!==Image.Ready && slot1.status!==Image.Ready && Number(assistant._httpPort||0)<=0 && !!assistant.browserFramePath
                            source:(visible && assistant.browserFramePath)?("file://"+assistant.browserFramePath+"?t="+inlineBrowserPane.frameTick):""
                        }
                        Text {
                            anchors.centerIn:parent
                            visible:slot0.status!==Image.Ready && slot1.status!==Image.Ready && !fallbackView.visible
                            text:assistant.browserLoading?"Sayfa yükleniyor…":"Tarayıcı açılıyor…"
                            color:chat.muted;font.pixelSize:chat.fs(11)
                        }

                        MouseArea {
                            id:browserMouseArea
                            anchors.fill:parent
                            acceptedButtons:Qt.LeftButton | Qt.BackButton | Qt.ForwardButton
                            onClicked:function(mouse){
                                browserViewportBox.forceActiveFocus();
                                if(mouse.button===Qt.BackButton){assistant.browserNav("back");return;}
                                if(mouse.button===Qt.ForwardButton){assistant.browserNav("forward");return;}
                                const c=browserViewportBox.normPoint(mouse.x,mouse.y);
                                assistant.browserMouseClick(c.nx,c.ny);
                                inlineBrowserPane.pulseRefresh();
                            }
                        }
                        WheelHandler {
                            objectName:"aiBrowserWheelHandler"
                            target:null
                            acceptedDevices:PointerDevice.Mouse | PointerDevice.TouchPad
                            enabled:inlineBrowserPane.visible && !!assistant.browserOpen
                            onWheel:function(event){
                                const hasPx=event.pixelDelta && (Math.abs(event.pixelDelta.y)>0 || Math.abs(event.pixelDelta.x)>0);
                                const dy=hasPx?event.pixelDelta.y:(event.angleDelta?event.angleDelta.y*0.85:0);
                                const dx=hasPx?event.pixelDelta.x:(event.angleDelta?event.angleDelta.x*0.85:0);
                                if((event.modifiers & Qt.ControlModifier) && typeof assistant.setBrowserZoom==="function"){
                                    const dz=dy>0?0.1:-0.1;
                                    assistant.setBrowserZoom((Number(assistant.browserZoom||1.0))+dz);
                                }else if(Math.abs(dy)>0 || Math.abs(dx)>0){
                                    const px=(typeof event.x==="number")?event.x:(browserViewportBox.width/2);
                                    const py=(typeof event.y==="number")?event.y:(browserViewportBox.height/2);
                                    const c=browserViewportBox.normPoint(px,py);
                                    assistant.browserWheel(dy,dx,c.nx,c.ny);
                                }
                                event.accepted=true;
                            }
                        }
                        Keys.onPressed:function(event){
                            if(event.key===Qt.Key_Return || event.key===Qt.Key_Enter || event.key===Qt.Key_Backspace || event.key===Qt.Key_Tab || event.key===Qt.Key_Escape || event.text){
                                assistant.browserKey(event.text||"", event.key);
                                inlineBrowserPane.pulseRefresh();
                                event.accepted=true;
                            }
                        }
                    }

                    // Bottom height drag handle (plus double-click maximize)
                    Item {
                        id:browserHeightGrip
                        objectName:"aiBrowserHeightGrip"
                        visible:sideWorkspacePane.isWebMode
                        Layout.fillWidth:true;Layout.preferredHeight:8
                        Rectangle {
                            anchors.centerIn:parent
                            width:heightGripMouse.containsMouse || heightGripMouse.pressed?64:38
                            height:heightGripMouse.containsMouse || heightGripMouse.pressed?3:2
                            radius:1.5
                            color:heightGripMouse.containsMouse || heightGripMouse.pressed?chat.gold:chat.edge
                            opacity:heightGripMouse.containsMouse || heightGripMouse.pressed?1.0:0.55
                        }
                        MouseArea {
                            id:heightGripMouse
                            anchors.fill:parent
                            hoverEnabled:true
                            cursorShape:Qt.SizeVerCursor
                            property real startY:0
                            property int startH:600
                            onPressed:function(mouse){
                                startY=mapToGlobal(mouse.x,mouse.y).y;
                                startH=sideWorkspacePane.browserPaneH;
                            }
                            onPositionChanged:function(mouse){
                                if(!pressed)return;
                                const gy=mapToGlobal(mouse.x,mouse.y).y;
                                sideWorkspacePane.setPaneHeight(Math.round(startH+(gy-startY)));
                            }
                            onDoubleClicked:sideWorkspacePane.toggleMaximizeBrowser()
                        }
                    }
                }
            }

            // 2) Embedded PTY Terminal (keeps objectNames aiInlineTerminalPane/Input/Output for UI tests)
            Rectangle {
                id:inlineTermPane
                objectName:"aiInlineTerminalPane"
                visible:chat.activeSideTab==="terminal"
                Layout.fillWidth:true;Layout.fillHeight:true
                radius:Style.radiusField;color:"#0e0e12"
                border.width:1;border.color:termInput.activeFocus?chat.gold:chat.edge
                property var cmdHistory:[]
                property int histIndex:-1

                ColumnLayout {
                    anchors.fill:parent;anchors.margins:8;spacing:6
                    RowLayout {
                        Layout.fillWidth:true;spacing:6
                        IslandIcon {Layout.preferredWidth:14;Layout.preferredHeight:14;iconName:"terminal";tint:chat.gold}
                        Text {
                            Layout.fillWidth:true;elide:Text.ElideMiddle;textFormat:Text.PlainText
                            text:I18n.t(rootItem,"ai.terminal_title")+(inlineTerm.cwd?(" · "+inlineTerm.cwd.split("/").pop()):"")
                            color:chat.ink;font.pixelSize:chat.fs(11);font.weight:Font.DemiBold
                        }
                        IconTap {
                            implicitWidth:24;implicitHeight:24
                            text:I18n.t(rootItem,"ai.terminal_interrupt");iconName:"close";reducedMotion:rootItem.reduceMotion
                            enabled:inlineTerm.running
                            onClicked:{inlineTerm.sendInterrupt();termInput.forceActiveFocus();}
                        }
                        IconTap {
                            implicitWidth:24;implicitHeight:24
                            text:I18n.t(rootItem,"ai.terminal_clear");iconName:"trash";reducedMotion:rootItem.reduceMotion
                            onClicked:{inlineTerm.clear();termInput.forceActiveFocus();}
                        }
                        IconTap {
                            objectName:"aiInlineTerminalCloseBtn"
                            implicitWidth:24;implicitHeight:24
                            text:I18n.t(rootItem,"common.close");iconName:"go-previous";reducedMotion:rootItem.reduceMotion
                            onClicked:{if(chat.terminalOpen)chat.toggleInlineTerminal();entry.forceActiveFocus();}
                        }
                    }

                    Flickable {
                        id:termScroll
                        Layout.fillWidth:true;Layout.fillHeight:true
                        clip:true;contentWidth:width;contentHeight:termOutText.implicitHeight
                        boundsBehavior:Flickable.StopAtBounds;flickableDirection:Flickable.VerticalFlick
                        TextEdit {
                            id:termOutText
                            objectName:"aiInlineTerminalOutput"
                            width:termScroll.width
                            readOnly:true;selectByMouse:true;wrapMode:TextEdit.WrapAnywhere
                            text:inlineTerm.outputText
                            textFormat:TextEdit.PlainText
                            color:"#d9dde4"
                            selectionColor:Style.fillPress;selectedTextColor:chat.ink
                            font.family:Style.fontMono;font.pixelSize:chat.fs(10.5)
                        }
                    }

                    Rectangle {
                        Layout.fillWidth:true;Layout.preferredHeight:32;radius:8
                        color:chat.panel;border.width:1;border.color:termInput.activeFocus?chat.gold:chat.edge
                        RowLayout {
                            anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:6;spacing:4
                            Text {text:"$";color:chat.gold;font.family:Style.fontMono;font.pixelSize:chat.fs(11);font.weight:Font.DemiBold}
                            C.TextField {
                                id:termInput
                                objectName:"aiInlineTerminalInput"
                                Layout.fillWidth:true
                                placeholderText:I18n.t(rootItem,"ai.terminal_placeholder");placeholderTextColor:chat.muted
                                color:chat.ink;selectionColor:Style.fillPress;selectedTextColor:chat.ink
                                font.family:Style.fontMono;font.pixelSize:chat.fs(11);background:Item{}
                                selectByMouse:true
                                onAccepted:{
                                    const c=termInput.text;
                                    if(c.trim()){
                                        const nxt=inlineTermPane.cmdHistory.slice(-40);
                                        if(!nxt.length || nxt[nxt.length-1]!==c)nxt.push(c);
                                        inlineTermPane.cmdHistory=nxt;
                                    }
                                    inlineTermPane.histIndex=-1;
                                    if(!inlineTerm.running){
                                        const rdir=(assistant && assistant.fileRoots && assistant.fileRoots.length)?String(assistant.fileRoots[0]):"";
                                        inlineTerm.start(rdir);
                                    }
                                    inlineTerm.sendCommand(c);
                                    termInput.clear();
                                }
                                Keys.onPressed:function(ev){
                                    if((ev.modifiers & Qt.ControlModifier) && ev.key===Qt.Key_C){inlineTerm.sendInterrupt();ev.accepted=true;return;}
                                    if((ev.modifiers & Qt.ControlModifier) && ev.key===Qt.Key_L){inlineTerm.clear();ev.accepted=true;return;}
                                    if(ev.key===Qt.Key_Up && inlineTermPane.cmdHistory.length>0){
                                        const nextIdx=inlineTermPane.histIndex<0?inlineTermPane.cmdHistory.length-1:Math.max(0,inlineTermPane.histIndex-1);
                                        inlineTermPane.histIndex=nextIdx;
                                        termInput.text=inlineTermPane.cmdHistory[nextIdx]||"";
                                        termInput.cursorPosition=termInput.length;
                                        ev.accepted=true;
                                    }else if(ev.key===Qt.Key_Down && inlineTermPane.histIndex>=0){
                                        const nextIdx=inlineTermPane.histIndex+1;
                                        if(nextIdx>=inlineTermPane.cmdHistory.length){
                                            inlineTermPane.histIndex=-1;
                                            termInput.clear();
                                        }else{
                                            inlineTermPane.histIndex=nextIdx;
                                            termInput.text=inlineTermPane.cmdHistory[nextIdx]||"";
                                            termInput.cursorPosition=termInput.length;
                                        }
                                        ev.accepted=true;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 3) Inline File Explorer (browses authorized fileRoots via sandboxed files tool + previews files)
            Item {
                id:inlineFilesPane
                objectName:"aiInlineFilesPane"
                visible:chat.activeSideTab==="files"
                Layout.fillWidth:true;Layout.fillHeight:true
                property string currentPath:""
                property var entries:[]
                property string previewPath:""
                property string previewText:""
                property string loadErr:""
                Native.LinuxTools {
                    id:explorerRunner
                    helper:Qt.resolvedUrl("../code/linux_tools.py")
                    onChanged:{
                        if(explorerRunner.busy)return;
                        if(explorerRunner.error){inlineFilesPane.loadErr=explorerRunner.error;return;}
                        const d=explorerRunner.data||{};
                        inlineFilesPane.loadErr="";
                        if(d.tool==="list"){
                            inlineFilesPane.currentPath=String(d.path||"");
                            inlineFilesPane.entries=Array.isArray(d.entries)?d.entries:[];
                        }else if(d.tool==="read"){
                            inlineFilesPane.previewPath=String(d.path||"");
                            inlineFilesPane.previewText=String(d.content||"");
                        }
                    }
                }
                function openDir(pathStr){
                    if(!assistant || !assistant.fileRoots || !assistant.fileRoots.length || explorerRunner.busy)return;
                    previewPath="";previewText="";
                    explorerRunner.query("files",JSON.stringify({roots:assistant.fileRoots,tool:"list",path:String(pathStr||"")}));
                }
                function openFile(pathStr){
                    if(!assistant || !assistant.fileRoots || !assistant.fileRoots.length || explorerRunner.busy)return;
                    explorerRunner.query("files",JSON.stringify({roots:assistant.fileRoots,tool:"read",path:String(pathStr||""),offset:0}));
                }
                onVisibleChanged:if(visible && assistant && assistant.fileRoots && assistant.fileRoots.length)openDir(currentPath)

                ColumnLayout {
                    anchors.fill:parent;spacing:6
                    Column {
                        visible:!(assistant && assistant.fileRoots && assistant.fileRoots.length)
                        Layout.fillWidth:true;Layout.alignment:Qt.AlignVCenter;spacing:10
                        Text {
                            width:parent.width;horizontalAlignment:Text.AlignHCenter;wrapMode:Text.Wrap
                            text:"Dosya Gezgini için önce klasör erişimini aç.";color:chat.steel;font.pixelSize:chat.fs(12)
                        }
                        NotchPillButton {
                            anchors.horizontalCenter:parent.horizontalCenter
                            textScale:rootItem.setting("fontScale",115);reducedMotion:rootItem.reduceMotion
                            text:I18n.t(rootItem,"ai.open_folders")
                            onClicked:{assistant.quickEnableFoldersRequested();Qt.callLater(function(){inlineFilesPane.openDir("");});}
                        }
                    }
                    RowLayout {
                        visible:!!(assistant && assistant.fileRoots && assistant.fileRoots.length)
                        Layout.fillWidth:true;spacing:4
                        IconTap {
                            implicitWidth:24;implicitHeight:24;text:"Üst klasör";iconName:"back";reducedMotion:rootItem.reduceMotion
                            onClicked:{
                                const cur=inlineFilesPane.currentPath;
                                const idx=cur.lastIndexOf("/");
                                inlineFilesPane.openDir(idx>0?cur.slice(0,idx):"");
                            }
                        }
                        Rectangle {
                            Layout.fillWidth:true;Layout.preferredHeight:26;radius:6;color:"#1c1c22";border.width:1;border.color:chat.edge
                            Text {
                                anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:8;verticalAlignment:Text.AlignVCenter
                                elide:Text.ElideLeft;textFormat:Text.PlainText
                                text:inlineFilesPane.currentPath || (assistant.fileRoots[0]||"")
                                color:chat.ink;font.pixelSize:chat.fs(10.5)
                            }
                        }
                        IconTap {
                            implicitWidth:24;implicitHeight:24;text:"Yenile";iconName:"reset";reducedMotion:rootItem.reduceMotion
                            onClicked:inlineFilesPane.openDir(inlineFilesPane.currentPath)
                        }
                    }
                    Row {
                        visible:!!(assistant && assistant.fileRoots && assistant.fileRoots.length>1)
                        Layout.fillWidth:true;spacing:4
                        Repeater {
                            model:assistant.fileRoots||[]
                            delegate:NotchPillButton {
                                required property string modelData
                                textScale:rootItem.setting("fontScale",115);reducedMotion:rootItem.reduceMotion
                                text:modelData.split("/").pop()||modelData
                                onClicked:inlineFilesPane.openDir(modelData)
                            }
                        }
                    }
                    Text {visible:!!inlineFilesPane.loadErr;Layout.fillWidth:true;text:inlineFilesPane.loadErr;color:chat.alert;font.pixelSize:chat.fs(10);wrapMode:Text.Wrap}
                    ListView {
                        visible:!!(assistant && assistant.fileRoots && assistant.fileRoots.length) && !inlineFilesPane.previewPath
                        Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:3
                        boundsBehavior:Flickable.StopAtBounds
                        model:inlineFilesPane.entries
                        delegate:Rectangle {
                            required property var modelData
                            width:ListView.view.width;height:28;radius:6
                            color:rowMouse.containsMouse?"#202128":"#17171d"
                            RowLayout {
                                anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:8;spacing:6
                                IslandIcon {Layout.preferredWidth:13;Layout.preferredHeight:13;iconName:modelData.folder?"folder":"sparkles";tint:modelData.folder?chat.gold:chat.steel}
                                Text {Layout.fillWidth:true;text:modelData.name;elide:Text.ElideRight;textFormat:Text.PlainText;color:chat.ink;font.pixelSize:chat.fs(11)}
                                Text {visible:!modelData.folder;text:modelData.size>1024?(Math.round(modelData.size/1024)+" KB"):(modelData.size+" B");color:chat.muted;font.pixelSize:chat.fs(9.5)}
                            }
                            MouseArea {
                                id:rowMouse;anchors.fill:parent;hoverEnabled:true
                                onClicked:{
                                    const base=inlineFilesPane.currentPath;
                                    const full=base.replace(/\/+$/,"")+"/"+modelData.name;
                                    if(modelData.folder)inlineFilesPane.openDir(full);
                                    else inlineFilesPane.openFile(full);
                                }
                            }
                        }
                    }
                    ColumnLayout {
                        visible:!!inlineFilesPane.previewPath
                        Layout.fillWidth:true;Layout.fillHeight:true;spacing:6
                        RowLayout {
                            Layout.fillWidth:true;spacing:6
                            IconTap {implicitWidth:24;implicitHeight:24;text:"Listeye dön";iconName:"back";reducedMotion:rootItem.reduceMotion;onClicked:{inlineFilesPane.previewPath="";inlineFilesPane.previewText="";}}
                            Text {Layout.fillWidth:true;text:inlineFilesPane.previewPath.split("/").pop();elide:Text.ElideMiddle;color:chat.gold;font.pixelSize:chat.fs(11);font.weight:Font.DemiBold}
                            NotchPillButton {
                                textScale:rootItem.setting("fontScale",115);reducedMotion:rootItem.reduceMotion;text:"Sohbete ekle"
                                onClicked:{entry.text=(entry.text?entry.text+" ":"")+inlineFilesPane.previewPath+" ";entry.forceActiveFocus();}
                            }
                        }
                        Flickable {
                            Layout.fillWidth:true;Layout.fillHeight:true;clip:true
                            contentWidth:width;contentHeight:filePreviewEdit.implicitHeight;boundsBehavior:Flickable.StopAtBounds
                            TextEdit {
                                id:filePreviewEdit;width:parent.width;readOnly:true;selectByMouse:true;wrapMode:TextEdit.WrapAnywhere
                                text:inlineFilesPane.previewText;textFormat:TextEdit.PlainText;color:"#d8dce4"
                                font.family:Style.fontMono;font.pixelSize:chat.fs(10.5)
                            }
                        }
                    }
                }
            }

            // 4) Inline Side Chat (parallel local-model mini-chat that doesn't pollute main thread)
            Item {
                id:inlineSideChatPane
                objectName:"aiInlineSideChatPane"
                visible:chat.activeSideTab==="sidechat"
                Layout.fillWidth:true;Layout.fillHeight:true
                property var sideMessages:[]
                property bool sideBusy:false
                function sendSide(){
                    const q=sideInput.text.trim();
                    if(!q || sideBusy)return;
                    sideInput.clear();
                    const next=sideMessages.concat([{role:"user",content:q}]);
                    sideMessages=next;sideBusy=true;
                    assistant.askQuickSide(q,next.slice(0,-1),function(ans,_ok){
                        inlineSideChatPane.sideBusy=false;
                        inlineSideChatPane.sideMessages=inlineSideChatPane.sideMessages.concat([{role:"assistant",content:ans}]);
                        Qt.callLater(function(){if(sideScroll.contentHeight>sideScroll.height)sideScroll.contentY=sideScroll.contentHeight-sideScroll.height;});
                    });
                }

                ColumnLayout {
                    anchors.fill:parent;spacing:6
                    RowLayout {
                        Layout.fillWidth:true;spacing:6
                        Text {Layout.fillWidth:true;text:"Hızlı Yan Sohbet ("+(assistant.model||"Yerel")+")";elide:Text.ElideRight;color:chat.steel;font.pixelSize:chat.fs(10.5)}
                        IconTap {implicitWidth:24;implicitHeight:24;text:"Temizle";iconName:"trash";reducedMotion:rootItem.reduceMotion;enabled:!inlineSideChatPane.sideBusy && inlineSideChatPane.sideMessages.length>0;onClicked:inlineSideChatPane.sideMessages=[]}
                    }
                    Flickable {
                        id:sideScroll
                        Layout.fillWidth:true;Layout.fillHeight:true;clip:true
                        contentWidth:width;contentHeight:sideCol.implicitHeight;boundsBehavior:Flickable.StopAtBounds
                        Column {
                            id:sideCol;width:sideScroll.width;spacing:8
                            Text {
                                visible:inlineSideChatPane.sideMessages.length===0
                                width:parent.width;wrapMode:Text.Wrap;color:chat.muted;font.pixelSize:chat.fs(11)
                                text:"Ana sohbet bağlamını bozmadan hızlı sorular sorabilir, not veya taslak hazırlatabilirsin."
                            }
                            Repeater {
                                model:inlineSideChatPane.sideMessages
                                delegate:Rectangle {
                                    required property var modelData
                                    readonly property bool isMe:modelData.role==="user"
                                    width:Math.min(sideCol.width-8,sideMsgTxt.implicitWidth+20)
                                    height:sideMsgTxt.implicitHeight+14
                                    x:isMe?sideCol.width-width:0
                                    radius:10;color:isMe?chat.smoke:"#1a1b22"
                                    border.width:1;border.color:isMe?Style.solidEdge:"transparent"
                                    TextEdit {
                                        id:sideMsgTxt;x:10;y:7
                                        width:Math.min(sideCol.width-28,implicitWidth)
                                        readOnly:true;selectByMouse:true;wrapMode:TextEdit.Wrap
                                        text:modelData.content;textFormat:TextEdit.PlainText;color:chat.ink;font.pixelSize:chat.fs(11.5)
                                    }
                                }
                            }
                            Text {visible:inlineSideChatPane.sideBusy;text:"Yanıtlanıyor…";color:chat.gold;font.pixelSize:chat.fs(10.5)}
                        }
                    }
                    Rectangle {
                        Layout.fillWidth:true;Layout.preferredHeight:34;radius:8
                        color:chat.panel;border.width:1;border.color:sideInput.activeFocus?chat.gold:chat.edge
                        RowLayout {
                            anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:4;spacing:4
                            C.TextField {
                                id:sideInput;objectName:"aiSideChatInput";Layout.fillWidth:true
                                placeholderText:"Yan sohbette sor…";placeholderTextColor:chat.muted
                                color:chat.ink;font.pixelSize:chat.fs(11.5);background:Item{}
                                enabled:!inlineSideChatPane.sideBusy;selectByMouse:true;onAccepted:inlineSideChatPane.sendSide()
                            }
                            IconTap {implicitWidth:26;implicitHeight:26;text:"Gönder";iconName:"back";iconRotation:180;reducedMotion:rootItem.reduceMotion;enabled:!inlineSideChatPane.sideBusy && !!sideInput.text.trim();onClicked:inlineSideChatPane.sendSide()}
                        }
                    }
                }
            }
        }
        // Bottom-right diagonal corner grip (simultaneously resizes width & height)
        Item {
            id:browserCornerGrip
            objectName:"aiBrowserCornerGrip"
            visible:sideWorkspacePane.isWebMode
            anchors.right:parent.right;anchors.bottom:parent.bottom;anchors.margins:2
            width:14;height:14;z:20
            readonly property bool hot:cornerGripMouse.containsMouse || cornerGripMouse.pressed
            Rectangle {
                width:9;height:1.5;radius:1;rotation:-45;antialiasing:true
                anchors.right:parent.right;anchors.bottom:parent.bottom;anchors.rightMargin:1;anchors.bottomMargin:4
                color:browserCornerGrip.hot?chat.gold:chat.edge;opacity:browserCornerGrip.hot?1.0:0.7
            }
            Rectangle {
                width:5;height:1.5;radius:1;rotation:-45;antialiasing:true
                anchors.right:parent.right;anchors.bottom:parent.bottom;anchors.rightMargin:1;anchors.bottomMargin:1
                color:browserCornerGrip.hot?chat.gold:chat.edge;opacity:browserCornerGrip.hot?1.0:0.7
            }
            MouseArea {
                id:cornerGripMouse
                anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.SizeFDiagCursor
                property real startX:0
                property real startY:0
                property int startW:680
                property int startH:600
                onPressed:function(mouse){
                    const gp=mapToGlobal(mouse.x,mouse.y);
                    startX=gp.x;startY=gp.y;
                    startW=sideWorkspacePane.browserPaneW;
                    startH=sideWorkspacePane.browserPaneH;
                }
                onPositionChanged:function(mouse){
                    if(!pressed)return;
                    const gp=mapToGlobal(mouse.x,mouse.y);
                    sideWorkspacePane.setPaneSize(Math.round(startW+(gp.x-startX)), Math.round(startH+(gp.y-startY)));
                }
                onDoubleClicked:sideWorkspacePane.toggleMaximizeBrowser()
            }
        }
    }
    // Card text: invisible, direction and line-separator characters written out as \uXXXX (the helper already
    // refuses most of them; this is the second line of defence for the path, the reason and the diff).
    function shown(text){
        return String(text===undefined||text===null?"":text).replace(/[\u0000-\u0008\u000b-\u001f\u007f-\u009f\u00a0\u00ad\u034f\u061c\u115f\u1160\u17b4\u17b5\u180b-\u180f\u2000-\u200f\u2028-\u202f\u205f-\u206f\u2800\u3000\u3164\ufe00-\ufe0d\ufeff\uffa0\ufff9-\ufffb]|[\ud800-\udbff][\udc00-\udfff]|[\ud800-\udfff]/g,function(c){
            if(c.length===2){const code=(c.charCodeAt(0)-0xd800)*0x400+(c.charCodeAt(1)-0xdc00)+0x10000;return (code>=0xe0000 && code<0xe1000) || code>=0xf0000?"\\u{"+code.toString(16)+"}":c;}
            return "\\u"+("000"+c.charCodeAt(0).toString(16)).slice(-4);
        });
    }
    function cleanReply(raw){
        let s=String(raw===undefined||raw===null?"":raw);
        s=s.replace(/\*\*([^*]+)\*\*/g,"$1").replace(/__([^_]+)__/g,"$1").replace(/^#{1,4}\s+/gm,"");
        return s;
    }
    function submit(){if(!entry.text.trim() || assistant.busy)return;chat.historyOpen=false;chat.armedChat="";assistant.send(entry.text);entry.clear();}
}
