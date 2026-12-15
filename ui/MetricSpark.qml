import QtQuick
Canvas {
    property var values:[]
    property color lineColor:"#d9d9d9"
    onValuesChanged:requestPaint()
    onWidthChanged:requestPaint()
    onPaint:{
        const ctx=getContext("2d");ctx.reset();
        if(!values.length)return;
        ctx.strokeStyle=lineColor;ctx.lineWidth=1.5;ctx.beginPath();
        for(let i=0;i<values.length;i++){
            const x=i*Math.max(1,width)/Math.max(1,values.length-1);
            const y=height-1-Math.max(0,Math.min(100,values[i]))*(height-2)/100;
            if(i===0)ctx.moveTo(x,y);else ctx.lineTo(x,y);
        }
        if(values.length===1){const y=height-1-values[0]*(height-2)/100;ctx.lineTo(width,y);}
        ctx.stroke();
    }
}
