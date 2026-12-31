const {test} = require('node:test');
const a = require('node:assert/strict');
const {core} = require('./load.cjs');
const {create} = require('./ark.cjs');
const {memory,profile,sample} = require('./database.cjs');
const {Settings,copySettings,customSeconds,savedUnit,INTERVALS,BACKGROUND_MINUTES,cardMinutes} = core('air');
const {intervalText} = core('presentation');
const {AirController,Screen} = core('controller');
const {Cancellation} = core('network');
const {scheduledCard} = core('card');

function config() {
  return Object.assign(new Settings(),{selected:'first',profiles:[profile()]});
}
test('interval validation, legacy settings and custom value/unit pairs survive round trips',()=>{
  a.deepEqual(INTERVALS,[5,15,30,60,300]);
  a.deepEqual(BACKGROUND_MINUTES,[5,10,20,30,60]);
  const legacy=config();delete legacy.foregroundUnit;delete legacy.backgroundUnit;
  legacy.interval=15;legacy.backgroundMinutes=30;
  const s=copySettings(legacy);
  a.equal(s.foregroundUnit,0);a.equal(s.backgroundUnit,0);
  a.equal(s.interval,15);a.equal(s.backgroundMinutes,30);
  for(const [amount,unit,bg,expected] of [
    ['1',1,false,1],['0',1,false,0],['17',1,false,17],[' 008 ',60,false,480],
    ['1.5',3600,true,0],['-5',60,true,0],['5',60,true,300],['4',60,true,0],['300',1,true,0],
    ['1e4',60,false,0],['',60,false,0],['12',120,false,0],['31',86400,false,0],
    ['30',86400,true,2592000],['2592001',1,false,0],['99999999',1,false,0]
  ]) a.equal(customSeconds(amount,unit,bg),expected);
  const choice=copySettings({...s,interval:60,foregroundUnit:1,backgroundMinutes:60,backgroundUnit:60});
  a.equal(intervalText(choice.interval,false,choice.foregroundUnit),'60 秒');
  a.equal(intervalText(choice.backgroundMinutes*60,false,choice.backgroundUnit),'60 分钟');
  a.equal(savedUnit(37,60,false),1);a.equal(savedUnit(900,1,true),60);
  const broken=copySettings({...choice,interval:-1,backgroundMinutes:4});
  a.equal(broken.interval,30);a.equal(broken.foregroundUnit,0);
  a.equal(broken.backgroundMinutes,0);a.equal(broken.backgroundUnit,0);
});

test('both pickers show the requested presets, edit in place, validate, cancel, apply and turn off',()=>{
  const v=create(),screen=new Screen(),calls=[];
  screen.settings=Object.assign(config(),{interval:13,foregroundUnit:1,backgroundMinutes:17,backgroundUnit:60});
  v.render('components/DeviceSetup',{screen,controller:{configure:(...args)=>calls.push(args)}});
  const [fg,bg]=v.instances.filter(n=>n.constructor.name==='IntervalPicker');
  a.ok(fg&&!fg.isBackground&&bg.isBackground);
  for(const s of ['5 秒','15 秒','30 秒','1 分钟','5 分钟','10 分钟','20 分钟','30 分钟','60 分钟','13 秒','17 分钟']) a.ok(v.labels().includes(s),s);
  const custom=v.nodes('Button').filter(n=>n.args[0]==='自定义');
  a.equal(custom.length,2);custom.forEach(n=>n.attrs.onClick());
  a.equal(fg.amount,'13');a.equal(bg.amount,'17');
  fg.amount='0';fg.submit();bg.amount='1';bg.submit();a.deepEqual(calls,[]);
  fg.amount='5';fg.draftUnit=3600;fg.submit();bg.amount='2';bg.draftUnit=86400;bg.submit();
  a.deepEqual(calls,[[18000,false,17,3600,60],[13,false,2880,1,86400]]);
  v.nodes('Button').find(n=>n.args[0]==='关闭后台采集').attrs.onClick();
  a.deepEqual(calls.at(-1),[13,false,0,1,0]);
  for(const isBackground of [true,false]){
    const editor=create(),e=editor.render('components/IntervalPicker',{isBackground,editing:true,amount:'0',draftUnit:60});
    a.equal(editor.labels().includes('秒'),!isBackground);
    a.equal(editor.nodes('Button').find(n=>n.args[0]==='应用').attrs.enabled,false);
    editor.nodes('TextInput')[0].attrs.onChange('7');
    editor.nodes('Button').find(n=>n.args[0]==='小时').attrs.onClick();
    a.equal(e.parsed(),25200);
    editor.nodes('Button').find(n=>n.args[0]==='取消').attrs.onClick();
    a.equal(e.editing,false);
  }
});

test('the real controller stores custom units independently and uses the selected poll delay after returning home',async t=>{
  const {archive}=await memory();
  await archive.save(config());
  const frames=[];
  const c=new AirController(archive,{read:async()=>sample(Date.now())},{update(){}},()=>'',s=>frames.push(s));
  t.after(()=>c.dispose());
  await c.show();c.setup();
  await c.configure(37,false,17,1,60);
  await c.configure(37,true);
  const value=await archive.settings();
  a.deepEqual([value.interval,value.foregroundUnit,value.backgroundMinutes,value.backgroundUnit,value.widgetPoll],[37,1,17,60,true]);
  await c.configure(0,false,2,0,0);
  a.deepEqual(await archive.settings(),value);
  await c.home();
  a.equal(c.timer._idleTimeout,37000);
  c.setup();await c.configure(2592000,true,43200,86400,86400);
  await c.home();
  a.equal(c.timer._idleTimeout,2147483647);
  c.hide();a.equal(c.timer,-1);
});

test('short background intervals are rearmed on cards, keep a fallback and never leak into cloud or pause',async()=>{
  const jobs=[],plans=[],s=config();
  const workScheduler={obtainAllWorks:async()=>jobs,NetworkType:{NETWORK_TYPE_WIFI:7},
    startWork(job){jobs.push(job)},stopWork(job){jobs.splice(jobs.indexOf(job),1)}};
  const formProvider={getPublishedRunningFormInfos:async()=>[{formId:'lock',formName:'AirLock'},{formId:'1',formName:'AirSnapshot'}],
    setFormNextRefreshTime:async(...args)=>plans.push(args)};
  const v=create({kits:{'@kit.FormKit':{formProvider},'@kit.BackgroundTasksKit':{workScheduler}}});
  const {planPublishedCards,planCard}=v.load('platform/Cards');
  const job=new (v.load('platform/Sampling').Sampling)();
  for(const minutes of [5,10,17,19,20,30,60,81,2000,43200]){
    s.backgroundMinutes=minutes;
    a.equal(await planPublishedCards(s),minutes<20);
    a.equal(await job.reconcile(s),true);
    a.equal(jobs.length,1);a.equal(jobs[0].repeatCycleTime,Math.min(1440,Math.max(minutes,20))*60000);
  }
  a.deepEqual(plans,[['1',5],['1',10],['1',17],['1',19]]);
  s.backgroundMinutes=7;
  s.enabled=false;a.equal(await planCard('1',s),false);await job.reconcile(s);a.equal(jobs.length,0);
  s.enabled=true;s.profiles[0].route='cloud';a.equal(cardMinutes(s),0);
  s.profiles[0].route='lan';formProvider.getPublishedRunningFormInfos=async()=>[];
  a.equal(await planPublishedCards(s),false);
  formProvider.setFormNextRefreshTime=async()=>{throw Error()};a.equal(await planCard('1',s),false);
});

test('card and fallback share the persisted sample age, no extra reads before the requested time',async()=>{
  const {archive}=await memory();
  let cfg=await archive.save(Object.assign(config(),{backgroundMinutes:7}));
  const now=1800000000000;
  let n=0;
  const run=(minutes,worker=false)=>scheduledCard(archive,{read:async()=>{n++;return sample(now+minutes*60000)}},
    new Cancellation(),now+minutes*60000,worker);
  await run(0);await run(4,true);await run(6);a.equal(n,1);
  await run(7);await run(7,true);a.equal(n,2);
  cfg.backgroundMinutes=0;cfg=await archive.save(cfg);
  await run(70);await run(70,true);a.equal(n,2);
  cfg.backgroundMinutes=2880;cfg=await archive.save(cfg);
  await run(1447,true);a.equal(n,2);await run(2887,true);a.equal(n,3);
});

test('a scheduled widget callback re-arms itself even on a cache hit and stops doing so after pause',async()=>{
  const {archive}=await memory();
  let s=await archive.save(Object.assign(config(),{backgroundMinutes:10}));
  await archive.record(s,sample(Date.now()));
  const planned=[],sent=[];
  const kit={FormExtensionAbility:class {},formProvider:{
    setFormNextRefreshTime:async(...a)=>planned.push(a),
    getPublishedRunningFormInfoById:async()=>({formName:'AirSnapshot',dimension:2}),
    updateForm:async(_,d)=>sent.push(d)
  },formBindingData:{createFormBindingData:x=>x},formInfo:{FormDimension:{Dimension_2_4:3}}};
  const v=create({kits:{'@kit.FormKit':kit},overrides:{'platform/Database':{archiveFor:async()=>archive},
    'platform/Network':{Network:class {}}}});
  const ability=new (v.load('widget/AirFormAbility').default)();
  ability.onUpdateForm('widget-1');await new Promise(setImmediate);
  a.deepEqual(planned,[['widget-1',10]]);a.equal(sent[0].co2,'600');
  s.enabled=false;await archive.save(s);
  ability.onUpdateForm('widget-1');await new Promise(setImmediate);
  a.equal(planned.length,1);a.equal(sent.at(-1).paused,true);
});
