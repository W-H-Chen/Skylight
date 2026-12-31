// The same scales, calendar ticks, gap detection and monotone interpolation as HarmonyOS.
const midpoint=p=>(p.first+p.last)/2;
const plot=$('plot'), lines=$('lines'), front=$('guide'), tooltip=$('tip');
let scale, chart, selection=-1, drag=null, dismiss, paintFrame=0;
function formatMetric(i,v) { return displayValue(i,v)+(v===null?'':' '+METRICS[i].unit); }
function precision(ctx,n) { return n.toFixed(ctx.tick<1?1:0); }
function circle(ctx,x,y,r,color) {
    ctx.fillStyle=color; ctx.beginPath(); ctx.arc(x,y,r,0,2*Math.PI); ctx.fill();
}
function prepare(layer,w,h) {
    const density=Math.max(1,Math.min(3,window.devicePixelRatio || 1));
    const width=Math.round(w*density),height=Math.round(h*density);
    if(layer.width!==width || layer.height!==height){layer.width=width;layer.height=height;}
    const ctx=layer.getContext('2d');
    ctx.setTransform(width/w,0,0,height/h,0,0);
    ctx.clearRect(0,0,w,h);
    return ctx;
}
function axes(ctx,s,w) {
    ctx.save();
    ctx.font=(w>=420?15:12)+'px sans-serif';
    ctx.fillStyle=env.dark?'#B9C3C6':'#727678';
    ctx.strokeStyle=env.dark?'rgba(255,255,255,.16)':'rgba(24,29,27,.14)';
    ctx.lineWidth=.8; ctx.textBaseline='middle';
    const lo=Math.ceil(s.low/s.tick),hi=Math.floor(s.high/s.tick);
    for(let i=0;i<=Math.min(12,hi-lo);i++) {
        const value=(lo+i)*s.tick;
        ctx.fillText(precision(s,value),s.right+10,s.y(value),w-s.right-10);
    }
    ctx.textAlign='center'; ctx.setLineDash([3,4]);
    let edge=-1;
    for(const at of s.times()){
        const x=s.x(at);
        ctx.beginPath();ctx.moveTo(x,s.top);ctx.lineTo(x,s.bottom);ctx.stroke();
        const label=s.axisTime(at),half=ctx.measureText(label).width/2;
        const center=Math.min(w-half,Math.max(half,x));
        if(center-half>edge) { ctx.fillText(label,center,s.bottom+15); edge=center+half+7; }
    }
    ctx.setLineDash([]);ctx.beginPath();ctx.moveTo(0,s.bottom);ctx.lineTo(w,s.bottom);ctx.stroke();
    ctx.restore();
}
function curve(ctx,points,start,end,s,fill) {
    // End tangents are zero. At turning points the cubic stays within the sample range.
    const x=i=>s.x(midpoint(points[i])),y=i=>s.y(points[i].value);
    const slope=i=>(y(i)-y(i-1))/Math.max(.0001,x(i)-x(i-1));
    ctx.beginPath(); ctx.moveTo(x(start),y(start));
    let before=0;
    for(let i=start+1;i<=end;i++){
        const dx=(x(i)-x(i-1))/3;
        const after=i===end?0:tangent(slope(i),slope(i+1));
        ctx.bezierCurveTo(x(i-1)+dx,y(i-1)+dx*before,x(i)-dx,y(i)-dx*after,x(i),y(i));
        before=after;
    }
    ctx.stroke();
    ctx.lineTo(x(end),s.bottom);ctx.lineTo(x(start),s.bottom);
    ctx.closePath();ctx.fillStyle=fill;ctx.fill();
}
function repaint(){
    cancelAnimationFrame(paintFrame);
    paintFrame=requestAnimationFrame(()=>{
        if(!chart || !env.visible || $('dash').hidden) return;
        const w=plot.clientWidth,h=plot.clientHeight;
        if(w<88 || h<70) return;
        const {trend,metric,tone}=chart;
        const points=trend.points;
        const ctx=prepare(lines,w,h);
        prepare(front,w,h);
        const empty=$('empty');
        scale=null;
        empty.hidden=points.length>0;
        plot.tabIndex=points.length?0:-1;
        plot.setAttribute('aria-valuemax',String(Math.max(0,points.length-1)));
        if (!points.length) {
            clearSelection();
            empty.textContent=chart.loading?t('正在读取历史…','Loading history…'):
                t('暂无采样记录','No samples yet');
            return;
        }
        const s=scale=new Scale(trend,w,h,metric);
        axes(ctx,s,w);
        const rgb=chartRGB(tone,env.dark);
        const fill=ctx.createLinearGradient(0,s.top,0,s.bottom);
        fill.addColorStop(0,'rgba('+rgb+',.34)');
        fill.addColorStop(.62,'rgba('+rgb+',.11)');
        fill.addColorStop(1,'rgba('+rgb+',0)');
        ctx.lineCap='round'; ctx.lineJoin='round'; ctx.lineWidth=w>=420?2.65:2.25;
        ctx.strokeStyle='rgb('+rgb+')';
        for(let a=0;a<points.length;) {
            let b=a;
            while(b+1<points.length && H.connected(points[b],points[b+1],trend.step)) b++;
            if(a===b) circle(ctx,s.x(midpoint(points[a])),s.y(points[a].value),3,ctx.strokeStyle);
            else curve(ctx,points,a,b,s,fill);
            a=b+1;
        }
        showCursor(selection);
    });
}
function setChart(screen,tone) {
    const prev=chart;
    if(prev && prev.metric===screen.metric && prev.period===screen.period &&
            prev.trend===screen.trend && prev.tone===tone && prev.loading===screen.loadingHistory) return;
    const same=prev && prev.metric===screen.metric && prev.period===screen.period && prev.key===screen.settings.selected;
    const old=same && prev.trend.points[selection];
    chart={trend:screen.trend,metric:screen.metric,period:screen.period,tone,key:screen.settings.selected,loading:screen.loadingHistory};
    if(old && chart.trend.points.length) {
        const tr=chart.trend;
        selection=H.pointAt(tr,(midpoint(old)-tr.start)/Math.max(1,tr.end-tr.start));
    } else clearSelection();
    plot.setAttribute('aria-label',label(screen.metric,env.en)+' '+Texts.periodText(screen.period,env.en));
    repaint();
}
function showCursor(index){
    selection=index;
    const w=plot.clientWidth,h=plot.clientHeight;
    if(!w || !h || !chart || !scale) { tooltip.hidden=true; return; }
    const ctx=prepare(front,w,h);
    const points=chart.trend.points, metric=chart.metric;
    const pos=index>=0?index:points.length-1,p=points[pos];
    if(!p){tooltip.hidden=true;return;}
    const time=midpoint(p), value=formatMetric(metric,p.value);
    const date=(chart.period>=3?new Date(time).getFullYear()+'/':'')+stamp(time);
    const range=t('低 ','L ')+displayValue(metric,p.min)+t(' · 高 ',' · H ')+displayValue(metric,p.max)+' · '+p.count+t(' 次','×');
    plot.setAttribute('aria-valuenow',String(pos));
    plot.setAttribute('aria-valuetext',value+' '+date+(p.count>1?' '+range:''));
    if(index<0){tooltip.hidden=true;return;}
    const x=scale.x(time),y=scale.y(p.value);
    const rgb=chartRGB(chart.tone,env.dark);
    ctx.strokeStyle='rgba('+rgb+',.55)'; ctx.lineWidth=1.4; ctx.setLineDash([4,4]);
    ctx.beginPath();ctx.moveTo(x,scale.top);ctx.lineTo(x,scale.bottom);ctx.stroke();
    circle(ctx,x,y,10,'rgba('+rgb+',.21)');circle(ctx,x,y,6,'rgb('+rgb+')');
    circle(ctx,x,y,3,env.dark?'#192329':'white');
    setText($('tip-value'),value); setText($('tip-date'),date);
    $('tip-range').hidden=p.count<=1; setText($('tip-range'),range);
    $('tip-dot').style.backgroundColor='rgb('+rgb+')';
    const b=new Bubble(w,h,x,y,p.count>1);
    // Avoid covering the right-side ticks when the callout fits on the left.
    const gap=w>=420?18:14;
    if(b.x+b.w>scale.right+4 && x-b.w-gap>=6) b.x=x-b.w-gap;
    tooltip.hidden=false;
    tooltip.classList.toggle('big',w>=420);
    tooltip.style.width=b.w+'px';
    const th=tooltip.offsetHeight;
    let top=y-th/2;
    if(b.x<=x && b.x+b.w>=x) top=y>h/2?y-th-15:y+15;
    top=Math.max(4,Math.min(top,h-th-4));
    tooltip.style.transform='translate3d('+Math.round(b.x)+'px,'+Math.round(top)+'px,0)';
}
function clearSelection() { clearTimeout(dismiss); selection=-1; tooltip.hidden=true;
    if(front.width) front.getContext('2d').clearRect(0,0,front.width,front.height); }
function linger(){ clearTimeout(dismiss); dismiss=setTimeout(()=>showCursor(-1),1800); }
function moveCursor(e) {
    if(!scale || !chart || !chart.trend.points.length) return;
    const x=e.clientX-plot.getBoundingClientRect().left;
    const i=H.pointAt(chart.trend,scale.ratio(x));
    clearTimeout(dismiss);
    if(i!==selection) showCursor(i);
}
plot.addEventListener('pointerdown',e=>{
    if(!e.isPrimary || !scale) return;
    drag=e.pointerId;
    try { plot.setPointerCapture(drag); } catch(_) {}
    moveCursor(e);
});
plot.addEventListener('pointermove',e=>{
    if(drag===e.pointerId || (drag===null && e.pointerType==='mouse')) moveCursor(e);
});
for(const type of ['pointerup','pointercancel','lostpointercapture','pointerleave']) {
    plot.addEventListener(type,e=>{
        if(type==='pointerleave' && drag!==null) return;
        if(drag!==null && drag!==e.pointerId) return;
        drag=null; linger();
    });
}
plot.addEventListener('keydown',e=>{
    if(!chart || !chart.trend.points.length) return;
    const last=chart.trend.points.length-1, i=selection<0?last:selection;
    const keys={ArrowLeft:i-1,ArrowRight:i+1,Home:0,End:last,Escape:-1};
    if(!Object.prototype.hasOwnProperty.call(keys,e.key)) return;
    e.preventDefault();clearTimeout(dismiss);
    showCursor(e.key==='Escape'?-1:Math.min(last,Math.max(0,keys[e.key])));
});
plot.addEventListener('blur',linger);
if(window.ResizeObserver) new ResizeObserver(repaint).observe(plot);
