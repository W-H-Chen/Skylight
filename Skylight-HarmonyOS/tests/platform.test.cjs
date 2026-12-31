// Execute production adapters against narrowly scoped, offline test doubles of the HarmonyOS Kits.
const { test } = require('node:test');
const a = require('node:assert/strict');
const { DatabaseSync } = require('node:sqlite');
const { create } = require('./ark.cjs');
const { core } = require('./load.cjs');
const { memory, profile, sample } = require('./database.cjs');
const { Cancellation, Sources }=core('network');
const { decode, utf8, BODY_LIMIT }=core('codec');
const nonce='12345678-1234-5678-aaaa-000000000000';
function adapter(kits){
  const view=create({kits:{'@kit.NetworkKit':kits,'@kit.ArkTS':{util:{generateRandomUUID:()=>nonce}}}});
  return new (view.load('platform/Network').Network)();
}
test('HTTP adapter sends read-only bytes, limits data, refuses redirects, closes on failure and cancellation',async()=>{
  let destroyed=0, makeResponse, url, options;
  const http={RequestMethod:{POST:1},HttpDataType:{ARRAY_BUFFER:2},createHttp:()=>({
    destroy:()=>{destroyed++;},request:(u,o)=>{url=u;options=o;return makeResponse();}
  })};
  const src=new Sources(adapter({http})), address='10.0.0.1';
  makeResponse=()=>({responseCode:200,result:utf8('{"data":{"co2":765,"sensor_valid":true}}').buffer});
  a.equal((await src.lan(address,new Cancellation())).values[2],765);
  a.equal(url,'http://10.0.0.1/api/v1/command');
  a.deepEqual(decode(new Uint8Array(options.extraData)),{action:'status.get',request_id:'123456781234',params:{}});
  a.equal(options.maxRedirects,0);a.equal(options.usingProxy,false);a.equal(options.usingCache,false);
  a.equal(options.maxLimit,BODY_LIMIT);a.equal(options.method,1);a.equal(options.expectDataType,2);
  for (const [code,key] of [[2300047,'redirect'],[2300028,'timeout'],[99,'offline']]) {
    makeResponse=()=>{throw {code};};
    await a.rejects(src.lan(address,new Cancellation()),{key});
  }
  makeResponse=()=>({responseCode:401,result:''});
  await a.rejects(src.lan(address,new Cancellation()),{key:'auth'});
  makeResponse=()=>({responseCode:200,result:new ArrayBuffer(BODY_LIMIT+1)});
  await a.rejects(src.lan(address,new Cancellation()),{key:'invalid'});
  const token=new Cancellation();
  let finish;
  makeResponse=()=>new Promise(resolve=>{finish=resolve;});
  const req=src.lan(address,token);token.cancel();token.cancel();finish({responseCode:200});
  await a.rejects(req,{key:'cancelled'});a.equal(destroyed,7);
});
test('WSS adapter negotiates MQTT, accepts binary frames only and detaches every listener',async()=>{
  const callbacks=new Map();let opens=0,errors=0,closed=0,sent,received;
  const socket={on:(k,fn)=>callbacks.set(k,fn),off:k=>callbacks.delete(k),
    connect:async(url,opts)=>{a.equal(opts.protocol,'mqtt');return true;},
    send:async buf=>{sent=new Uint8Array(buf);return true;},close:async()=>{closed++;}};
  const pipe=adapter({webSocket:{createWebSocket:()=>socket}}).socket();
  pipe.start('mock',()=>opens++,bytes=>{received=bytes;},()=>errors++);
  callbacks.get('open')({code:0});a.equal(opens,1);
  const bytes=Uint8Array.of(1,2,3);
  pipe.send(bytes.subarray(1));a.deepEqual([...sent],[2,3]);
  callbacks.get('message')(undefined,bytes.buffer);a.deepEqual([...received],[1,2,3]);
  const late=callbacks.get('message');late(undefined,'text');a.equal(errors,1);
  pipe.close();pipe.close();late(undefined,'ignored');
  a.equal(closed,1);a.equal(callbacks.size,0);a.equal(errors,1);
});
test('RDB adapter coalesces opens, commits and rolls back SQLite batches, closes result sets',async t=>{
  const sqlite=new DatabaseSync(':memory:');t.after(()=>sqlite.close());
  let opens=0,commits=0,aborts=0,reads=0,closes=0;
  const store={
    async querySql(sql,args){
      reads++; const stmt=sqlite.prepare(sql);stmt.setReturnArrays(true);
      const rows=stmt.all(...args);let i=-1;
      return {goToNextRow:()=>++i<rows.length,get columnCount(){return rows[i].length;},
        getValue:j=>rows[i][j],close:()=>closes++};
    },
    async createTransaction(){
      sqlite.exec('BEGIN IMMEDIATE');
      return {execute:async(sql,args)=>sqlite.prepare(sql).run(...args),commit:async()=>{sqlite.exec('COMMIT');commits++;},
        rollback:async()=>{sqlite.exec('ROLLBACK');aborts++;}};
    }
  };
  const relationalStore={SecurityLevel:{S2:2},getRdbStore:async(_,opts)=>{
    a.equal(opts.encrypt,true);a.equal(opts.securityLevel,2);opens++;return store;}};
  const {archiveFor}=create({kits:{'@kit.ArkData':{relationalStore}}}).load('platform/Database');
  const [db,again]=await Promise.all([archiveFor({}),archiveFor({})]);
  a.equal(db,again);a.equal(opens,1);
  let cfg=await db.settings();cfg.profiles=[profile()];cfg.selected='first';cfg=await db.save(cfg);
  await db.record(cfg,sample(Date.now(),565));
  a.equal((await db.latest('first')).values[2],565);
  sqlite.exec("CREATE TRIGGER interruptSample BEFORE INSERT ON recent BEGIN SELECT RAISE(ABORT,'fixture'); END");
  await a.rejects(db.record(cfg,sample(Date.now()+10,1255)));
  const trend=await db.trend('first',2,0,Date.now()+100);
  a.equal(trend.avg,565);a.equal(trend.count,1);a.equal(commits,3);a.equal(aborts,1);a.equal(reads,closes);
});
test('ability lifecycle follows locale, dark mode, background and foreground',()=>{
  const ConfigurationConstant={ColorMode:{COLOR_MODE_NOT_SET:-1,COLOR_MODE_DARK:0}};
  const h=create({kits:{'@kit.AbilityKit':{ConfigurationConstant,UIAbility:class {}}}});
  const app=new (h.load('entryability/EntryAbility').default)();
  let page;
  app.context={config:{colorMode:0,language:'zh-Hans-CN'},getApplicationContext:()=>({setColorMode:v=>a.equal(v,-1)})};
  app.onCreate();app.onWindowStageCreate({loadContent:async name=>{page=name;}});
  a.equal(page,'pages/Index');a.equal(h.storage.get('airEnglish'),false);a.equal(h.storage.get('airDark'),true);
  app.onForeground();a.equal(h.storage.get('airForeground'),true);
  app.onConfigurationUpdate({colorMode:1,language:'en-US'});a.equal(h.storage.get('airEnglish'),true);
  a.equal(h.storage.get('airDark'),false);app.onBackground();a.equal(h.storage.get('airForeground'),false);
  app.onForeground();app.onDestroy();a.equal(h.storage.get('airForeground'),false);
});
test('form add and concurrent updates share one LAN poll and publish only sanitized data to Skylight forms',async()=>{
  const {archive}=await memory();let cfg=await archive.settings();
  cfg.selected='first';cfg.profiles=[profile()];cfg.widgetPoll=true;cfg=await archive.save(cfg);
  const sent=[];let requests=0;
  const formInfo={FormParam:{IDENTITY_KEY:'id',DIMENSION_KEY:'dim'},FormDimension:{Dimension_2_4:3}};
  const formProvider={getPublishedRunningFormInfos:async()=>[
    {formName:'AirSnapshot',formId:'11',dimension:3},{formName:'Other',formId:'12',dimension:2}],
    getPublishedRunningFormInfoById:async id=>({dimension:id==='11'?3:2}),
    updateForm:async(id,data)=>sent.push([id,data])
  };
  const kits={'@kit.FormKit':{FormExtensionAbility:class {},formProvider,formInfo,
    formBindingData:{createFormBindingData:x=>x}}};
  const http={RequestMethod:{POST:1},HttpDataType:{ARRAY_BUFFER:2},createHttp:()=>({
    destroy(){},request:async()=>{requests++;return {responseCode:200,
      result:utf8('{"device_id":"111111111111","sensor_valid":true,"co2":701}').buffer};}
  })};
  const transport=adapter({http});
  const view=create({kits,overrides:{'platform/Database':{archiveFor:async()=>archive},
    'platform/Network':{Network:class { constructor(){return transport;} }}}});
  const form=new (view.load('widget/AirFormAbility').default)();
  const binding=form.onAddForm({parameters:{id:'11',dim:3}});
  a.equal(binding.wide,true);
  await new Promise(setImmediate);a.equal(requests,0);a.equal(sent[0][1].sampled,'');
  form.onUpdateForm('11');form.onUpdateForm('13');
  await new Promise(setImmediate);a.equal(requests,1);a.equal(sent.length,3);
  a.equal(sent[1][1].co2,'701');
  a.equal(sent.find(([id,d])=>id==='11'&&d.sampled)[1].wide,true);
  a.equal(sent.find(([id])=>id==='13')[1].wide,false);
  const cards=new (view.load('platform/Cards').Cards)(archive);cards.update();
  await new Promise(setImmediate);a.equal(sent.length,4);a.equal(sent.at(-1)[0],'11');
  a.equal(sent.at(-1)[1].wide,true);
  a.ok(!JSON.stringify(sent).includes('111111111111'));
  a.ok(!JSON.stringify(sent).includes('10.9.0.7'));
});

test('first launch → local setup → saved dashboard → background → cold load uses real page wiring',async t=>{
  const {archive}=await memory();let requests=0;
  const kits={'@kit.FormKit':{formProvider:{getPublishedRunningFormInfos:async()=>[]}},
    '@kit.ArkTS':{util:{generateRandomUUID:()=>nonce}},
    '@kit.NetworkKit':{http:{RequestMethod:{POST:1},HttpDataType:{ARRAY_BUFFER:2},createHttp:()=>({
      destroy(){},
      async request(url,opts){
        a.equal(url,'http://10.8.7.6/api/v1/command');
        a.equal(decode(new Uint8Array(opts.extraData)).action,'status.get');
        requests++;
        if(requests>1)throw {code:2300028};
        return {responseCode:200,result:utf8('{"data":{"identity":{"mac":"11:11:11:11:11:11"},"sensors":{"co2":{"value":623,"valid":true,"unit":"ppm"}}}}').buffer};
      }
    })}}};
  const boot=async()=>{
    const app=create({kits,overrides:{'platform/Database':{archiveFor:async()=>archive}}});
    const page=app.render('pages/Index',{getUIContext:()=>({getHostContext:()=>({})})});
    t.after(()=>page.aboutToDisappear());
    page.onPageShow();await new Promise(setImmediate);
    return page;
  };
  const first=await boot();
  a.equal(first.screen.mode,'setup');a.equal(requests,0);
  const setup=create().render('components/DeviceSetup',{screen:first.screen,controller:first.controller});
  setup.address='10.8.7.6';setup.alias='测试房间';setup.connect();
  await new Promise(setImmediate);
  a.equal(first.screen.status,'live');a.equal(first.screen.sample.values[2],623);
  a.equal(first.screen.trend.count,1);a.equal(requests,1);
  first.onPageHide();first.aboutToDisappear();
  const reopened=await boot();
  a.equal(requests,2);a.equal(reopened.screen.settings.profiles[0].name,'测试房间');
  a.equal(reopened.screen.status,'offline');a.equal(reopened.screen.error,'timeout');
  a.equal(reopened.screen.sample.values[2],623);
  a.equal(reopened.screen.trend.count,1);
  await reopened.controller.enable(false);
  reopened.onPageHide();reopened.onPageShow();await new Promise(setImmediate);
  a.equal(requests,2);a.equal(reopened.screen.status,'paused');
});

test('system wake without UI records LAN history and publishes both desktop sizes and sanitized lock data',async()=>{
  const {archive}=await memory();
  const cfg=await archive.settings();
  cfg.profiles=[profile()];cfg.selected='first';cfg.backgroundMinutes=20;
  await archive.save(cfg);
  const sent=[];let requests=0;
  const http={RequestMethod:{POST:1},HttpDataType:{ARRAY_BUFFER:2},createHttp:()=>({
    destroy(){},request:async()=>{requests++;return {responseCode:200,
      result:utf8('{"device_id":"111111111111","sensor_valid":true,"co2":772}').buffer};}
  })};
  const network=adapter({http});
  const formProvider={getPublishedRunningFormInfos:async()=>[
    {formName:'AirSnapshot',formId:'a',dimension:2},{formName:'AirSnapshot',formId:'b',dimension:3},
    {formName:'AirLock',formId:'c',dimension:1}],updateForm:async(id,payload)=>sent.push(payload)};
  const view=create({kits:{'@kit.BackgroundTasksKit':{WorkSchedulerExtensionAbility:class {}},
    '@kit.FormKit':{formProvider,formBindingData:{createFormBindingData:x=>x},formInfo:{FormDimension:{Dimension_2_4:3}}}},
    overrides:{'platform/Database':{archiveFor:async()=>archive},'platform/Network':{Network:class {constructor(){return network}}}}});
  const worker=new (view.load('entryability/AirWorkAbility').default)();
  const work={workId:view.load('platform/Sampling').AIR_WORK};
  worker.onWorkStart(work);worker.onWorkStart(work);
  await new Promise(setImmediate);
  a.equal(requests,1);a.equal((await archive.latest('first')).values[2],772);
  a.equal((await archive.trend('first',2,0,Date.now()+500)).count,1);
  a.deepEqual(sent.map(x=>x.wide),[false,true,false]);
  a.deepEqual(sent.map(x=>x.co2),['772','772','772']);a.equal(sent[2].title,'');
  worker.onWorkStart(work);worker.onWorkStop(work);await new Promise(setImmediate);
  a.equal(sent.length,3);
});
