const { test } = require('node:test');
const a = require('node:assert/strict');
const { core } = require('./load.cjs');
const { Archive, connected, pointAt, Statement } = core('history');
const { BUCKET, DAY, copySettings } = core('air');
const { memory, profile, sample } = require('./database.cjs');
const at = 1800000000000;
async function prepare() {
  const {db,archive} = await memory();
  const cfg = await archive.settings();
  cfg.profiles.push(profile(), profile('second','222222222222'));cfg.selected='first';
  return {db,archive,cfg: await archive.save(cfg)};
}
test('real SQLite statements preserve all readings, weighted means, extrema, timestamps and gaps',async()=>{
  const {archive,cfg} = await prepare();
  for(const [dt,v] of [[1,400],[60000,600],[BUCKET+1,950],[BUCKET+1,5000],[10,3100],[20*BUCKET,700]]) {
    await archive.record(cfg,sample(at+dt,v));
  }
  const t = await archive.trend('first',2,0,at+21*BUCKET);
  a.equal(t.points.length,3);a.equal(t.count,4);a.equal(t.min,400);a.equal(t.max,950);a.equal(t.avg,662.5);
  a.equal(t.points[0].value,500);
  a.equal(connected(t.points[0],t.points[1]),true);a.equal(connected(t.points[1],t.points[2]),false);
  a.equal(pointAt(t,1),2);
  const week = await archive.trend('first',2,1,at+21*BUCKET);
  a.equal(week.points[0].value,650);a.equal(week.count,4);a.equal(week.avg,662.5);
  a.equal((await archive.trend('first',4,2,at+21*BUCKET)).count,0);
  a.equal((await archive.trend('first',0,2,at+21*BUCKET)).count,4);
  a.equal((await archive.latest('first')).values[2],700);
});
test('cold reopen, profile isolation, changing address and stale card writes',async()=>{
  const {db,archive,cfg} = await prepare();
  await archive.record(cfg,sample(at));
  const again = new Archive(db); await again.open();
  const original = await again.settings();
  a.equal(original.profiles[0].device,'111111111111');
  const next = copySettings(original); next.selected='second';
  const updated = await again.save(next);
  await a.rejects(archive.record(updated,sample(at+1)),{key:'changed'});
  await again.record(updated,sample(at+10,460,'222222222222'));
  await archive.record(original,sample(at+1000,900));
  a.equal((await again.latest('first')).values[2],600);
  a.equal((await again.latest('second')).values[2],460);
  const after = copySettings(updated); after.profiles.shift();
  await again.save(after,'first');
  await archive.record(original,sample(at+2000,2000));
  a.equal((await again.latest('first')).at,0);
  a.equal((await again.trend('first',2,0,at+2000)).count,0);
  a.equal((await again.trend('second',2,0,at+2000)).count,1);
});
test('31-day pruning, all-invalid reading, paused monitoring and rollback on write failure',async()=>{
  const {db,archive,cfg}=await prepare();
  await archive.record(cfg,sample(at));
  await archive.record(cfg,sample(at+32*DAY));
  const invalid = sample(at+32*DAY+1); invalid.values.fill(null);
  await archive.record(cfg,invalid);
  a.equal((await archive.latest('first')).values[0],null);
  a.equal(db.db.prepare('SELECT COUNT(*) as n FROM history').get().n,4);
  await a.rejects(db.batch([new Statement('DELETE FROM recent'),new Statement('DROP TABLE missing_table')]));
  a.equal((await archive.latest('first')).at,invalid.at);
  cfg.enabled=false;
  await a.rejects(archive.record(cfg,sample(at+50*DAY)),{key:'changed'});
});
test('a stale remove cannot delete readings after another setting was committed',async()=>{
  const {archive,cfg}=await prepare();
  await archive.record(cfg,sample(at));
  const renamed=copySettings(cfg);
  renamed.profiles[0].name='still here';
  await archive.save(renamed);
  const stale=copySettings(cfg);
  stale.profiles.shift();stale.selected='second';
  await a.rejects(archive.save(stale,'first'),{key:'storage'});
  a.equal((await archive.settings()).profiles[0].name,'still here');
  a.equal((await archive.latest('first')).at,at);
  a.equal((await archive.trend('first',2,0,at+1)).count,1);
});
test('the chart breaks the line across a ten minute outage',async()=>{
  const {archive,cfg}=await prepare();
  for(const dt of [0,BUCKET+1000,3*BUCKET+1000]) await archive.record(cfg,sample(at+dt));
  const {points}=await archive.trend('first',2,0,at+4*BUCKET);
  a.equal(connected(points[0],points[1]),true);
  a.equal(connected(points[1],points[2]),false);
});
