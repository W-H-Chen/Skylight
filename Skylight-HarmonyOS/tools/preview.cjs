// Produce a local QA page from the real ArkUI builders and the same sample data as the app.
// It contains no HTTP, MQTT, database or device APIs. Open Preview.html in a local browser.
const fs = require('node:fs');
const path = require('node:path');
const { create,demo,compiled,element,flatten } = require('../tests/ark.cjs');
const { root,ets,transpile } = require('../tests/load.cjs');
const overrides = {'platform/Network':{},'platform/Database':{},'platform/Cards':{}};
const test = create({overrides});
test.render('pages/Index',{screen:demo()});
test.render('widget/AirCard');
const scripts = [create, demo, flatten].map(f=>f.toString());
const app=JSON.parse(fs.readFileSync(path.join(root,'AppScope/app.json5'),'utf8')).app;
scripts.push('const previewVersion='+JSON.stringify(app.versionName+' ('+app.versionCode+')')+';');
const resources = {base:{},dark:{},en_US:{}};
for(const name of ['base','dark']) resources[name].color=element(name,'color');
for(const name of ['base','en_US']) resources[name].string=element(name,'string');
scripts.push('const element=(dir,key)=>('+JSON.stringify(resources)+')[dir][key];');
scripts.push('const views={'+[...compiled].map(([id,f])=>JSON.stringify(id)+':'+f.toString()).join(',')+'};');
scripts.push('const compile=id=>views[id]; const overrides='+JSON.stringify(overrides)+';');
scripts.push('const modules={network:{}};const core=name=>modules[name];');
for (const id of ['air','history','demo','controller','presentation','card']) {
  let source=fs.readFileSync(path.join(ets,'core',id+'.ts'),'utf8');
  // Only the view model and formatting are needed. Exclude all persistence and operations.
  if(id==='controller') source=source.slice(0,source.indexOf('export interface CardNotifier'));
  if(id==='history') source=source.slice(0,source.indexOf('const schema'));
  if(id==='card') source=source.slice(0,source.indexOf('export async function readCard'));
  scripts.push('(function(exports,require){\n'+transpile(source,id)+'\n})(modules.'+id+'={},p=>core(p.slice(2)));');
}
scripts.push(fs.readFileSync(path.join(__dirname,'preview-client.js'),'utf8'));
// Parse every generated module in one scope to catch syntax errors and collisions before writing.
new (require('node:vm').Script)(scripts.join('\n'),{filename:'SkylightPreview.js'});
const template=fs.readFileSync(path.join(__dirname,'preview.html'),'utf8');
const output=template.replace('/* SOURCE */',()=>scripts.join('\n').replace(/<\/script/gi,'<\\/script'));
if (/wss:\/\/|\/api\/v1\/command|CREATE TABLE|fetch\(/i.test(output)) throw Error('Preview isolation violation');
fs.writeFileSync(path.join(root,'Preview.html'),output);
console.log('Preview.html generated from local builders. No devices connected.');
