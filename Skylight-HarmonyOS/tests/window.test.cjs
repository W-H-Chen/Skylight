const {test}=require('node:test');
const a=require('node:assert/strict');
const {create,demo}=require('./ark.cjs');
const {core}=require('./load.cjs');
const {Scale}=core('presentation');
const {DAY}=core('air');

test('edge-to-edge theme and safe insets follow system changes and remove only the app listener',async()=>{
  const window={AvoidAreaType:{TYPE_SYSTEM:0,TYPE_NAVIGATION_INDICATOR:4,TYPE_CUTOUT:1}};
  const ConfigurationConstant={ColorMode:{COLOR_MODE_NOT_SET:-1,COLOR_MODE_DARK:0}};
  const deviceInfo={deviceType:'tablet'};
  const h=create({kits:{'@kit.ArkUI':{window},'@kit.BasicServicesKit':{deviceInfo},'@kit.AbilityKit':{ConfigurationConstant,UIAbility:class {}}}});
  const app=new (h.load('entryability/EntryAbility').default)();
  app.context={config:{language:'zh',colorMode:1},getApplicationContext:()=>({setColorMode(){}})};
  let listener,immersive,base,bars,rotated=false;
  const win={
    getUIContext:()=>({px2vp:n=>n/2.25}),
    getWindowAvoidArea(type){
      return {topRect:{height:type===0?90:0},bottomRect:{height:type===4?63:0},
        leftRect:{width:rotated&&type===1?45:0},rightRect:{width:0}};
    },
    on(type,callback){a.equal(type,'avoidAreaChange');listener=callback},
    off(type,callback){a.equal(type,'avoidAreaChange');a.equal(callback,listener);listener=null},
    async setWindowLayoutFullScreen(full){immersive=full},
    setWindowBackgroundColor(color){base=color},async setWindowSystemBarProperties(b){bars=b}
  };
  app.onCreate();
  app.onWindowStageCreate({getMainWindowSync:()=>win,loadContent:async name=>a.equal(name,'pages/Index')});
  await new Promise(setImmediate);
  a.equal(immersive,true);a.equal(base,h.colors.page);
  a.equal(bars.statusBarColor,'#00000000');a.equal(bars.navigationBarColor,'#00000000');
  a.deepEqual({...h.storage.get('airInsets')},{top:40,bottom:28,left:0,right:0});
  rotated=true;listener();
  a.equal(h.storage.get('airInsets').left,20);
  app.onConfigurationUpdate({colorMode:0});
  a.equal(base,create({dark:true}).colors.page);a.equal(bars.statusBarContentColor,'#FFFFFF');
  h.render('pages/Index',{screen:demo(),insets:h.storage.get('airInsets')});
  a.equal(h.root.children[0].attrs.padding.left,20);
  a.equal(h.nodes('Scroll')[0].attrs.expandSafeArea,undefined);
  deviceInfo.deviceType='2in1';bars=undefined;
  app.onConfigurationUpdate({colorMode:1});
  a.equal(base,h.colors.page);a.equal(bars,undefined);
  deviceInfo.deviceType='phone';app.onConfigurationUpdate({colorMode:0});
  a.equal(bars.navigationBarContentColor,'#FFFFFF');
  app.onWindowStageDestroy();a.equal(listener,null);
});

test('chart fonts use physical pixels while keeping readable logical sizes across display densities',()=>{
  for(const density of [1,1.5,2.25,3.5]){
    const v=create(),chart=v.render('components/HistoryChart',{trend:demo().trend,getUIContext:()=>({vp2px:size=>density*size})});
    a.equal(chart.font(22,true),'bold '+Math.round(22*density)+'px sans-serif');
    a.equal(chart.font(17),Math.round(17*density)+'px sans-serif');
  }
});

test('multi-day chart ticks never repeat the same date on a wide tablet',()=>{
  const t=demo().trend;
  for(const days of [2.2,3,4,6,7,8,14,30,182]){
    t.start=t.end-days*DAY;
    const scale=new Scale(t,850,246,0);
    const dates=scale.times().map(at=>scale.axisTime(at));
    a.equal(new Set(dates).size,dates.length);
  }
});
