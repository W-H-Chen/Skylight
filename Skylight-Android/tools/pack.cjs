'use strict';
// The Android UI directly imports the same platform-independent, tested TypeScript as ArkUI.
// Build a static, offline script without eval, remote imports or a runtime npm dependency.
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const root = path.resolve(__dirname, '..');
const shared = path.resolve(root, '../Skylight-HarmonyOS');
const {ts, ets} = require(path.join(shared, 'tests/load.cjs'));
function transpile(source,file) {
  const result=ts.transpileModule(source, {fileName:file+'.ts',reportDiagnostics:true,
    compilerOptions:{target:ts.ScriptTarget.ES2017,module:ts.ModuleKind.CommonJS}});
  if(result.diagnostics.length) throw Error(result.diagnostics.map(d=>d.messageText).join(' '));
  return result.outputText;
}
const src = path.join(root, 'app/src/main');
const assets = path.resolve(process.argv[2] || path.join(root, 'build/assets'));
fs.mkdirSync(assets,{recursive:true});
const read = f => fs.readFileSync(f,'utf8');
const manifest = read(path.join(src,'AndroidManifest.xml'));
const name = read(path.join(src,'res/values/main.xml')).match(/name="app_name"[^>]*>([^<]+)/)[1];
const version = manifest.match(/versionName="([^"]+)"/)[1]+' ('+manifest.match(/versionCode="(\d+)"/)[1]+')';
const bundle = ["(function(){'use strict';","const VERSION="+JSON.stringify(version)+";",
  'const bundled=Object.create(null); function require(id){if(!bundled[id])throw Error("Missing bundled module"); return bundled[id];}'];
for (const id of ['air','history','codec','mqtt','network','demo','controller','presentation']) {
  const file = path.join(ets,'core',id+'.ts');
  let source = read(file);
  // Android uses SQLiteOpenHelper for both background and foreground IO. Keep only the
  // graph model from history.ts. Type-only Archive imports disappear in compilation.
  if (id==='history') {
    if (!source.includes('const schema = [')) throw Error('Review changes to history.ts');
    source=source.slice(0,source.indexOf('const schema = ['));
  }
  bundle.push('(function(exports){\n'+transpile(source,file)+'\n})(bundled["./'+id+'"]={});');
}
for (const file of ['bridge.js','plot.js','dashboard.js','setup.js','main.js']) {
  const source=read(path.join(src,'web',file));
  bundle.push(transpile(source,file));
}
bundle.push('})();');
new vm.Script(bundle.join('\n'),{filename:'air.js'});
fs.writeFileSync(path.join(assets,'air.js'),bundle.join('\n'));
const theme = ['base','dark'].map((dir,index)=>{
  const {color}=JSON.parse(read(path.join(shared,'entry/src/main/resources',dir,'element/color.json')));
  return (index?'html.dark':':root')+'{'+color.map(c=>'--'+c.name+':'+c.value+';').join('')+'}';
});
fs.writeFileSync(path.join(assets,'air.css'),theme.join('\n')+'\n'+read(path.join(src,'web/air.css')));
fs.writeFileSync(path.join(assets,'index.html'),read(path.join(src,'web/index.html')).replaceAll('%BRAND%',name));
