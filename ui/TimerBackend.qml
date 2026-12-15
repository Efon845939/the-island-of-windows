import QtQuick
QtObject {
    id: timer
    property bool running:false
    property bool stopwatch:false
    property int duration:300
    property double elapsed:0
    property double started:0
    property double held:0
    property var laps:[]
    readonly property double seconds:stopwatch ? elapsed : Math.max(0,duration-elapsed)
    signal finished()
    function start(){if(running)return;started=Date.now();running=true;}
    function pause(){if(!running)return;held=elapsed;running=false;}
    function reset(){running=false;elapsed=0;held=0;laps=[];}
    function format(value){const n=Math.floor(value);return Math.floor(n/60).toString().padStart(2,"0")+":"+(n%60).toString().padStart(2,"0");}
    property Timer ticker:Timer {
        interval:100;running:timer.running;repeat:true
        onTriggered:{timer.elapsed=timer.held+(Date.now()-timer.started)/1000;if(!timer.stopwatch && timer.elapsed>=timer.duration){timer.running=false;timer.elapsed=timer.duration;timer.held=timer.duration;timer.finished();}}
    }
}
