import QtQuick
import "native" as Native
Item {
    id:monitor
    required property var rootItem
    visible:false
    property var warned:({})
    Native.LinuxTools {
        id:reader
        helper:Qt.resolvedUrl("../code/linux_tools.py")
        onChanged:{
            if(busy || data.kind!=="power")return;
            const battery=(data.items||[]).find(item=>/\/BAT\d+$/.test(item.id||""));
            monitor.rootItem.laptopBattery={level:battery?battery.value:-1,status:battery?battery.subtitle:""};
            const next=Object.assign({},monitor.warned);
            for(const item of data.items||[]){
                if(item.value===undefined)continue;
                if(item.value>25 || /^(charging|full)$/i.test(item.subtitle)){delete next[item.id];continue;}
                if(item.value<=20 && !next[item.id]){next[item.id]=true;if(monitor.rootItem.setting("accessoryAlerts",true))monitor.rootItem.triggerAlert(item.title,"Pil seviyesi %"+item.value,"battery-low");}
            }
            monitor.warned=next;
        }
    }
    // Runs while the island is hidden on purpose: low-battery alerts must fire then. "power" reads only
    // /sys/class/power_supply (no lsusb / bluetoothctl subprocesses every minute, unlike "devices").
    Timer{interval:60000;running:true;repeat:true;onTriggered:if(!reader.busy)reader.refresh("power")}
    // First read right away so the battery ring does not wait a full minute after start.
    Component.onCompleted:if(!reader.busy)reader.refresh("power")
}
