'use strict';
// Drives only a newly launched, isolated, offline Chrome process. No profile or open tabs are reused.
const fs=require('node:fs'),path=require('node:path'), {spawn,execFileSync}=require('node:child_process');
const assert=require('node:assert/strict'), rl=require('node:readline');
const [dir,libs,apk]=process.argv.slice(2);
const base='https://appassets.androidplatform.net/';
const assets={};
for(const name of ['index.html','air.js','air.css','air.png']){
    const f=name==='air.png'?'res/drawable-nodpi-v4/air_icon.png':'assets/'+name;
    assets[base+name]=execFileSync('/usr/bin/unzip',['-p',apk,f],{maxBuffer:1024*1024}).toString('base64');
}
const host=spawn('java',['-Dorg.sqlite.tmpdir='+dir,'-cp',dir+':'+libs,'com.skyline.daikinair.Host'],{stdio:['pipe','pipe','inherit']});
const chrome=spawn(process.env.AIR_CHROME||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    ['--headless=new','--disable-gpu','--no-first-run','--no-default-browser-check',
     '--disable-background-networking','--disable-component-update','--disable-sync','--disable-extensions',
     '--disable-default-apps','--no-pings','--host-resolver-rules=MAP * ~NOTFOUND','--remote-debugging-pipe',
     '--user-data-dir='+path.join(dir,'browser-profile'),'about:blank'],{stdio:['ignore','ignore','pipe','pipe','pipe']});
const errors=[],unexpected=[];
let sessionId,id=0,pending=new Map(),buffer='',stderr='';
chrome.stderr.on('data',b=>{if(stderr.length<1500)stderr+=b;});
chrome.on('exit',code=>{for(const {reject} of pending.values())reject(Error('Chrome stopped '+code+' '+stderr.slice(0,300)));});
function call(method,params={},session=sessionId) {
    return new Promise((resolve,reject)=>{
        const message={id:++id,method,params,sessionId:session};
        pending.set(id,{resolve,reject});
        chrome.stdio[3].write(JSON.stringify(message)+'\0');
    });
}
chrome.stdio[4].setEncoding('utf8');
chrome.stdio[4].on('data',data=>{
    buffer+=data;
    for(let end;(end=buffer.indexOf('\0'))>=0;){
        const r=JSON.parse(buffer.slice(0,end));buffer=buffer.slice(end+1);
        if(r.id){
            const listener=pending.get(r.id);
            if(listener){pending.delete(r.id); if(r.error) listener.reject(Error(r.error.message));else listener.resolve(r.result);}
        } else if(r.method==='Fetch.requestPaused'){
            const {request,requestId}=r.params;
            const body=assets[request.url];
            if(!body){
                if(!request.url.endsWith('favicon.ico'))unexpected.push(request.url);
                call('Fetch.failRequest',{requestId,errorReason:'BlockedByClient'});continue;
            }
            const type={html:'text/html',js:'application/javascript',css:'text/css',png:'image/png'}[request.url.split('.').pop()];
            call('Fetch.fulfillRequest',{requestId,responseCode:200,body,responseHeaders:[{name:'Content-Type',value:type}]});
        } else if(r.method==='Runtime.bindingCalled'){
            host.stdin.write(r.params.payload+'\n');
        } else if(r.method==='Runtime.exceptionThrown'){
            errors.push(r.params.exceptionDetails.exception?.description||r.params.exceptionDetails.text);
        } else if(r.method==='Log.entryAdded' && r.params.entry.source==='security') errors.push(r.params.entry.text);
    }
});
const evaluate=async expression=>{
    const res=await call('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});
    if(res.exceptionDetails)throw Error(res.exceptionDetails.exception.description);
    return res.result.value;
};
rl.createInterface({input:host.stdout}).on('line',line=>{evaluate('fromHost('+JSON.stringify(line)+')').catch(e=>errors.push(e.message));});
const delay=ms=>new Promise(done=>setTimeout(done,ms));
async function until(check,ms=5000){
    const start=Date.now();
    do{
        if(errors.length)throw Error(errors.join('\n'));
        if(await evaluate(check))return;
        await delay(35);
    }while(Date.now()-start<ms);
    throw Error('Timed out: '+check+' | '+await evaluate('document.body?.innerText.slice(0,300)'));
}
const node=q=>'document.querySelector('+JSON.stringify(q)+')';
async function click(q){await evaluate(node(q)+'.click()');}
async function fill(q,v){await evaluate('(()=>{let e='+node(q)+';e.value='+JSON.stringify(v)+';e.dispatchEvent(new Event("input",{bubbles:true}));})()');}
async function size(width,height,dpr=1){
    await call('Emulation.setDeviceMetricsOverride',{width,height,deviceScaleFactor:dpr,mobile:true});
    await delay(90);
}
async function capture(name,fullPage=false){
    await delay(110);
    const clip=fullPage?{...(await call('Page.getLayoutMetrics')).cssContentSize,scale:1}:undefined;
    const {data}=await call('Page.captureScreenshot',{format:'png',captureBeyondViewport:fullPage,clip});
    fs.mkdirSync('build/ui',{recursive:true});
    fs.writeFileSync('build/ui/'+name+'.png',Buffer.from(data,'base64'));
    const info=await evaluate('({page:[innerWidth,innerHeight],scroll:[document.body.scrollWidth,document.body.scrollHeight],over:[...document.querySelectorAll("button, strong, .metric-label, #tip, #room, .field, h1, .grade")].filter(n=>n.clientWidth && n.scrollWidth>n.clientWidth+2 && n.tagName!=="INPUT" && (!n.classList.contains("grade") || (()=>{const range=document.createRange();range.selectNodeContents(n);return range.getBoundingClientRect().width>n.clientWidth;})())).map(n=>[n.id||n.className,n.scrollWidth-n.clientWidth])})');
    console.log(name,JSON.stringify(info));assert.ok(info.scroll[0]<=info.page[0]+1);assert.deepEqual(info.over,[]);
}
async function inspectChart(){
    const p=await evaluate('(()=>{const r=document.querySelector("#plot").getBoundingClientRect();return {x:r.x+r.width*.55,y:r.y+r.height*.54}})()');
    await call('Input.dispatchMouseEvent',{type:'mouseMoved',...p});
    await until('!document.querySelector("#tip").hidden');
}
async function run(){
    const {targetId}=await call('Target.createTarget',{url:'about:blank'});
    sessionId=(await call('Target.attachToTarget',{targetId,flatten:true})).sessionId;
    for (const method of ['Runtime.enable','Page.enable','Log.enable','Fetch.enable'])await call(method);
    await call('Emulation.setScrollbarsHidden',{hidden:true});
    await call('Runtime.addBinding',{name:'toHost'});
    await call('Page.addScriptToEvaluateOnNewDocument',{source:fs.readFileSync('tests/fixture.js','utf8')});
    await size(1244,790);
    await call('Page.navigate',{url:base+'index.html'});
    await until('document.querySelector("#demo") && !document.querySelector("#demo").disabled');
    await capture('setup');
    assert.deepEqual(await evaluate('[document.title,document.documentElement.lang]'),['Skylight · 空气','zh-Hans']);
    assert.equal(await evaluate('qa.network.length'),0);
    await click('#demo'); await until('document.querySelector("#simulate")!==null');
    await capture('tablet');
    await click('#simulate');await until('document.querySelector("#metric-co2").classList.contains("warn")');
    await inspectChart(); await capture('alert');
    assert.equal(await evaluate('qa.ops.includes("record")'),false);
    await call('Emulation.setTouchEmulationEnabled',{enabled:true});
    const dims=await evaluate('document.querySelector("#plot").getBoundingClientRect().toJSON()');
    let firstDate;
    for (const pct of [.09,.22,.4,.51,.66,.78,.9]){
        const x=Math.round(dims.x+pct*dims.width),y=Math.round(dims.y+dims.height*.45);
        await call('Input.dispatchTouchEvent',{type:firstDate?'touchMove':'touchStart',touchPoints:[{x,y,id:1}]});
        await delay(35);
        const at=await evaluate('document.querySelector("#tip-date").innerText');
        if(!firstDate) firstDate=at;
        if(pct===.9) assert.notEqual(at,firstDate);
        const rect=await evaluate('document.querySelector("#tip").getBoundingClientRect().toJSON()');
        assert.ok(rect.x>=dims.x && rect.y>=dims.y && rect.right<=dims.right && rect.bottom<=dims.bottom);
    }
    await call('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]});
    await call('Emulation.setTouchEmulationEnabled',{enabled:false});
    await click('#metric-pm25');
    for(let i=0;i<5;i++){
        await click('#periods button:nth-child('+(1+i)+')');
        await delay(45);
        assert.equal(await evaluate('document.querySelectorAll("#periods [aria-pressed=true]").length'),1);
    }
    await click('#periods button:first-child');
    await inspectChart(); await capture('pm25');
    await size(390,850);
    await evaluate('qaEnv({radius:22})');
    await evaluate('document.querySelector("#history").scrollIntoView()');
    await delay(100);
    await inspectChart();await capture('phone',true);
    // Reflow the same dashboard. Rotating the device must keep the selected metric and time range.
    for (const [width,height,columns,split,name] of [
        [844,390,2,true,'phone-landscape'],[720,360,2,true,'small-wide'],
        [640,360,3,false,'short'],[800,600,2,true,'small-tablet'],
        [600,800,3,false,'small-portrait'],[960,1440,3,false,'big-portrait'],
        [1244,790,2,true,'resize'],[390,850,2,false,'rotate-back']
    ]){
        await size(width,height);
        await evaluate('document.querySelector("#sensors").scrollIntoView({block:"start"})');
        await delay(70);
        const actual=await evaluate(`(()=>{
            const cells=[...document.querySelectorAll(".tile")].map(e=>e.getBoundingClientRect());
            const graph=document.querySelector("#history").getBoundingClientRect();
            return [cells.length,cells.filter(c=>Math.abs(c.top-cells[0].top)<1).length,
                graph.left>cells[0].right,document.querySelector("#metric-pm25").getAttribute("aria-pressed"),
                document.querySelector("#periods button:first-child").getAttribute("aria-pressed")];
        })()`);
        assert.deepEqual(actual,[6,columns,split,'true','true'],name+' layout & selection');
        await capture(name,name==='phone-landscape');
    }
    await size(320,700);
    await evaluate('qaEnv({en:true,dark:true,radius:24})');
    await evaluate('scrollTo(0,0)');
    await capture('narrow-en');
    assert.deepEqual(await evaluate('[document.title,document.documentElement.lang]'),['Skylight Air','en']);
    await size(360,810,2);
    await evaluate('qaEnv({en:true,font:1.35,radius:27})');
    await capture('font');
    await size(280,640);
    await evaluate('qaEnv({font:1.1})');
    await capture('split');
    await size(800,1160);
    await evaluate('qaEnv({dark:true})'); await delay(70);
    await inspectChart();await capture('portrait');
    await size(1244,790);
    await evaluate('qaEnv({dark:false})');
    await click('#nav'); await until('document.querySelector("#demo")!==null');
    await click('#foreground .choices button:nth-child(6)');await fill('#foreground-value','60');
    await click('#foreground .custom .options:first-of-type button:first-child');
    await click('#foreground .custom .primary');
    await until('qa.messages.at(-1)?.foregroundUnit===1 && !document.querySelector("#pair").disabled && document.querySelector("#foreground .accent").innerText.includes("60")');
    await click('#background .choices button:nth-child(6)');await fill('#background-value','4');
    assert.equal(await evaluate('document.querySelector("#background .custom .primary").disabled'),true);
    await fill('#background-value','7');await click('#background .custom .primary');
    await until('qa.messages.at(-1)?.backgroundMinutes===7 && document.querySelector("#background .accent").innerText.includes("7")');
    await click('#widget');await until('document.querySelector("#widget").getAttribute("aria-checked")==="true"');
    await fill('#address','192.168.1.99');await click('#pair');
    await until('!document.querySelector("#setup-error").hidden && document.querySelector("#setup-error").innerText.includes("连接中断")');
    const beforeBlocked=await evaluate('qa.ops.filter(x=>x==="lan").length');
    assert.equal(beforeBlocked,1);
    await fill('#alias','书房');await fill('#address','8.8.8.8');await click('#pair');
    await until('!document.querySelector("#setup-error").hidden');
    assert.equal(await evaluate('qa.ops.filter(x=>x==="lan").length'),beforeBlocked);
    assert.ok(await evaluate('document.querySelector("#setup-error").textContent.includes("IPv4")'));
    await fill('#address','192.168.1.20'); await click('#pair');
    await until('document.querySelector("#source").innerText==="局域网" && !document.querySelector("#refresh").disabled');
    await capture('live');
    await click('#enable');await until('document.querySelector("#source").innerText==="已暂停" && document.querySelector("#enable").innerText==="开始监测"');
    await delay(80);await click('#enable'); await until('document.querySelector("#source").innerText==="局域网" && !document.querySelector("#refresh").disabled');
    await click('#nav');await click('#connect nav button:nth-child(2)');
    await fill('#user','fixture');await fill('#secret','not-a-real-secret');await click('#pair');
    await until('document.querySelector("#found button") && !document.querySelector("#found button").disabled');
    assert.equal(await evaluate('document.querySelector("#secret").value'),"");
    await click('#found button');
    await until('document.querySelector("#source").innerText==="IoTCloud" && !document.querySelector("#refresh").disabled');
    assert.equal(await evaluate('qa.messages.at(-1).profiles.length'),1);
    assert.ok(await evaluate('document.querySelector("#metric-co2").innerText.includes("1510")'));
    await click('#nav');await capture('linked');
    for (const [n,source] of [[2,'局域网'],[3,'IoTCloud'],[1,'局域网']]){
        await click('.device-row .options button:nth-child('+n+')');
        await until('document.querySelector("#source").innerText==="'+source+'" && !document.querySelector("#refresh").disabled');
        await click('#nav');
    }
    await click('.device-row .actions button:first-child');await fill('#edit-name','<b>卧室</b>');
    await click('.device-row .actions .primary');
    await until('document.querySelector(".device-row strong")?.textContent==="<b>卧室</b>"');
    assert.equal(await evaluate('document.querySelector(".device-row strong b")'),null);
    await fill('#alias','客厅');await fill('#address','10.0.0.21');await click('#pair');
    await until('document.querySelectorAll("#rooms button").length===2 && !document.querySelector("#refresh").disabled');
    await click('#rooms button:first-child');
    await until('document.querySelector("#room").textContent==="<b>卧室</b>" && !document.querySelector("#refresh").disabled');
    await evaluate('qaEnv({visible:false})');await delay(80);
    const before=await evaluate('qa.ops.filter(x=>x==="lan").length');
    await evaluate('qaEnv({visible:true})');
    await until('qa.ops.filter(x=>x==="lan").length>'+before+' && !document.querySelector("#refresh").disabled');
    await click('#nav');await click('#demo');
    await until('document.querySelector("#metric-co2")?.textContent.includes("1682")');
    await evaluate('fromHost(JSON.stringify({event:"back"}))');
    await until('document.querySelector("#source").innerText==="局域网" && !document.querySelector("#refresh").disabled');
    await click('#nav');await click('.device-row button.danger');await click('.device-row button.danger');
    await until('document.querySelectorAll(".device-row").length===1');
    assert.equal(await evaluate('qa.messages.at(-1).profiles[0].name'),'客厅');
    assert.deepEqual(errors,[]);assert.deepEqual(unexpected,[]);
    console.log("PASS | packaged assets, layout, warnings, chart, intervals, LAN, MQTT, device identity, lifecycle");
}
const watchdog=setTimeout(()=>{console.error('Browser test deadline');chrome.kill();host.kill();process.exitCode=1;},55000);
run().catch(e=>{console.error(e,errors.slice(0,2));process.exitCode=1;}).finally(async()=>{
    clearTimeout(watchdog);host.stdin.end();
    try {await call('Browser.close',{},null);}catch{}
    if(chrome.exitCode===null){const timeout=setTimeout(()=>chrome.kill(),2500);chrome.once('exit',()=>clearTimeout(timeout));}
});
