const {test}=require('node:test');
const assert=require('node:assert/strict');
const {core}=require('./load.cjs');
const {scheduledCard,readCard}=core('card');
const {Cancellation}=core('network');
const {memory,profile,sample}=require('./database.cjs');
const now=1800000000000;
test('form refresh is opt-in, LAN-only, skips recent samples and obeys monitoring switch',async()=>{
 const {archive}=await memory();
 let cfg=await archive.settings();
 let n=0;
 const src={read:async(p,a)=>{assert.equal(a,undefined);n++;return sample(now);}};
 const poll=()=>scheduledCard(archive,src,new Cancellation(),now+30000);
 assert.equal((await poll()).title,'');
 cfg.profiles=[profile()];cfg.selected='first';cfg=await archive.save(cfg);
 await poll();assert.equal(n,0);
 cfg.widgetPoll=true;cfg=await archive.save(cfg);
 const card=await poll();assert.equal(n,1);assert.equal(card.co2,'600');assert.equal(card.pm25,'0');assert.equal(card.humidity,'—');
 assert.ok(!JSON.stringify(card).includes('10.9.0.7'));
 await poll();assert.equal(n,1);
 cfg.enabled=false;cfg=await archive.save(cfg);
 assert.equal((await scheduledCard(archive,src,new Cancellation(),now+900000)).paused,true);
 cfg.enabled=true;cfg.profiles[0].cloud=true;cfg.profiles[0].endpoint='';await archive.save(cfg);
 await scheduledCard(archive,src,new Cancellation(),now+1800000);
 assert.equal(n,1);
});
test('a form delayed across device deletion cannot republish its reading',async()=>{
 const {archive}=await memory();
 let cfg=await archive.settings();
 cfg.profiles=[profile()];cfg.selected='first';cfg.widgetPoll=true;cfg=await archive.save(cfg);
 const result=await scheduledCard(archive,{read:async()=>{
   cfg.profiles=[];cfg.selected='';await archive.save(cfg,'first');return sample(now);
 }},new Cancellation(),now);
 assert.equal(result.sampled,'');assert.equal((await readCard(archive)).title,'');
 assert.equal((await archive.latest('first')).at,0);
});
