// Local, test-only protocol for the ArkUI subset used by Skylight. Executes the actual page
// builders with fake system kits. Not a native ArkTS compiler, reactive runtime or pixel renderer.
const fs = require('node:fs');
const path = require('node:path');
const { ts, ets, transpile, core } = require('./load.cjs');

const compiled = new Map();
function normalize(source) {
  const text = source
    .replace(/@(?:Entry|Component|Prop|State|StorageProp|LocalStorageProp|Watch|Builder)\b(?:\([^)\n]*\))?\s*/g, '')
    .replace(/^(?:export )?struct (\w+) \{/gm, 'export class $1 {');
  // For this project's builders, only these components have declarative child blocks.
  // Use the TypeScript lexer for brace boundaries so strings and nested arrow bodies work.
  const scanner = ts.createScanner(ts.ScriptTarget.ES2020, true, ts.LanguageVariant.Standard, text);
  const stack = [], edits = [];
  for (let token; (token = scanner.scan()) !== ts.SyntaxKind.EndOfFileToken;) {
    const start = scanner.getTokenPos();
    if (token === ts.SyntaxKind.OpenBraceToken) {
      const line = text.slice(text.lastIndexOf('\n', start - 1) + 1, start);
      const parent = /^\s*(Row|Column|Stack|Scroll|Flex|Button)\(.*\)\s*$/.test(line);
      stack.push(parent);
      if (parent) edits.push([start, '.children(() => ']);
    }
    if (token === ts.SyntaxKind.CloseBraceToken && stack.pop()) edits.push([start + 1, ')']);
  }
  return edits.reverse().reduce((s,[pos,insert])=>s.slice(0,pos)+insert+s.slice(pos),text);
}

const element = (dir, key) => Object.fromEntries(JSON.parse(fs.readFileSync(
  path.join(ets, '../resources', dir, 'element', key+'.json'), 'utf8'))[key].map(r=>[r.name, r.value]));
function flatten(node) { return [node, ...node.children.flatMap(flatten)]; }
function compile(id,names) {
  if (!compiled.has(id)) {
    const source = fs.readFileSync(path.join(ets,id+'.ets'),'utf8');
    const code = transpile(normalize(source),id);
    compiled.set(id,new Function('exports','require',...names,code));
  }
  return compiled.get(id);
}
function create({ dark=false, english=false, kits={}, overrides={}, storage=new Map(), canvas=class {} }={}) {
  const colors = element(dark?'dark':'base', 'color'), strings = element(english?'en_US':'base','string');
  const classes = new Map(), actions = [], instances = [];
  const root = {kind:'root', args:[], attrs:{}, children:[]};
  let parent = root;
  const globals = {
    $r(key) {
      const [,kind,id] = key.split('.');
      if (kind === 'media' && id === 'skylight') return id;
      const value = (kind === 'string' ? strings : colors)[id];
      if (value === undefined) throw Error('Unresolved ' + key);
      return value;
    },
    ForEach: (items, builder, key) => {
      if (key && new Set(items.map(key)).size !== items.length) throw Error('Duplicate ForEach key');
      items.forEach(builder);
    },
    AppStorage: {setOrCreate: (key,value)=>storage.set(key,value)},
    LocalStorage: class {}, Scroller: class { scrollTo() {} },
    postCardAction: (_,action)=>actions.push(action),
    CanvasRenderingContext2D:canvas, RenderingContextSettings:class {}
  };
  for (const type of ('ImageFit FontWeight HorizontalAlign VerticalAlign FlexAlign Alignment TextOverflow ' +
    'ScrollDirection TextAlign BarState ButtonType FlexWrap ToggleType InputType CopyOptions TouchType MouseAction HitTestMode SafeAreaType SafeAreaEdge Curve PlayMode').split(' ')) {
    globals[type] = new Proxy({}, { get: (_, key) => String(key) });
  }
  for (const kind of ('Row Column Scroll Stack Button Text TextInput Image Canvas Toggle '+
    'Divider Flex LoadingProgress Circle Blank').split(' ')) {
    globals[kind] = (...args)=>{
      const node = {kind,args,children:[],attrs:{}};
      parent.children.push(node);
      const chain = new Proxy({}, {get(_,name) {
        return (value,...extra)=>{
          if (name === 'children') {
            const saved = parent;
            parent = node;
            try { value(); } finally { parent = saved; }
          } else if(name==='onVisibleAreaChange') {
            node.attrs.thresholds=value;node.attrs[name]=extra[0];
          } else node.attrs[name]=value;
          return chain;
        };
      }});
      return chain;
    };
  }

  function load(id) {
    if (Object.hasOwn(overrides,id)) return overrides[id];
    if (classes.has(id)) return classes.get(id);
    if (id.startsWith('core/')) return core(id.slice(5));
    if (id.startsWith('@kit.')) return kits[id] || {};
    if (!/^(entryability|components|pages|platform|widget)\/\w+$/.test(id)) throw Error('Unexpected import '+id);
    const exp = {};
    compile(id,Object.keys(globals))(exp,relative=>{
      const name = relative.startsWith('../') ? relative.slice(3) :
        relative.startsWith('./') ? id.split('/')[0]+'/'+relative.slice(2) : relative;
      const exports = load(name);
      if (!name.startsWith('components/')) return exports;
      return Object.fromEntries(Object.keys(exports).map(key=>[key, props=>render(name,props)]));
    },...Object.values(globals));
    classes.set(id,exp);
    return exp;
  }
  function render(id,props={}) {
    const Klass = load(id)[id.split('/').at(-1)];
    const instance = Object.assign(new Klass(), {dark,english,getUIContext:()=>({vp2px:size=>size})}, props);
    instances.push(instance);
    instance.build();
    return instance;
  }
  return {load,render,root,instances,actions,colors,storage,
    nodes(kind){return flatten(root).filter(n=>!kind||n.kind===kind);},
    labels(){return flatten(root).filter(n=>typeof n.args[0]==='string').map(n=>n.args[0]);}
  };
}
function demo(at=Date.UTC(2026,1,5,10,30),metric=2,period=0,elevated=false) {
  const {Screen}=core('controller');
  const {example, exampleTrend}=core('demo');
  return Object.assign(new Screen(),{mode:'demo',status:'demo',sample:example(at,elevated),metric,period,
    demoElevated:elevated,trend:exampleTrend(metric,period,at,elevated)});
}
module.exports = {create,demo,flatten,compiled,element};
