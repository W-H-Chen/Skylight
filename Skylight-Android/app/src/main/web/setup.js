const left=$('connect'),right=$('preferences');
let uiKey='', connections='', useCloud=false, region='cn', editor='', deleting='';
function note(text,classes='') { return el('p',classes,text); }
function field(id,title,placeholder,type='text',limit=48) {
    const box=el('input','field');
    box.id=id;box.placeholder=placeholder;box.type=type;box.maxLength=limit;box.autocomplete='off';
    box.setAttribute('aria-label',title);box.autocapitalize='off';box.spellcheck=false;
    return box;
}
function choice(text,on,fn) {
    const b=button(text,fn,'choice');pressed(b,on);return b;
}
function eraseSecret(){
    if($('secret')) $('secret').value='';
    if($('user')) $('user').value='';
}
function discardSetup(){
    eraseSecret(); clear(left);clear(right);
    uiKey=connections=editor=deleting='';
    useCloud=false;region='cn';
}
function linkTab(cloud,focus=false){
    const alias=$('alias')?$('alias').value:'';
    eraseSecret();useCloud=cloud;connections='';
    controller.clearDiscovery();
    if($('alias')) $('alias').value=alias;
    if(focus) {
        if(!document.body.classList.contains('wide')) $('connect').scrollIntoView({block:'start'});
        const input=$(cloud?'user':'address');
        if(input) input.focus();
    }
}
function connectionForm(){
    clear(left);
    const tabs=el('nav','options');
    tabs.append(choice(t('局域网','Local network'),!useCloud,()=>{ if(useCloud) linkTab(false); }),
        choice('IoTCloud',useCloud,()=>{ if(!useCloud) linkTab(true); }));
    const alias=field('alias',t('设备名称','Sensor name'),t('名称（可选），例如客厅','Room name (optional)'),'text',32);
    left.append(el('h2','',t('连接传感器','Connect a sensor')),tabs,alias);
    let last;
    if(useCloud){
        const nodes=el('nav','options');
        for(const [i,key] of ['cn','us'].entries()) {
            nodes.appendChild(choice(t(['中国节点','美国节点'],['China','United States'])[i],region===key,()=>{
                if(key!==region){region=key;linkTab(true);}
            }));
        }
        const user=field('user',t('MQTT 用户名','MQTT username'),t('MQTT 用户名','MQTT username'),'text',128);
        const secret=field('secret',t('MQTT 密码','MQTT password'),t('MQTT 密码','MQTT password'),'password',512);
        for (const f of [user,secret]) f.addEventListener('input',()=>{ if(current.devices.length || current.error) controller.clearDiscovery(); });
        left.append(nodes,user,secret,note(t('使用传感器的 MQTT 凭据。仅在本次会话保留，关闭进程后需要重新登录。','Use the sensor’s MQTT credentials. Sign in again when the app process ends.')));
        last=secret;
    } else {
        const ip=field('address',t('局域网地址','Local address'),t('传感器 IP，例如 192.168.1.20','Sensor IP, e.g. 192.168.1.20'),'text',48);
        ip.inputMode='url';
        ip.addEventListener('input',()=>{if(current.error)controller.clearDiscovery();});
        left.append(ip,note(t('与大金传感器接入同一局域网。地址可带端口，默认使用 HTTP，请使用可信网络。','Use your Daikin sensor’s private IPv4 address and optional port. HTTP is the default. Use a trusted network.')));
        last=ip;
    }
    const issue=el('p','error'); issue.id='setup-error';issue.setAttribute('role','alert');issue.hidden=true;
    const action=button('',()=>{
        if(current.busy){controller.setup();return;}
        if(useCloud){
            const pass=$('secret').value;
            $('secret').value='';
            controller.discover(region,$('user').value,pass);
        } else controller.connect($('address').value,alias.value);
    },'primary');
    action.id='pair';
    const list=el('div','found');list.id='found';
    last.addEventListener('keydown',e=>{ if(e.key==='Enter' && !current.busy) { last.blur();action.click(); } });
    left.append(issue,action,list);
}
function renderFound(s){
    const list=$('found');
    if(!list) return;
    const key=JSON.stringify(s.devices);
    if(list.dataset.list===key) return;
    list.dataset.list=key;clear(list);
    for(const p of s.devices){
        const row=button('',()=>controller.link(p.device,$('alias').value),'device');
        row.append(el('strong','grow',p.name+' · '+p.device.slice(-6).toUpperCase()),el('span','accent',t('关联','Link')));
        list.append(row);
    }
}
function chooseRoute(p,route) {
    if(route==='cloud' && !current.authenticated.includes(p.key)){
        region=p.region;
        linkTab(true,true);
        const msg=$('setup-error');
        msg.textContent=Texts.reason('relogin',env.en);msg.hidden=false;
        return;
    }
    controller.chooseRoute(p.key,route);
}
function profileView(p,s){
    const currentKey=p.key===s.settings.selected, auth=s.authenticated.includes(p.key);
    const view=el('section','device-row stack');
    const choose=button('',()=>controller.select(p.key),'device');
    const title=el('div','grow');
    const detail=[];
    if (p.endpoint) detail.push(Air.shortAddress(p.endpoint));
    if (p.cloud) detail.push(auth?'IoTCloud':t('云端待登录','Cloud sign-in required'));
    title.append(el('strong','',p.name),note(detail.join(' · ')));
    choose.append(title,el('span','accent',currentKey?t('当前','Current'):t('查看','Open')));
    view.append(choose);
    if(p.cloud && p.endpoint){
        const options=el('div','options');
        for (const [i,key] of ['auto','lan','cloud'].entries())
            options.append(choice(t(['自动','局域网','IoTCloud'],['Auto','LAN','IoTCloud'])[i],key===p.route,()=>chooseRoute(p,key)));
        view.append(note(t('读取来源 · 自动会优先尝试局域网','Reading source · Auto tries LAN first')),options);
    } else {
        view.append(note(p.cloud?t('添加同一设备的局域网地址后可切换来源。','Link this unit’s local address to switch sources.'):
            t('用 IoTCloud 关联同一台设备后可切换来源。','Link this unit with IoTCloud to switch sources.')));
    }
    const actions=el('div','actions');
    const cancel=button(t('取消','Cancel'),()=>{editor=deleting='';preferences(current);});
    if(editor===p.key){
        const name=field('edit-name',t('设备名称','Sensor name'),t('设备名称','Sensor name'),'text',32);
        name.value=p.name;
        const save=button(t('保存','Save'),()=>{
            if(Air.nameFor(name.value)){editor='';uiKey='';controller.rename(p.key,name.value);}
        },'primary');
        name.addEventListener('input',()=>{save.disabled=!Air.nameFor(name.value);});
        name.addEventListener('keydown',e=>{if(e.key==='Enter')save.click();});
        view.append(name);actions.append(cancel,save);
    } else if(deleting===p.key){
        view.append(note(t('移除设备会同时删除它在本机的历史记录。','Removal also deletes this sensor’s local history.'),'error'));
        actions.append(cancel,button(t('确认移除','Delete'),()=>{deleting='';uiKey='';controller.remove(p.key);},'danger'));
    } else {
        actions.append(button(t('改名','Rename'),()=>{editor=p.key;deleting='';preferences(current);$('edit-name').focus();}));
        if(p.cloud && auth) actions.append(button(t('退出云端','Sign out'),()=>controller.logout(p.key)));
        if(!p.cloud || !auth) actions.append(button(p.cloud?t('登录云端','Sign in'):t('关联云端','Link cloud'),()=>{
            region=p.region;linkTab(true,true);
        }));
        else if(!p.endpoint) actions.append(button(t('关联局域网','Link LAN'),()=>linkTab(false,true)));
        actions.append(button(t('移除','Remove'),()=>{deleting=p.key;editor='';preferences(current);},'danger'));
    }
    view.append(actions);
    return view;
}
function chooseInterval(bg,seconds,unit) {
    const s=current.settings;
    return bg ? controller.configure(s.interval,s.widgetPoll,seconds/60,s.foregroundUnit,unit):
        controller.configure(seconds,s.widgetPoll,s.backgroundMinutes,unit,s.backgroundUnit);
}
function intervals(s,bg) {
    const name=bg?'background':'foreground',value=bg?s.backgroundMinutes*60:s.interval;
    const saved=bg?s.backgroundUnit:s.foregroundUnit;
    const block=el('section','interval stack'), title=el('div','row split'), choices=el('nav','choices');
    block.id=name;
    const label=bg?t('后台采集 · 局域网','Background · LAN'):t('前台刷新间隔','Refresh while open');
    title.append(el('h3','',label),el('span','accent',Texts.intervalText(value,env.en,saved||(bg?60:0))));
    choices.setAttribute('aria-label',label);
    const values=bg?Air.BACKGROUND_MINUTES.map(m=>m*60):Air.INTERVALS;
    for(const seconds of values) choices.append(choice(Texts.intervalText(seconds,env.en,bg?60:0),
            !saved && value===seconds,()=>chooseInterval(bg,seconds,0)));
    const edit=el('div','custom stack');edit.hidden=true;
    const custom=choice(t('自定义','Custom'),!!saved,()=>{
        edit.hidden=!edit.hidden;
        if(!edit.hidden){ box.focus();box.select(); }
    });
    choices.append(custom);
    if(bg){
        const off=choice(t('关闭后台采集','Turn off background sampling'),!value,()=>chooseInterval(true,0,0));
        off.classList.add('off');choices.append(off);
    }
    const box=field(name+'-value',label,t('输入正整数','Whole number'),'text',7);
    box.inputMode='numeric';
    let unit=saved||(bg?60:Air.bestUnit(value));
    box.value=String((value||300)/unit);
    const units=el('nav','options');
    const help=note(bg?t('请输入 5 分钟至 30 天的整数间隔。','Whole units, 5 minutes to 30 days.'):
            t('请输入 1 秒至 30 天的整数间隔。','Whole units, 1 second to 30 days.'));
    const controls=el('div','options');
    const submit=button(t('应用','Apply'),()=>{
        const sec=Air.customSeconds(box.value,unit,bg);
        if(sec) {edit.hidden=true;chooseInterval(bg,sec,unit);}
    },'primary');
    function validate() {
        const invalid=!Air.customSeconds(box.value,unit,bg);
        submit.disabled=current.busy||invalid;submit.dataset.invalid=invalid?'1':'0';
        help.classList.toggle('error',invalid);
    }
    function setUnit(){
        clear(units);
        for(const u of Air.UNITS) if(!bg||u>1) units.append(choice(Texts.unitText(u,env.en),u===unit,()=>{unit=u;setUnit();validate();}));
    }
    setUnit();validate();
    box.addEventListener('input',validate);
    box.addEventListener('keydown',e=>{if(e.key==='Enter')submit.click();});
    controls.append(button(t('取消','Cancel'),()=>{edit.hidden=true;}),submit);
    edit.append(box,units,help,controls); block.append(title,choices,edit);
    return block;
}
function preferences(s) {
    clear(right);
    const cfg=s.settings,paired=!!cfg.profiles.length;
    right.append(el('h2','',paired?t('我的设备','My sensors'):t('第一次使用','Welcome')));
    if(paired) {
        for(const p of cfg.profiles) right.append(profileView(p,s));
    } else {
        right.append(note(t('连接后可以查看六项读数和历史趋势。同一设备可同时关联局域网和 IoTCloud。','See six readings and their history. Link the same sensor over your local network and IoTCloud.')));
    }
    const demo=button(paired?t('预览告警与趋势','Preview alerts and trends'):t('体验示例','Explore sample data'),()=>controller.demo(paired),'soft');
    demo.id='demo';
    right.append(demo,el('hr'),intervals(cfg,false),el('hr'),intervals(cfg,true));
    const p=active(cfg);
    if(!p || !p.endpoint || p.route==='cloud')
        right.append(note(t('后台采集需要已配对的局域网设备，来源请选择局域网或自动。','Pair a local sensor and select LAN or Auto to sample in the background.')));
    else if(!cfg.enabled)
        right.append(note(t('监测已暂停，恢复后生效。','Monitoring is paused. Resume to enable sampling.')));
    if(s.schedulingFailed) right.append(note(t('系统没有接受后台任务，请重新打开应用。','Background task unavailable. Reopen the app.'),'error'));
    right.append(note(t('后台仅在 Wi-Fi 下读取。间隔是最短等待时间，系统休眠或省电时可能延后。','Wi-Fi only. This is the minimum delay. Android may defer readings during sleep or battery saving.')));
    const widget=button('',()=>controller.configure(cfg.interval,!cfg.widgetPoll),'toggle');
    widget.id='widget';widget.setAttribute('role','switch');widget.setAttribute('aria-checked',String(cfg.widgetPoll));
    widget.append(el('h3','',t('桌面卡片额外读取','Extra widget refresh')),el('i','switch'));
    right.append(el('hr'),widget,note(t('开启后，桌面卡片可每 30 分钟额外请求一次读取。关闭时仍会同步最近读数。','With a home widget, request a reading every 30 minutes. When off, the widget still mirrors new samples.')));
}
function settingsPage(s) {
    const key=[env.en,useCloud,region].join('/');
    if(key!==connections){connections=key;connectionForm();}
    const revision=[s.settings.revision,s.authenticated.join(','),env.en,s.schedulingFailed].join('/');
    if(uiKey!==revision){uiKey=revision;preferences(s);}
    const err=$('setup-error');
    err.hidden=!s.error;setText(err,s.error?Texts.reason(s.error,env.en):'');
    setText($('pair'),s.busy?t('取消','Cancel'):useCloud?t('发现设备','Discover sensors'):t('验证并连接','Verify and connect'));
    renderFound(s);
    for(const node of document.querySelectorAll('#setup button, #setup input'))
        node.disabled=(node.id!=='pair' && s.busy) || node.dataset.invalid==='1';
}
