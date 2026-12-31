const {test}=require('node:test');
const a=require('node:assert/strict');
const fs=require('node:fs'), path=require('node:path');
const {root,ets,ts}=require('./load.cjs');
const read=f=>fs.readFileSync(path.join(root,f),'utf8');
const attr=f=>{
  const {config,error}=ts.parseConfigFileTextToJson(f,read(f));
  if(error)throw Error('Invalid config '+f);
  return config;
};
const app=attr('AppScope/app.json5').app;
const main='entry/src/main/';
const res=main+'resources/';
const entry=attr(main+'module.json5').module;
const form=attr(res+'base/profile/form_config.json').forms[0];
const byName=rows=>{
  const out=Object.fromEntries(rows.map(r=>[r.name,r.value]));
  a.equal(Object.keys(out).length,rows.length);
  return out;
};
const element=(dir,type)=>byName(attr(res+dir+'/element/'+type+'.json')[type]);
const exists=file=>a.ok(fs.statSync(path.join(root,file)).isFile(),file);

test('launcher and widget show the air brand under the existing update identity',()=>{
  a.equal(app.bundleName,'com.skylight.daikinair');
  a.equal(app.label,'$string:app_name');
  a.equal(entry.abilities[0].label,app.label);
  const brand='Skylight · 空气';
  a.equal(byName(attr('AppScope/resources/base/element/string.json').string).app_name,brand);
  for (const locale of ['base','en_US']) {
    const expected=locale==='base'?brand:'Skylight Air';
    a.equal(byName(attr('AppScope/resources/'+locale+'/element/string.json').string).app_name,expected);
    a.equal(element(locale,'string').form_name,expected);
  }
});

test('Stage module, API versions, profiles, lifecycle entry points and permissions agree',()=>{
  const profile=attr('build-profile.json5');
  const product=profile.app.products[0];
  a.equal(product.runtimeOS,'HarmonyOS');
  a.equal(product.compileSdkVersion,undefined);a.equal(product.targetSdkVersion,'26.0.0');
  a.equal(product.compatibleSdkVersion,'6.1.0(23)');
  for(const f of ['oh-package.json5','hvigor/hvigor-config.json5']) a.equal(attr(f).modelVersion,product.targetSdkVersion);
  a.equal(attr('entry/build-profile.json5').apiType,'stageMode');
  a.equal(profile.modules[0].name,entry.name);a.equal(entry.name,attr('entry/oh-package.json5').name);
  a.deepEqual(entry.deviceTypes,['phone','tablet','2in1']);
  a.deepEqual(entry.requestPermissions.map(p=>p.name),['ohos.permission.INTERNET']);
  a.equal(entry.mainElement,entry.abilities[0].name);
  for(const target of [...entry.abilities,...entry.extensionAbilities]) exists(main+target.srcEntry);
  const pages=attr(res+'base/profile/main_pages.json').src;
  a.deepEqual(pages,['pages/Index']);exists(main+'ets/'+pages[0]+'.ets');
  a.ok(read(main+entry.abilities[0].srcEntry).includes("loadContent('"+pages[0]+"')"));
  a.equal(entry.extensionAbilities[0].metadata[0].resource,'$profile:form_config');
  exists(main+form.src);
  a.equal(form.name,'AirSnapshot');a.deepEqual(form.supportDimensions,['2*2','2*4']);
  a.equal(form.updateDuration,1);a.equal(form.uiSyntax,'arkts');
  a.ok(read(main+form.src).includes("abilityName: '"+entry.mainElement+"'"));
});
test('local resources, English translations and every relative import resolve',()=>{
  const base=element('base','string'), colors=element('base','color');
  a.deepEqual(Object.keys(base).sort(),Object.keys(element('en_US','string')).sort());
  a.deepEqual(Object.keys(colors).sort(),Object.keys(element('dark','color')).sort());
  Object.assign(base,byName(attr('AppScope/resources/base/element/string.json').string));
  const resolve=(kind,key)=>{
    if(kind==='media') return exists('AppScope/resources/base/media/'+key+'.png');
    if(kind==='profile') return exists(res+'base/profile/'+key+'.json');
    a.ok((kind==='string'?base:colors)[key],kind+'/'+key);
  };
  for(const [,type,id] of JSON.stringify({app,entry,form}).matchAll(/\$(\w+):(\w+)/g)) resolve(type,id);
  for(const f of fs.readdirSync(ets,{recursive:true}).filter(f=>/\.(ets|ts)$/.test(f))) {
    const code=fs.readFileSync(path.join(ets,f),'utf8');
    for(const [,type,id] of code.matchAll(/\$r\('app\.(\w+)\.(\w+)'\)/g)) resolve(type,id);
    for(const [,relative] of code.matchAll(/from '(\.[^']+)'/g)){
      const file=path.resolve(ets,path.dirname(f),relative);
      a.ok(file.startsWith(ets+path.sep));
      a.ok(['.ts','.ets'].some(s=>fs.existsSync(file+s)),f+' '+relative);
    }
  }
});
test('light and dark text palettes maintain contrast across surfaces',()=>{
  const luminance=hex=>hex.slice(1).match(/../g).map(h=>parseInt(h,16)/255)
    .map(t=>t<=0.04045?t/12.92:((t+0.055)/1.055)**2.4)
    .reduce((s,v,i)=>s+v*[0.2126,0.7152,0.0722][i],0)+0.05;
  for (const mode of ['base','dark']) {
    const palette=element(mode,'color');
    for(const pair of ['ink/card','ink/wash','ink/page','note/page','note/card','good/good_bg',
      'watch/watch_bg','high/high_bg','accent/wash','on_primary/primary','note/wash','note/muted']) {
      const levels=pair.split('/').map(k=>luminance(palette[k]));
      a.ok(Math.max(...levels)/Math.min(...levels)>=4.5,mode+'/'+pair);
    }
  }
});
