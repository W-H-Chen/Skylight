const { test } = require('node:test');
const a = require('node:assert/strict');
const { create,demo } = require('./ark.cjs');
const { core } = require('./load.cjs');
const { profile, sample } = require('./database.cjs');
const { Screen } = core('controller');
const { cardData } = core('card');
const { Scale } = core('presentation');
const { METRICS } = core('air');

test('real builders place six accessible metrics in 1/2/3 columns and switch to two panes',()=>{
  for(const english of [true,false]) for (const dark of [true,false]) for (const width of [280,320,390,599,600,800,919,920,1280,1920]) {
    const view=create({english,dark}), screen=demo();
    view.render('pages/Index',{screen,windowWidth:width});
    const tiles = view.nodes('Button').filter(n=>n.attrs.accessibilityText);
    a.equal(tiles.length,6);
    a.equal(tiles.filter(n=>n.attrs.backgroundColor===view.colors.wash).length,1);
    METRICS.forEach((m,i)=>a.ok(tiles[i].attrs.accessibilityText.includes(m.unit)));
    const rows = view.nodes('Row').filter(n=>n.children.some(c=>tiles.includes(c)));
    a.equal(rows.length,width<310 ? 6 : width>=600 && width<920 ? 2 : 3);
    a.equal(view.nodes('Column').filter(n=>n.attrs.layoutWeight===55).length,width>=920 ? 1 : 0);
    a.equal(view.nodes('Canvas')[0].attrs.height,width>=600?246:182);
    a.ok(view.labels().includes(english?'Sample data':'示例数据'));
    a.ok(view.labels().includes('CO₂'));
    a.ok(view.labels().includes('682 ppm'));
    a.ok(view.labels().includes(english?'6 mo':'6个月'));
    a.ok(view.labels().includes(english?'All':'全部'));
    a.equal(view.nodes('Scroll')[0].attrs.backgroundColor,view.colors.page);
  }
});

test('metric, period and room selections and refresh buttons forward exactly one action',()=>{
  const view=create(),calls=[];
  const controller = new Proxy({},{get:(_,name)=>(...args)=>calls.push([name,...args])});
  const screen=Object.assign(new Screen(),{status:'live',sample:sample(Date.now())});
  screen.settings.profiles = [profile(),profile('other','222222222222')];
  screen.settings.selected='first';
  const page=view.render('pages/Index',{screen,windowWidth:360,controller});
  const press = name=>view.nodes('Button').find(b=>b.args[0]===name).attrs.onClick();
  view.nodes('Button').find(b=>b.attrs.accessibilityText?.startsWith('温度')).attrs.onClick();
  for (const name of ['30天','other','刷新','暂停监测','设备与设置']) press(name);
  a.deepEqual(calls,[['focus',3,0],['focus',2,2],['select','other'],['refresh'],['enable',false],['setup']]);
  view.nodes('Scroll')[0].attrs.onAreaChange({}, {width:1120});
  a.equal(page.windowWidth,1120);
  page.onPageHide();
  page.aboutToDisappear();
  a.deepEqual(calls.slice(-2),[['hide'],['dispose']]);
});

test('a large portrait tablet still stacks its chart, including after a freeform resize',()=>{
  const view=create(),screen=demo();
  const page=view.render('pages/Index',{screen,windowWidth:960,windowHeight:1400});
  a.equal(page.wide(),false);
  const tiles=view.nodes('Button').filter(b=>b.attrs.accessibilityText);
  a.equal(view.nodes('Row').filter(n=>n.children.some(c=>tiles.includes(c))).length,2);
  const resize=view.nodes('Scroll')[0].attrs.onAreaChange;
  resize({},{width:1400,height:960});a.equal(page.wide(),true);
  resize({},{width:460,height:960});a.equal(page.wide(),false);
});
test('offline tour highlights elevated CO₂, resets on demand and never needs platform services',()=>{
  for(const high of [false,true]) {
    const view=create(), screen=demo(undefined,2,0,high);let next;
    view.render('pages/Index',{screen,windowWidth:1280,controller:{demo:v=>{next=v;}}});
    a.equal(view.labels().includes('建议通风'),high);
    const target=high?'恢复普通示例':'模拟 CO₂ 偏高';
    view.nodes('Button').find(b=>b.args[0]===target).attrs.onClick();
    a.equal(next,!high);
  }
});

test('offline, paused and sensor preparation do not paint the cached reading as healthy',()=>{
  for (const [status,label] of [['offline','离线'],['paused','已暂停'],['warming','等待读数']]) {
    const view=create(), screen=Object.assign(new Screen(),{status,sample:sample(Date.now())});
    screen.settings.enabled = status!=='paused';
    screen.settings.profiles=[profile()]; screen.settings.selected='first';
    view.render('pages/Index',{screen});
    a.ok(view.labels().includes(label));
    a.ok(!view.labels().includes('舒适'));
    a.ok(view.labels().includes('暂无采样记录'));
    a.equal(view.nodes('Button').find(b=>b.args[0]==='刷新').attrs.enabled,status!=='paused');
    a.equal(view.nodes('Canvas').length,0);
  }
});

test('the onboarding flow is local by default, and cloud secrets clear on submit and hide',()=>{
  const view=create({english:true}),screen=Object.assign(new Screen(),{mode:'setup'}),calls=[];
  const controller={discover:(...args)=>calls.push(args),demo:()=>calls.push('demo')};
  view.render('pages/Index',{screen,windowWidth:1280,controller});
  a.ok(view.labels().includes('Local network'));a.equal(view.nodes('TextInput').length,2);
  view.nodes('Button').find(b=>b.args[0]==='Explore sample data').attrs.onClick();
  a.deepEqual(calls,['demo']);
  const v=create();
  const device=v.render('components/DeviceSetup',{screen,cloud:true,controller,user:'example',secret:'dummy'});
  const password=v.nodes('TextInput').find(n=>n.attrs.type==='Password');
  a.equal(password.attrs.enableAutoFill,false);a.equal(password.attrs.copyOption,'None');
  v.nodes('Button').find(b=>b.args[0]==='发现设备').attrs.onClick();
  a.equal(device.secret,'');a.deepEqual(calls.at(-1),['cn','example','dummy']);
  password.attrs.onChange('again');device.foreground=false;device.visibilityChanged();
  a.equal(device.user,'');a.equal(device.secret,'');
});

test('widget dimensions, zero values, units, offline timestamps and tap-to-open survive rendering',()=>{
  for(const wide of [true,false]) for(const dark of [true,false]) {
    const view=create({dark}), snapshot=cardData('Room',sample(Date.now()),true,true);
    view.render('widget/AirCard',{...snapshot,wide});
    const labels=view.labels();
    a.ok(labels.includes('0 µg/m³'));a.ok(labels.includes('600 ppm'));a.ok(labels.includes(snapshot.sampled));
    a.ok(labels.includes('连接中断'));a.equal(labels.includes('TVOC'),wide);
    view.root.children[0].attrs.onClick();
    a.deepEqual(view.actions,[{action:'router',abilityName:'EntryAbility'}]);
  }
});

test('chart draws finite coordinates and handles touch, hover, and every metric/time range',()=>{
  let paths=0;
  class Canvas {
    width=314; height=166;
    constructor(){
      return new Proxy(this,{get:(obj,key)=>key in obj ? obj[key] : (...values)=>{
        for (const v of values) if(typeof v==='number') a.ok(Number.isFinite(v));
        if (key==='stroke') paths++;
      }});
    }
    createLinearGradient(){return {addColorStop(){}};}
  }
  for (let metric=0;metric<6;metric++) for (let period=0;period<=4;period++) {
    const {trend}=demo(undefined,metric,period), view=create({canvas:Canvas,dark:metric%2===0});
    const chart=view.render('components/HistoryChart',{trend,metric,period});
    const canvas=view.nodes('Canvas')[0], {x}=new Scale(trend,314,166,metric);
    a.equal(typeof x,'function');
    canvas.attrs.onReady();
    view.nodes('Canvas')[1].attrs.onReady();
    canvas.attrs.onTouch({type:'Down',touches:[{x:0}]});a.equal(chart.cursor,0);
    canvas.attrs.onMouse({action:'Move',x:314});a.equal(chart.cursor,trend.points.length-1);
    canvas.attrs.onHover(false);a.equal(chart.cursor,-1);
    chart.aboutToDisappear();a.equal(chart.ready,false);
  }
  a.ok(paths>100);
});

test('screen pixels convert to vp and all six tile borders match the status, chart and setup panels',()=>{
  const display={getDefaultDisplaySync:()=>({densityPixels:2.25,getRoundedCorner:()=>[{radius:63}]})};
  const v=create({kits:{'@kit.ArkUI':{display}}});
  const corner=v.load('platform/Corners').screenCornerVp();
  a.equal(corner,28);
  for (const width of [320,390,800,1280]) {
    const view=create(), expected=width<360?26:28;
    view.render('pages/Index',{screen:demo(),physicalCorner:corner,windowWidth:width});
    const panels=view.nodes('Column').filter(n=>n.attrs.backgroundColor===view.colors.card);
    a.equal(panels.length,2);
    const tiles=view.nodes('Button').filter(n=>n.attrs.accessibilityText);
    a.equal(tiles.length,6);
    for(const node of [...panels,...tiles]){
      a.equal(node.attrs.borderRadius,expected);a.equal(node.attrs.clip,true);
      if(node.kind==='Button')a.equal(node.attrs.border.radius,expected);
    }
    const settings=create();
    settings.render('pages/Index',{screen:Object.assign(new Screen(),{mode:'setup'}),physicalCorner:corner,windowWidth:width});
    const cards=settings.nodes('Column').filter(n=>n.attrs.backgroundColor===settings.colors.card);
    a.equal(cards.length,2);
    for(const card of cards)a.equal(card.attrs.borderRadius,expected);
  }
  a.equal(create().load('platform/Corners').screenCornerVp(),0);
  a.equal(core('presentation').cardRadius(0,1280),28);
  for(const wide of [true,false]){
    const widget=create();
    widget.render('widget/AirCard',{wide,corner:25});
    a.equal(widget.nodes('Column')[0].attrs.borderRadius,25);
  }
});

test('dashboard and settings display the installed version and build even before pairing',()=>{
  for(const mode of ['home','setup','demo']){
    const screen=demo();screen.mode=mode;
    const bundleManager={BundleFlag:{GET_BUNDLE_INFO_DEFAULT:0},getBundleInfoForSelfSync:()=>({versionName:'9.3.2',versionCode:71})};
    const v=create({kits:{'@kit.AbilityKit':{bundleManager}}});
    v.render('pages/Index',{screen,windowWidth:320});
    a.ok(v.labels().includes('Skylight · 空气  9.3.2 (71)'));
  }
  const v=create();
  v.render('pages/Index',{screen:demo()});
  a.ok(v.labels().includes('Skylight · 空气'));
});

test('phone, small tablet, large tablet and split screen reflow in both directions without resetting selection',()=>{
  const cases=[
    [390,844,2,false,false],[844,390,2,true,false],[390,844,2,false,false],
    [600,800,3,false,true],[800,600,2,true,false],[720,360,2,true,false],
    [640,360,3,false,true],[800,1160,3,false,true],[1160,800,2,true,true],
    [960,1440,3,false,true],[1440,960,2,true,true],[1244,620,2,true,false],
    [420,700,2,false,false],[280,700,1,false,false]
  ];
  for(const english of [false,true]) for(const dark of [false,true]) {
    const screen=demo(undefined,0,2,true);
    for(const [w,h,columns,panes,tall] of cases) {
      const view=create({english,dark});
      const page=view.render('pages/Index',{screen,windowWidth:w,windowHeight:h});
      const tiles=view.nodes('Button').filter(n=>n.attrs.accessibilityText);
      const rows=view.nodes('Row').filter(n=>n.children.some(c=>tiles.includes(c)));
      a.equal(tiles.length,6);
      a.equal(rows.length,6/columns);
      a.equal(page.wide(),panes);
      a.equal(view.nodes('Column').some(n=>n.attrs.layoutWeight===55),panes);
      a.equal(view.nodes('Canvas')[0].attrs.height,tall?246:182);
      a.ok(view.labels().includes(english?'Skylight Air':'Skylight · 空气'));
      a.equal(tiles[0].attrs.backgroundColor,view.colors.wash);
      a.equal(page.screen.period,2);
      const resize=view.nodes('Scroll')[0].attrs.onAreaChange;
      resize({},{width:h,height:w});
      a.equal(page.wide(),core('presentation').twoPanes(h,w));
      resize({},{width:w,height:h});
      a.equal(page.wide(),panes);
      a.equal(page.screen.metric,0); a.equal(page.screen.period,2);
    }
  }
});
