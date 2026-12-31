let current=null, mode='', controller;
const textRoot=document.documentElement;
function layout(){
    const w=innerWidth,h=innerHeight;
    const large=env.font>1.17;
    const wide=Texts.twoPanes(w,h) && (!large || w>1040);
    document.body.classList.toggle('large',large);
    document.body.classList.toggle('wide',wide);
    document.body.classList.toggle('compact-wide',wide && Texts.compactPanes(w,h));
    textRoot.style.setProperty('--cols',String(large && w<400 ? 1 : large && w<850 ? 2 : wide ? 2 : w>=600 ? 3 : Texts.columns(w,h)));
    textRoot.style.setProperty('--inset',Texts.pagePadding(w)+'px');
    textRoot.style.setProperty('--r',Texts.cardRadius(env.radius,w)+'px');
    textRoot.style.setProperty('--font',String(Math.max(.85,Math.min(1.55,env.font||1))));
    if(current && mode!=='setup'){fitReadings();repaint();}
}
function render(s){
    current=s;
    const setup=s.mode==='setup',demo=s.mode==='demo',pending=s.status==='starting' && !s.error;
    if(pending && !mode) return;
    const failure=s.error==='storage' && !s.settings.profiles.length && !setup;
    $('opening').hidden=!failure;
    $('setup').hidden=!setup||failure;
    $('dash').hidden=setup||failure;
    if(failure) {
        const opening=$('opening');clear(opening);
        opening.append(note(Texts.reason('storage',env.en),'error'),
            button(t('重试','Retry'),()=>{controller.hide();controller.show();},'primary'));
        return;
    }
    if(mode!==s.mode){
        if(mode==='setup') discardSetup();
        if(mode==='home' && lastMonitor) {send({op:'monitor',active:false});lastMonitor=false;}
        clearSelection();scale=chart=null;drag=null;
        mode=s.mode;window.scrollTo(0,0);
    }
    setText($('version'),Texts.appTitle(env.en)+'  '+VERSION);
    setText($('heading'),setup?t('设备与设置','Sensors & settings'):t('室内空气','Indoor air'));
    $('nav').hidden=setup&&!s.settings.profiles.length;
    setText($('nav'),setup?t('返回','Back'):demo?t('退出示例','Exit demo'):t('设备与设置','Settings'));
    if(setup) settingsPage(s); else dashboard(s);
}
function back() {
    if(!current){send({op:'close'});return;}
    if(mode==='setup'){
        if(editor||deleting){editor=deleting='';preferences(current);return;}
        const expanded=document.querySelector('.custom:not([hidden])');
        if(expanded){expanded.hidden=true;return;}
        if(current.busy){controller.setup();return;}
        if(current.settings.profiles.length){controller.home();return;}
    } else if(mode==='demo'){controller.home();return;}
    send({op:'close'});
}
function environment(message) {
    const was=env.visible;
    Object.assign(env,message);
    document.title=Texts.appTitle(env.en);
    textRoot.lang=env.en?'en':'zh-Hans';
    textRoot.classList.toggle('dark',env.dark);
    textRoot.classList.toggle('asleep',!env.visible);
    if(!env.visible) {
        if(was) controller.hide();
        eraseSecret();clearSelection();drag=null; lastMonitor=false;
        return;
    }
    layout();
    if(!was) controller.show();
    else if(current) render(current);
}
$('nav').addEventListener('click',()=>{if(mode==='home') controller.setup();else controller.home();});
window.addEventListener('resize',layout);
window.addEventListener('message',event=>{
    if(channel || event.data!=='skylight-air' || !event.ports || event.ports.length!==1) return;
    channel=event.ports[0];
    controller=new AirController(archive,new AndroidSources(),{update:()=>{}},()=>unique(32),render);
    controller.scheduler=()=>request('plan');
    channel.onmessage=event=>{
        const message=JSON.parse(event.data);
        if(message.event==='environment') environment(message);
        else if(message.event==='back') back();
        else if (rpc.has(message.id)) rpc.get(message.id).end(message.data,message.error);
    };
    channel.start();
    send({op:'ready'});
});
window.addEventListener('pagehide',()=>{
    eraseSecret();
    if(controller) controller.dispose();
    if(channel) channel.close();
});
