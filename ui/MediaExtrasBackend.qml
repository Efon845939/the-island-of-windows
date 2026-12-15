import QtQuick
import "native" as Native
Item {
    id:extra
    visible:false
    property var player:null
    property string lyrics:""
    property var lines:[]
    property string error:""
    property bool loading:false
    property var request:null
    property int serial:0
    property double blockedUntil:0
    property var cache:({})
    readonly property string trackKey:player ? player.track+"|"+player.artist : ""
    readonly property var queue: queueBackend
    Native.LinuxTools {id:queueBackend;helper:Qt.resolvedUrl("../code/linux_tools.py")}
    function selection(){return JSON.stringify({identity:player ? player.identity : "",pid:player ? player.instancePid || 0 : 0});}
    function loadQueue(){if(player)queueBackend.query("queue",selection());}
    onTrackKeyChanged:{serial++;if(request)request.abort();request=null;loading=false;lyrics="";lines=[];error="";}
    function loadLyrics(force){
        if(loading)return;
        if(Date.now()<blockedUntil){error="Servis beklememizi istiyor. Biraz sonra yeniden dene.";return;}
        if(!force && cache[trackKey]){lyrics=cache[trackKey].lyrics;lines=cache[trackKey].lines;error="";return;}
        if(!player || !player.track || !player.artist){error="Oynatıcı parça ve sanatçı bilgisini paylaşmıyor.";return;}
        const ticket=++serial;if(request)request.abort();
        loading=true;error="";lyrics="";lines=[];
        const xhr=new XMLHttpRequest();request=xhr;
        xhr.open("GET","https://lrclib.net/api/get?track_name="+encodeURIComponent(player.track)+"&artist_name="+encodeURIComponent(player.artist));
        xhr.setRequestHeader("X-User-Agent","EfonDynamicIsland/4.0 (Linux adaptation; https://github.com/vorssaint/vorssaint-utils)");
        xhr.onreadystatechange=function(){
            if(ticket!==serial || xhr.readyState!==XMLHttpRequest.DONE)return;
            loading=false;request=null;timeout.stop();
            if(xhr.status===429 || xhr.status===503)blockedUntil=Date.now()+Math.max(1,Number(xhr.getResponseHeader("Retry-After"))||60)*1000+Math.random()*3000;
            if(xhr.status!==200){error=xhr.status===404?"Bu parça için şarkı sözü bulunamadı.":"Şarkı sözü servisine ulaşılamadı.";return;}
            try{
                const data=JSON.parse(xhr.responseText);lyrics=data.plainLyrics||"";
                if(data.syncedLyrics){const parsed=[];for(const row of data.syncedLyrics.split("\n")){const match=row.match(/^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$/);if(match)parsed.push({time:Number(match[1])*60+Number(match[2]),text:match[3]});}lines=parsed;}
                if(lyrics || lines.length){const next=Object.assign({},cache);next[trackKey]={lyrics:lyrics,lines:lines};if(Object.keys(next).length>20)delete next[Object.keys(next)[0]];cache=next;}
                if(!lyrics && !lines.length)error=data.instrumental?"Bu parça enstrümantal.":"Şarkı sözü bulunamadı.";
            }catch(e){error="Şarkı sözü yanıtı okunamadı.";}
        };
        timeout.restart();xhr.send();
    }
    Timer{id:timeout;interval:15000;onTriggered:{extra.serial++;if(extra.request)extra.request.abort();extra.request=null;extra.loading=false;extra.error="Şarkı sözü isteği zaman aşımına uğradı.";}}
    Component.onDestruction:{if(request)request.abort();}
}
