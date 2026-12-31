const {test}=require('node:test');
const a=require('node:assert/strict');
const {create,demo}=require('./ark.cjs');
const {core}=require('./load.cjs');
const {memory,profile,sample}=require('./database.cjs');
const {Archive,Trend,Point}=core('history');
const {Settings,DAY,BUCKET,copySettings}=core('air');
const {Bubble,Scale,tangent}=core('presentation');
const now=1800000000000;

test('old samples roll up atomically without double counting, surviving reopen and device removal',async()=>{
  const {db,archive}=await memory();
  const cfg=await archive.save(Object.assign(new Settings(),{profiles:[profile(),profile('other')],selected:'first'}));
  const begin=now-190*DAY;
  for(const [dt,value] of [[0,401],[1000,402],[BUCKET,403],[10*DAY,999],[10*DAY+5,1000],[160*DAY,511],[190*DAY,612]]){
    await archive.record(cfg,sample(begin+dt,value));
  }
  const reopen=new Archive(db);await reopen.open();
  await reopen.record(cfg,sample(now+1,611));
  const at=now+3000;
  const all=await reopen.trend('first',2,4,at);
  a.equal(all.count,8);a.equal(all.min,401);a.equal(all.max,1000);
  a.equal(all.avg,(401+402+403+999+1000+511+612+611)/8);
  a.ok(all.start<begin&&all.end>now);
  const half=await reopen.trend('first',2,3,at);
  a.equal(half.count,5);a.equal(half.min,511);a.equal(half.max,1000);
  const one=await reopen.trend('first',2,0,at);
  a.equal(one.count,2);a.equal(one.avg,611.5);
  a.equal((await reopen.trend('other',2,4,at)).count,0);
  const updated=copySettings(cfg);updated.profiles[0].name='rename';
  const latest=await reopen.save(updated);
  const stale=copySettings(cfg);stale.profiles.shift();stale.selected='other';
  await a.rejects(archive.save(stale,'first'),{key:'storage'});
  a.equal((await reopen.trend('first',2,4,at)).count,8);
  latest.profiles.shift();latest.selected='other';await reopen.save(latest,'first');
  a.equal((await archive.trend('first',2,4,at)).count,0);
  a.equal(db.db.prepare('SELECT COUNT(*) AS n FROM halfdays').get().n,0);
});

test('multi-year history still includes the newest sample and keeps the display bounded',async()=>{
  const {archive,db}=await memory();
  const insert=db.db.prepare("INSERT INTO halfdays VALUES('a',0,?, ?,1,?,?,?,?)");
  for(let i=0;i<4801;i++){
    const time=now-(4800-i)*DAY/2;
    insert.run(time,i,i,i,time,time);
  }
  const all=await archive.trend('a',0,4,now);
  a.equal(all.count,4801);a.equal(all.max,4800);a.equal(all.avg,2400);
  a.ok(all.points.length<=602);a.equal(all.points.at(-1).last,now);
  a.ok(all.step>=DAY/2);
  const labels=new Scale(all,600,246,0).times();
  a.ok(labels.length>1);a.ok(labels.every(t=>t>=all.start&&t<=all.end));
});

test('a failed archive transfer rolls the whole transaction back before pruning',async()=>{
  const {archive,db}=await memory();
  const s=await archive.save(Object.assign(new Settings(),{selected:'first',profiles:[profile()]}));
  await archive.record(s,sample(now));
  db.db.exec("CREATE TRIGGER stop_archive BEFORE INSERT ON halfdays BEGIN SELECT RAISE(ABORT,'full'); END;");
  await a.rejects(archive.record(s,sample(now+50*DAY)));
  a.equal((await archive.latest('first')).at,now);
  a.equal((await archive.trend('first',2,4,now+50*DAY)).count,1);
  db.db.exec('DROP TRIGGER stop_archive');
  await archive.record(s,sample(now+50*DAY));
  a.equal((await archive.trend('first',2,4,now+50*DAY)).count,2);
});

test('callout flips at edges and remains wholly on the foreground canvas at narrow widths',()=>{
  for(const width of [164,214,238,290,340,419,420,640,1190]) for(const height of [182,246]){
    for(const x of [1,width/4,width/2,width-5])for(const y of [9,height/2,height-25])for(const details of [true,false]){
      const b=new Bubble(width,height,x,y,details);
      a.ok(b.x>=0&&b.y>=0&&b.x+b.w<=width&&b.y+b.h<=height);
      a.ok(x<b.x||x>b.x+b.w||y<b.y||y>b.y+b.h,JSON.stringify({x,y,b}));
    }
  }
  a.ok(new Bubble(480,246,40,180,false).x>40);
  a.ok(new Bubble(480,246,456,180,false).x<456);
  a.equal(tangent(-10,12),0);a.equal(tangent(16,0),0);
  a.ok(tangent(16,2)>0&&tangent(16,2)<4);
});

test('a single reading, a flat zero and negative temperatures have usable domains and ticks',()=>{
  for(const value of [0,-12.4,0.1,1572]){
    const t=new Trend([new Point(now,now,value,value,value,1)],now,4);
    const s=new Scale(t,308,182,value<0?3:2);
    a.ok(s.high>s.low);a.ok(s.y(value)<=s.bottom);a.ok(s.y(value)>=s.top);
    a.ok(Math.abs(s.ratio(s.x(now))-0.5)<0.0001);
    a.ok(s.times().every(time=>s.axisTime(time).includes(':')));
  }
});

function spyCanvas(){
  return class {
    width=530;height=246;ops=[];
    constructor(){return new Proxy(this,{get:(o,k)=>k in o?o[k]:(...args)=>o.ops.push([k,...args])});}
    createLinearGradient(){return {addColorStop(){}}}
  }
}
test('dragging repaints only the front layer, retains selection across polling and releases on cancel',()=>{
  const v=create({canvas:spyCanvas()}),s=demo(now,0,0);
  const chart=v.render('components/HistoryChart',{trend:s.trend,metric:0,period:0});
  const [back,front]=v.nodes('Canvas');back.attrs.onReady();front.attrs.onReady();
  a.equal(front.attrs.hitTestBehavior,'None');
  chart.paint();const n=chart.ctx.ops.length;
  a.ok(chart.ctx.ops.some(o=>o[0]==='bezierCurveTo'));
  back.attrs.onTouch({type:'Down',touches:[{x:211}]});
  const before=chart.cursor; a.ok(before>0);
  back.attrs.onTouch({type:'Move',touches:[{x:300}]});a.ok(chart.cursor>before);
  const selected=chart.cursor;
  a.equal(chart.ctx.ops.length,n);
  a.ok(chart.front.ops.some(o=>o[0]==='fillText'&&o[1].includes('µg/m³')));
  a.ok(chart.front.ops.some(o=>o[0]==='fillText'&&/\d\d\/\d\d \d\d:\d\d/.test(o[1])));
  a.ok(chart.front.ops.some(o=>o[0]==='quadraticCurveTo'));
  chart.trend=demo(now+5000,0,0).trend;chart.changed();
  a.equal(chart.cursor,selected);
  back.attrs.onTouch({type:'Up',touches:[]});a.equal(chart.cursor,selected);
  back.attrs.onTouch({type:'Cancel',touches:[]});a.equal(chart.cursor,-1);
  chart.aboutToDisappear();
});

test('all six warning tiles share the Mac timing, do not pulse healthy data and stop offscreen',()=>{
  const v=create(),sample=demo().sample,animations=[];
  sample.values=[66,400,1664,12,70,500];
  const grid=v.render('components/MetricGrid',{fresh:true,sample,
    getUIContext:()=>({animateTo(options,run){animations.push(options);run()}})});
  a.equal(v.nodes('Text').filter(n=>n.attrs.textShadow).length,6);
  a.equal(v.nodes('Text').filter(n=>n.attrs.scale).length,6);
  const visibility=v.nodes('Column').find(c=>c.attrs.onVisibleAreaChange).attrs.onVisibleAreaChange;
  visibility(true);grid.syncMotion();
  a.deepEqual(animations.map(x=>x.duration),[1650,1650]);a.equal(animations[1].playMode,'Alternate');
  a.ok(grid.expanding&&grid.glowing);
  grid.foreground=false;grid.syncMotion();a.ok(!grid.expanding&&!grid.glowing);
  grid.foreground=true;grid.syncMotion();a.ok(grid.glowing);
  visibility(false);a.ok(!grid.glowing);visibility(true);
  grid.fresh=false;grid.syncMotion();a.ok(!grid.glowing);
  const healthy=create();healthy.render('components/MetricGrid',{fresh:true,sample:demo().sample});
  a.equal(healthy.nodes('Text').filter(n=>n.attrs.textShadow||n.attrs.scale).length,0);
  grid.aboutToDisappear();
});
