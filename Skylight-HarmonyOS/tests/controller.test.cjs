const { test } = require('node:test');
const assert = require('node:assert/strict');
const { core } = require('./load.cjs');
const { AirController } = core('controller');
const { AirError } = core('air');
const { Discovered } = core('mqtt');
const { memory, sample, profile } = require('./database.cjs');
function deferred() {
  let resolve, reject;
  const promise = new Promise((ok,no)=>{resolve=ok; reject=no;});
  return {promise, resolve, reject};
}
async function begin(t, overrides={}, seeded=false) {
  const { db, archive } = await memory();
  if (seeded) {
    const c=await archive.settings();
    c.profiles=[profile(),profile('second','222222222222')];c.selected='first';
    await archive.save(c);
  }
  let count=0;
  const env={db, archive, views:[], state:null, updates:0};
  const source={lan:async()=>sample(Date.now()), read:async p=>sample(Date.now(),700,p.device),...overrides};
  env.controller=new AirController(archive,source,{update(){env.updates++;}},()=>'room-'+(++count),
    s=>{env.state=s;env.views.push(s.mode+'-'+s.status);});
  t.after(()=>env.controller.dispose());
  await env.controller.show();
  return env;
}
test('new installation stays local, demo is opt-in, never written to the database or card', async t=>{
  let reads=0;
  const env=await begin(t,{read(){reads++}}), c=env.controller;
  assert.equal(env.state.mode,'setup');
  c.demo();assert.equal(env.state.status,'demo');
  c.demo(true);assert.equal(env.state.sample.values[2],1682);
  assert.equal(env.state.trend.points.at(-1).value,1682);
  await c.focus(5,1);assert.equal(env.state.trend.points.at(-1).value,406);
  c.demo(false);assert.equal(env.state.sample.values[2],682);
  await c.focus(5,2);assert.ok(env.state.trend.count>20);
  c.hide();await c.show();await c.home();
  assert.equal(env.state.mode,'setup');assert.equal(reads,0);assert.equal(env.updates,0);
  assert.equal(env.db.db.prepare('SELECT COUNT(*) n FROM recent').get().n,0);
});
test('pair LAN + cloud by device, forget credentials, rename, remove and re-open',async t=>{
  const d=new Discovered('111111111111','Desk','json');
  const env=await begin(t,{discover:async()=>[d],cloud:async()=>Object.assign(sample(Date.now()+1),{source:'cloud'})});
  const c=env.controller;
  await c.connect('10.0.0.7','书房');assert.equal(env.state.mode,'home');
  c.setup();await c.discover('cn','offline-fixture','test-value');
  assert.equal(env.state.devices.length,1);await c.link(d.device,'');
  assert.equal(env.state.settings.profiles.length,1); assert.equal(env.state.settings.profiles[0].name,'书房');
  assert.equal(env.state.settings.profiles[0].cloud,true);
  assert.equal(env.state.authenticated.length,1);
  for (const str of [JSON.stringify(env.state),env.db.db.prepare('SELECT state FROM prefs').get().state]) {
    assert.ok(!str.includes('offline-fixture') && !str.includes('test-value'));
  }
  c.setup();c.logout('room-1');assert.equal(env.state.authenticated.length,0);
  await c.rename('room-1','卧室');assert.equal(env.state.settings.profiles[0].name,'卧室');
  await c.configure(60,true);assert.equal(env.state.settings.widgetPoll,true);
  await c.remove('room-1');assert.equal(env.state.settings.profiles.length,0);
  assert.equal(env.state.settings.widgetPoll,false);
  await c.home();assert.equal(env.state.mode,'setup');
});
test('switching rooms cancels slow poll and discards results from a transport that ignored cancellation',async t=>{
  const slow=deferred(),started=deferred();let count=0;
  const env=await begin(t,{read:async(p,a,token)=>{
    if (++count===2) {started.resolve(token);return slow.promise;}
    return sample(Date.now(),p.key==='first'?500:850,p.device);
  }},true);
  const c=env.controller;
  const pending=c.refresh(),token=await started.promise;
  await c.refresh(); assert.equal(count,2);
  await c.select('second');assert.equal(token.cancelled,true);
  slow.resolve(sample(Date.now()+1000,3100));await pending;
  assert.equal(env.state.sample.values[2],850);assert.equal(env.state.settings.selected,'second');
  assert.equal((await env.archive.latest('first')).values[2],500);
});
test('hide and pause cancel work immediately and reject late callbacks; resume samples just once',async t=>{
  const slow=deferred(),started=deferred();let n=0;
  const env=await begin(t,{read:async(p,a,token)=>{
    if (++n===2) {started.resolve(token);return slow.promise;}
    return sample(Date.now(),500+n);
  }},true);
  const c=env.controller;
  const pending=c.refresh(),token=await started.promise;c.hide();
  const frames=env.views.length;assert.ok(token.cancelled);
  slow.resolve(sample(Date.now()+5000,1999));await pending;
  assert.equal(env.views.length,frames);
  await c.show();await c.show();assert.equal(n,3);
  await c.enable(false);await c.refresh();assert.equal(n,3);assert.equal(env.state.status,'paused');
  await c.enable(true);assert.equal(n,4);
});
test('failed connection shows stale time, failed write keeps the real reading and shows storage warning',async t=>{
  let n=0;
  const env=await begin(t,{read:async()=>{if(++n===2)throw new AirError('offline');return sample(Date.now(),670+n);}},true);
  await env.controller.refresh();assert.equal(env.state.status,'offline');assert.equal(env.state.sample.values[2],671);
  env.archive.record=async()=>{throw new Error('disk full')};
  await env.controller.refresh();assert.equal(env.state.status,'live');
  assert.equal(env.state.sample.values[2],673);assert.equal(env.state.archiveError,true);
});
test('uncertain identity never silently replaces a known device, stale discovery cannot link',async t=>{
  const late=deferred();let attempts=0;
  const env=await begin(t,{lan:async()=>sample(Date.now(),500,'ffffffffffff'),discover:()=>late.promise,cloud:async()=>{attempts++;}},true);
  const c=env.controller;c.setup();
  await c.connect('10.9.0.7','');assert.equal(env.state.error,'changed');
  const request=c.discover('us','a','b');c.hide();late.resolve([new Discovered('ffffffffffff','','json')]);await request;
  await c.show();await c.link('ffffffffffff','');assert.equal(attempts,0);
});
test('a manual connection test never restarts a paused monitor or archives a new sample',async t=>{
  let polls=0, checks=0;
  const env=await begin(t,{lan:async()=>{checks++;return sample(Date.now(),1400);},
    read:async()=>{polls++;return sample(Date.now(),420);}},true);
  const c=env.controller;
  await c.enable(false); c.setup();
  await c.connect('10.9.0.7','');
  assert.equal(checks,1);assert.equal(polls,1);assert.equal(env.state.status,'paused');
  assert.equal(env.state.settings.enabled,false);
  assert.equal((await env.archive.latest('first')).values[2],420);
  c.hide();await c.show();assert.equal(polls,1);
});
test('switching source clears a pairing error and cancels a pending cloud candidate', async t=>{
  const dev=new Discovered('111111111111','Test','json');
  const env=await begin(t,{discover:async()=>[dev]});
  const c=env.controller;
  await c.connect('not-a-host','');assert.equal(env.state.error,'address');
  c.clearDiscovery();assert.equal(env.state.error,'');
  await c.discover('cn','example','dummy');
  assert.equal(env.state.devices.length,1);
  c.setup();assert.equal(env.state.devices.length,0);
});
test('source selector immediately reads chosen route, retains history and refuses signed-out cloud',async t=>{
  const d=new Discovered('111111111111','Room','json'),calls=[];
  const env=await begin(t,{discover:async()=>[d],cloud:async()=>sample(Date.now()),
    read:async p=>{calls.push(p.route);return sample(Date.now())}});
  const c=env.controller;
  await c.connect('10.0.0.7','Room');c.setup();await c.discover('cn','test','secret');await c.link(d.device,'');
  aRoute('cloud');
  function aRoute(r){assert.equal(env.state.settings.profiles[0].route,r);assert.equal(env.state.settings.profiles.length,1)}
  for(const r of ['lan','cloud','auto']){c.setup();await c.chooseRoute('room-1',r);aRoute(r);assert.equal(calls.at(-1),r)}
  c.setup();c.logout('room-1');await c.chooseRoute('room-1','cloud');aRoute('auto');
  assert.equal(env.state.error,'relogin');assert.equal(env.state.mode,'setup');
});
