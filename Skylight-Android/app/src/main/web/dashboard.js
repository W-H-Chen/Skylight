const tiles=[], periods=[], stats=[];
let lastRooms='',lastControl='',lastMonitor=false,lastError='';
const visibilityObserver='IntersectionObserver' in window?new IntersectionObserver(entries=>{
    for(const entry of entries) entry.target.classList.toggle('in-view',entry.isIntersecting);
}):null;
function grade(node,level,show) {
    node.hidden=!show;
    if (!show) return;
    setText(node,env.en?level.en:level.zh);
    node.className='grade '+level.tone;
}
function createTiles() {
    for(const [i,m] of METRICS.entries()) {
        const tile=button('',()=>{
            controller.focus(i,current.period);
            if (!document.body.classList.contains('wide')) requestAnimationFrame(()=>{
                $('history').scrollIntoView({behavior:window.matchMedia('(prefers-reduced-motion: reduce)').matches?'auto':'smooth',block:'nearest'});
            });
        },'tile');
        tile.id='metric-'+m.id;
        const caption=el('span','metric-label'), badge=el('span','grade');
        const top=el('div','row split'), center=el('div','row split reading');
        const value=el('strong','value'),unit=el('span','unit',m.unit);
        const scale=el('div','strip'),mark=el('i','pointer');
        let start=0;
        for (const level of m.bands) {
            if(start>=m.scale) break;
            const period=el('span','piece '+level.tone);
            period.style.flexGrow=String((Math.min(m.scale,level.max)-start)/m.scale);
            scale.appendChild(period);
            start=level.max;
        }
        top.append(caption,badge); center.append(value,unit); scale.append(mark);
        tile.append(top,center,scale);
        $('metrics').append(tile);
        if(visibilityObserver) visibilityObserver.observe(tile); else tile.classList.add('in-view');
        tiles.push({tile,caption,badge,value,mark});
    }
    for(let i=0;i<5;i++) {
        const b=button('',()=>controller.focus(current.metric,i));
        $('periods').appendChild(b);periods.push(b);
    }
    for(let i=0;i<3;i++){
        const box=el('div'),name=el('span'),value=el('strong');
        box.append(name,value); $('stats').append(box);stats.push({name,value});
    }
}
function controls(s) {
    const demo=s.mode==='demo', key=[demo,env.en].join('/');
    if(lastControl!==key) {
        clear($('controls'));
        if(demo) {
            const simulate=button('',()=>controller.demo(!current.demoElevated),'soft');
            simulate.id='simulate'; $('controls').append(simulate);
        } else {
            const refresh=button('',()=>controller.refresh()), pause=button('',()=>controller.enable(!current.settings.enabled));
            refresh.id='refresh';pause.id='enable';$('controls').append(refresh,pause);
        }
        lastControl=key;
    }
    if(demo) {
        setText($('simulate'),s.demoElevated?t('恢复普通示例','Reset sample'):t('模拟 CO₂ 偏高','Simulate high CO₂'));
    } else {
        const on=s.settings.enabled;
        setText($('refresh'),s.busy?t('读取中','Reading'):t('刷新','Refresh'));
        $('refresh').disabled=!on || s.busy;
        setText($('enable'),on?t('暂停监测','Pause'):t('开始监测','Resume'));
        $('enable').className=on?'soft':'primary';
    }
}
function rooms(s) {
    const box=$('rooms'),settings=s.settings;
    box.hidden=s.mode==='demo' || settings.profiles.length<2;
    if(box.hidden) return;
    const key=settings.revision+'-'+settings.selected+'-'+env.en;
    if(key===lastRooms) return;
    lastRooms=key;
    clear(box);
    for(const p of settings.profiles){
        const selected=p.key===settings.selected;
        const b=button(p.name,()=>controller.select(p.key),selected?'primary':'plain');
        pressed(b,selected);
        box.appendChild(b);
        if(selected) requestAnimationFrame(()=>{
            box.scrollLeft=Math.max(0,b.offsetLeft-box.offsetLeft-(box.clientWidth-b.clientWidth)/2);
        });
    }
}
function fit(node,max,min) {
    node.style.fontSize=max+'px';
    const w=node.clientWidth,r=node.scrollWidth;
    if(w && r>w) node.style.fontSize=Math.max(min,Math.floor(max*(w-2)/r))+'px';
}
function fitReadings() {
    if($('dash').hidden) return;
    const wide=document.body.classList.contains('wide'), width=window.innerWidth;
    const compact=document.body.classList.contains('compact-wide');
    const size=(compact?28:wide || width>=600?35:width>=370?30:27)*Math.min(env.font,1.22);
    for(const cell of tiles) fit(cell.value,size,14);
    fit($('reading'),(compact?22:width>=600?27:width>=360?23:20)*Math.min(env.font,1.18),14);
    for(const item of stats) fit(item.value,(compact?15:width>=600?18:15)*Math.min(env.font,1.16),10);
}
function dashboard(s) {
    const fresh=s.status==='live'||s.mode==='demo';
    const live=s.mode==='home'&&s.settings.enabled;
    if(lastMonitor!==live) {send({op:'monitor',active:live});lastMonitor=live;}
    setText($('room'),Texts.deviceTitle(s,env.en));
    setText($('source'),Texts.sourceText(s,env.en)); $('source').classList.toggle('soft',fresh);
    setText($('sampled'),Texts.sampledText(s,env.en));
    controls(s);rooms(s);
    const error=s.error?Texts.reason(s.error,env.en):s.archiveError?
        t('无法读取历史记录，请检查本机存储空间。','History unavailable. Check free space.'):'';
    $('error').hidden=!error; setText($('error'),error);
    if(s.status==='offline' && lastError!==s.error) request('offline').catch(()=>{});
    lastError=s.error;
    $('warm').hidden=s.status!=='warming';
    setText($('warm'),t('传感器正在准备，暂时没有有效读数。','Waiting for valid sensor readings.'));
    const metric=s.metric,v=s.sample.values[metric],level=band(metric,v);
    $('metrics').classList.toggle('fresh',fresh);
    for(const [i,item] of tiles.entries()){
        const currentValue=s.sample.values[i], group=band(i,currentValue);
        setText(item.caption,label(i,env.en));
        pressed(item.tile,i===metric);
        grade(item.badge,group,fresh);
        item.tile.classList.toggle('warn',fresh && (group.tone==='watch'||group.tone==='high'));
        item.tile.classList.toggle('inactive',!fresh || currentValue===null);
        const text=displayValue(i,currentValue);
        if(item.value.textContent!==text){setText(item.value,text); item.value.dataset.copy=text;}
        item.mark.style.left=(fraction(i,currentValue)*98+1)+'%';
    }
    const p=active(s.settings);
    setText($('metric-name'),label(metric,env.en)); grade($('grade'),level,fresh);
    setText($('sensor'),s.mode==='demo'?t('客厅 · 示例数据','Living room · Sample data'):
        p?p.name+(p.device?' · '+p.device.slice(-6).toUpperCase():''):Texts.appTitle(env.en));
    setText($('reading'),formatMetric(metric,v));
    $('periods').setAttribute('aria-label',t('趋势时间范围','History range'));
    for(const [i,b] of periods.entries()){setText(b,Texts.periodText(i,env.en));pressed(b,i===s.period);}
    const summary=[s.trend.min,s.trend.avg,s.trend.max];
    for(const [i,item] of stats.entries()){
        setText(item.name,t(['最低','平均','最高'],['Low','Average','High'])[i]);
        setText(item.value,s.trend.count?formatMetric(metric,summary[i]):'—');
    }
    setText($('footnote'),s.mode==='demo'?t('示例数据仅供体验，不会联网或写入历史。','Sample data is local and never saved.'):
        t('点选指标切换趋势，拖动曲线查看读数。断开处表示缺少记录。','Select a metric and drag across its chart. Gaps mark missing samples.'));
    fitReadings();
    setChart(s,level.tone);
}
createTiles();
