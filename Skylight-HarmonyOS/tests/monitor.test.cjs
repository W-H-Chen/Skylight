const {test}=require('node:test');
const a=require('node:assert/strict');
const {core}=require('./load.cjs');
const {create}=require('./ark.cjs');
const {memory,profile,sample}=require('./database.cjs');
const {Sources,Cancellation}=core('network');
const {scheduledCard}=core('card');
const {Settings,copySettings}=core('air');
const {configure}=require('../tools/lock-card.cjs');
function both(){
  const cfg=new Settings();
  cfg.selected='first';
  cfg.profiles=[Object.assign(profile(),{cloud:true})];
  return cfg;
}
test('legacy settings default to auto, strict routes never fall back and survive reload',async()=>{
  const cfg=both(),p=cfg.profiles[0],src=new Sources({}),calls=[];
  delete p.route;
  a.equal(copySettings(cfg).profiles[0].route,'auto');
  const run=account=>src.read(copySettings(cfg).profiles[0],account,new Cancellation());
  src.lan=async()=>{calls.push('lan');throw new Error('offline')};
  src.cloud=async()=>{calls.push('cloud');return sample(Date.now())};
  await run({region:'cn'});a.deepEqual(calls,['lan','cloud']);calls.length=0;
  p.route='lan';await a.rejects(run({region:'cn'}));a.deepEqual(calls,['lan']);calls.length=0;
  p.route='cloud';await a.rejects(run(),e=>e.key==='relogin');a.deepEqual(calls,[]);
  await run({region:'cn'});a.deepEqual(calls,['cloud']);
});
test('background work is opt-in and independent of cards, skips fresh data and obeys cloud and pause',async()=>{
  const {archive}=await memory();let cfg=await archive.save(both());
  const now=Date.now();let n=0;
  const poll=(dt=0,worker=true)=>scheduledCard(archive,{read:async()=>{n++;return sample(now+dt)}},new Cancellation(),now+dt,worker);
  await poll();a.equal(n,0);
  cfg.backgroundMinutes=20;cfg=await archive.save(cfg);
  await poll();await poll(5*60000);a.equal(n,1);
  await poll(20*60000);a.equal(n,2);
  cfg.widgetPoll=true;cfg.profiles[0].route='cloud';cfg=await archive.save(cfg);
  await poll(50*60000);await poll(50*60000,false);a.equal(n,2);
  cfg.profiles[0].route='lan';cfg.enabled=false;await archive.save(cfg);
  a.equal((await poll(60*60000)).paused,true);a.equal(n,2);
});
test('scheduler deduplicates, reschedules and removes only its own Wi-Fi job',async()=>{
  let jobs=[{workId:3}],starts=0;
  const workScheduler={obtainAllWorks:async()=>jobs,NetworkType:{NETWORK_TYPE_WIFI:7},
    startWork(job){jobs.push(job);starts++},stopWork(job,cancel){a.ok(cancel);jobs=jobs.filter(j=>j!==job)}};
  const {Sampling}=create({kits:{'@kit.BackgroundTasksKit':{workScheduler}}}).load('platform/Sampling');
  const s=new Sampling(),cfg=both();
  cfg.backgroundMinutes=20;
  await s.reconcile(cfg);await s.reconcile(cfg);
  a.equal(starts,1);a.equal(jobs[1].repeatCycleTime,1200000);a.equal(jobs[1].networkType,7);
  cfg.backgroundMinutes=60;await s.reconcile(cfg);a.equal(jobs.length,2);a.equal(jobs[1].repeatCycleTime,3600000);
  cfg.profiles[0].route='cloud';await s.reconcile(cfg);a.deepEqual(jobs,[{workId:3}]);
  cfg.profiles[0].route='auto';await s.reconcile(cfg);cfg.enabled=false;await s.reconcile(cfg);
  a.deepEqual(jobs,[{workId:3}]);
  workScheduler.obtainAllWorks=async()=>{throw Error()};a.equal(await s.reconcile(cfg),false);
});
test('lock card is optional, provides only air data and time and never displays room name',async()=>{
  const cfg=configure({forms:[{name:'AirSnapshot'}]},true);
  configure(cfg,true);a.equal(cfg.forms.length,2);a.deepEqual(cfg.forms[1].supportDimensions,['1*2']);
  configure(cfg,false);a.equal(cfg.forms.length,1);
  const out=[];
  const kit={formProvider:{getPublishedRunningFormInfos:async()=>['AirLock','AirSnapshot'].map(formName=>({formName,formId:formName})),
    updateForm:async(id,data)=>out.push(data)},formBindingData:{createFormBindingData:x=>x},formInfo:{FormDimension:{Dimension_2_4:3}}};
  const v=create({kits:{'@kit.FormKit':kit}});
  await v.load('platform/Cards').publishCards(core('card').cardData('private room',sample(Date.now()),true,false));
  a.equal(out[1].title,'private room');a.equal(out[0].title,'');a.equal(out[0].temperature,'—');
  v.render('widget/AirLock',out[0]);
  a.deepEqual(v.nodes('Text').map(x=>x.args[0]),['CO₂ 600','PM2.5 0',out[0].sampled]);
});
