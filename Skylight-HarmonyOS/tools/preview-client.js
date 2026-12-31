// Loaded only in the generated offline layout preview.
const $ = selector=>document.querySelector(selector);
const main = $('main');
const state = {width:1280, metric:2, period:0, english:false, dark:false, page:'demo'};
const px = x=>typeof x==='number'?x+'px':x;
const inset = v=>typeof v==='object'?['top','right','bottom','left'].map(k=>px(v[k]||0)).join(' '):px(v);
const axis = v=>({Start:'flex-start',Top:'flex-start',Center:'center',Bottom:'flex-end',End:'flex-end'})[v];
const make = tag=>document.createElement(tag);
function toDOM({kind,args:[arg],attrs:a,children}) {
  const tag = ({Button:'button',Text:'span',Image:'img',Canvas:'canvas'})[kind] || 'div';
  const e = tag==='canvas' ? arg.canvas : make(tag);
  e.className = kind;
  if (tag==='img') e.src='AppScope/resources/base/media/skylight.png';
  if (kind==='Text'||kind==='Button'&&typeof arg==='string') e.textContent=arg;
  if (kind==='TextInput') e.textContent=arg.placeholder;
  if (kind==='Button') {
    const enabled = state.page==='demo'||['体验示例','Explore sample data'].includes(arg);
    e.disabled=!enabled||a.enabled===false;
    if (enabled) e.onclick=a.onClick;
  }
  if (a.accessibilityText) e.setAttribute('aria-label',a.accessibilityText);
  const s=e.style;
  for(const key of ['width','height','lineHeight','fontSize','borderRadius','flexShrink']) {
    if (a[key]!==undefined) s[key]=key==='flexShrink'?a[key]:px(a[key]);
  }
  if (a.fontColor) s.color=a.fontColor;
  if (a.fontWeight) s.fontWeight=a.fontWeight==='Medium'?500:700;
  if (a.backgroundColor||a.fill||a.color) s.backgroundColor=a.backgroundColor||a.fill||a.color;
  if (a.clip) s.overflow='hidden';
  if (a.opacity!==undefined) s.opacity=a.opacity;
  if (a.hitTestBehavior==='None') s.pointerEvents='none';
  if (a.textShadow) {
    s.textShadow='0 0 '+px(a.textShadow.radius)+' '+a.textShadow.color;
    e.classList.add('advisory-glow');
  }
  if (a.scale && a.border) {
    e.classList.add('advisory-ring');
    s.setProperty('--expansion', 1+8/(12+arg.length*(state.english?6:11)));
  }
  if (a.border) s.border=px(a.border.width)+' solid '+a.border.color;
  if (a.padding!==undefined) s.padding=inset(a.padding);
  if (a.margin) s.margin=inset(a.margin);
  if (a.layoutWeight) s.flex=a.layoutWeight+' 1 0';
  if (a.constraintSize) for(const [k,v] of Object.entries(a.constraintSize)) s[k]=px(v);
  if (a.alignItems) s.alignItems=axis(a.alignItems);
  if (a.justifyContent) s.justifyContent=axis(a.justifyContent);
  if (a.textAlign) s.textAlign=a.textAlign==='End'?'right':'center';
  if (a.maxLines===1) Object.assign(s,{overflow:'hidden',whiteSpace:'nowrap',textOverflow:'ellipsis'});
  if (a.position) Object.assign(s,{position:'absolute',top:px(a.position.y),left:px(a.position.x),marginLeft:px(a.translate?.x||0)});
  if (a.minFontSize) e.dataset.min=a.minFontSize;
  if (arg?.space) s.gap=px(arg.space);
  for (const child of children) e.append(toDOM(child));
  return e;
}
function canvasContext() {
  const canvas=make('canvas'), ctx=canvas.getContext('2d');
  Object.defineProperties(ctx,{width:{get:()=>canvas.clientWidth},height:{get:()=>canvas.clientHeight}});
  return ctx;
}
const controller={
  focus(metric,period){state.metric=metric;state.period=period;draw();},
  home(){changePage('setup');},
  demo(elevated=false){state.elevated=elevated;state.metric=2;changePage('demo');}
};
function changePage(mode){state.page=mode;draw();}
function draw() {
  main.style.width=state.width?px(state.width):'100%';
  $('nav b').textContent=state.english?'Skylight Air':'Skylight · 空气';
  const width=main.clientWidth, screen=demo(undefined,state.metric,state.period,state.elevated);
  const view=create({...state,overrides,canvas:canvasContext});
  main.style.backgroundColor=view.colors.page;
  main.style.color=view.colors.note;
  document.body.style.backgroundColor=state.dark?'#070f13':'#e3ebed';
  $('footer').style.color=view.colors.note;
  for(const item of document.querySelectorAll('#sizes button')) item.classList.toggle('active',Number(item.dataset.w)===state.width);
  $('#page').textContent=state.page==='setup'?'空气':'设置';
  $('#cards').textContent=state.page==='card'?'空气':'卡片';
  $('#theme').textContent=state.dark?'浅色':'深色';
  $('#lang').textContent=state.english?'中文':'EN';
  if(state.page==='card') {
    const tray=make('aside');
    for(const wide of [false,true]) {
      const props=core('card').cardData(state.english?'Living room':'客厅',screen.sample,true,false);
      view.render('widget/AirCard',{...props,wide});
      const card=toDOM(view.root.children.at(-1));
      card.style.width=wide?'328px':'156px';card.style.maxWidth='100%';card.style.height='156px';
      tray.append(card);
    }
    main.replaceChildren(tray);
  } else {
    screen.mode=state.page;
    const height=state.width===0?window.innerHeight:(state.width===1280?840:state.width===844?390:state.width===390?844:1200);
    view.render('pages/Index',{screen,versionLabel:previewVersion,windowWidth:width,windowHeight:height,controller});
    main.replaceChildren(toDOM(view.root.children[0]));
  }
  for(const node of main.querySelectorAll('[data-min]')) {
    let size=parseFloat(node.style.fontSize);
    while (size>+node.dataset.min && node.scrollWidth>node.clientWidth+1) node.style.fontSize=px(--size);
  }
  const chart=view.instances.find(c=>c.ctx);
  if(chart) {
    const factor=Math.max(1,window.devicePixelRatio);
    for(const ctx of [chart.ctx,chart.front]){
      ctx.canvas.width=Math.round(ctx.width*factor);
      ctx.canvas.height=Math.round(ctx.height*factor);
      ctx.scale(factor,factor);
    }
    chart.overlayReady=true; chart.ready=true; chart.paint();
    const canvas=chart.ctx.canvas;
    const pick=e=>chart.pick(e.clientX-canvas.getBoundingClientRect().left);
    canvas.onpointerdown=e=>{canvas.setPointerCapture(e.pointerId);pick(e);};
    canvas.onpointermove=pick;
    canvas.onpointerup=e=>{if(e.pointerType!=='mouse')chart.linger();};
    canvas.onpointercancel=()=>chart.dismiss();
    canvas.onpointerleave=e=>{if(e.pointerType==='mouse'&&!canvas.hasPointerCapture(e.pointerId))chart.dismiss();};
  }
}
$('#page').onclick=()=>changePage(state.page==='setup'?'demo':'setup');
$('#cards').onclick=()=>changePage(state.page==='card'?'demo':'card');
$('#theme').onclick=()=>{state.dark=!state.dark;draw();};
$('#lang').onclick=()=>{state.english=!state.english;draw();};
$('#sizes').onclick=e=>{if(e.target.dataset.w!==undefined) {state.width=Number(e.target.dataset.w);draw();}};
window.addEventListener('resize',draw);
draw();
