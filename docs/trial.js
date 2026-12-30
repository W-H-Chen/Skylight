'use strict'
const $ = (s, root = document) => root.querySelector(s)
const $$ = (s, root = document) => Array.from(root.querySelectorAll(s))
const compact = matchMedia('(max-width:760px) and (max-aspect-ratio:6/5), (max-width:519px)')
const touch = matchMedia('(hover:none) and (pointer:coarse)')
const reduced = matchMedia('(prefers-reduced-motion: reduce)')
const stage = $('.stage'), scene = $('.scene'), desktop = $('#desktop')
const panel = $('#panel'), notch = $('#notch'), orb = $('#orb'), promptButton = $('#prompt')
const film = $('#film'), again = $('#again'), hint = $('#hint')
const translations = $$('[data-en]')
translations.forEach(el => el.dataset.zh = el.textContent)
let lang = 'zh', current = 'notch'
const t = (zh, en) => lang === 'en' ? en : zh
const clamp = (x, min, max) => Math.min(Math.max(x, min), max)
const ease = 'cubic-bezier(.21,.8,.24,1)'

function appear(node, frames, duration = 350) {
  if (!reduced.matches) node.animate(frames, {duration, easing:ease})
}
const features = [
  {
    id:'notch', short:['刘海','Notch'], title:['灵动刘海','Dynamic notch'],
    tap:['轻点刘海看 AI 额度。上下滑动查看任务，右滑切到空气。','Tap the notch for AI quota. Scroll through tasks or swipe right for air quality.'],
    body:['悬停看 AI 额度。双指上下滚动查看任务，右滑切到空气，左滑返回。','Hover to see AI quota. Scroll through tasks. Swipe right for air quality and left to return.']
  },
  {
    id:'orb', short:['水晶球','Orb'], title:['水晶悬浮球','Crystal orb'],
    body:['拖动小球换位置。轻点展开，上下滚动看任务，左右滑动切页。','Drag to move the orb. Tap to open, scroll through tasks and swipe to switch pages.']
  },
  {
    id:'awake', short:['常醒','Awake'], title:['常醒','Awake'],
    body:['开启「合盖不休眠」，合上 MacBook 也能继续编译。','Turn on Closed-Lid Awake to keep a task running with your MacBook closed.'],
    note:['首次开启需要管理员授权。','Requires one-time administrator approval.']
  },
  {
    id:'air', short:['空气','Air'], title:['空气监测','Air quality'],
    body:['接入大金传感器，查看六项室内读数。点开 PM2.5，回看过去 24 小时的变化。','Connect a Daikin sensor to see six readings. Open PM2.5 to see the last 24 hours.']
  },
  {
    id:'traffic', short:['流量','Traffic'], title:['流量监控','Network traffic'],
    body:['看一眼上传和下载速度，再看看哪个应用正在占用带宽。','Check upload and download speeds and see which apps are using your connection.']
  }
]
const interactive = () => current === 'notch' || current === 'orb'
const wifi = '<svg viewBox="0 0 24 18"><path d="M0 5Q12 -4 24 5L21 8Q12 1 3 8ZM5 10Q12 4 19 10L16 13Q12 9 8 13ZM9 14Q12 11 15 14L12 18Z"/></svg>'
const battery = '<svg viewBox="0 0 31 16"><rect x="1" y="1" width="26" height="14" rx="4" opacity=".8" fill="none" stroke="currentColor" stroke-width="1.4"/><rect x="3" y="3" width="21" height="10" rx="2"/><path d="M29 5q4 3 0 6Z"/></svg>'
// Same six Bézier folds as SkylightMenuBarGlyph in DisplayOptions.swift.
const ribbon = 'M-4.9 -1.4C-3.2 -3.1 -4.2 -9 0 -9C1.9 -9 3.3 -7.8 3.5 -6C2.3 -7.9 .4 -7.6 -1.1 -5.1C-2.2 -3.3 -3.3 -1.7 -4.9 -1.4Z'
const swirl = '<svg viewBox="-9 -9 18 18">'+Array.from({length:6},(_,i)=>'<path transform="rotate('+i*60+')" d="'+ribbon+'"/>').join('')+'</svg>'
function menu() {
  return '<strong>Skylight</strong><span class="menus">'+t('文件　 编辑　 显示','File　 Edit　 View')+'</span><div class="meter">'+swirl+
    '<span>23.6°<br>52%</span></div>'+wifi+battery+'<span class="extras">9:41</span>'
}
function account(name,color,a,b) {
  const ring = (n,label) => '<i class="ring" style="--tone:'+color+';--value:'+n+'%"></i><b><span class="muted">'+label+'</span>'+n+'%</b>'
  const glyph = name==='Codex' ? '<svg viewBox="0 0 20 20"><path fill="none" stroke="#121215" stroke-linecap="round" stroke-linejoin="round" stroke-width="2.2" d="M3 4l6 6-6 6m7 0h7"/></svg>' :
    '<svg viewBox="0 0 20 20"><path fill="#2474ed" d="M0 18L7 4Q10 -1 13 4L20 18Q12 7 10 8Q7 8 0 18Z"/><path fill="#ff7445" d="M12 7L20 18L14 6Z"/></svg>'
  return '<div class="account"><strong><i class="provider">'+glyph+'</i>'+name+'</strong><div class="quota">'+ring(a,'5h')+ring(b,t('每周','Week'))+'</div></div>'
}
// All values in the preview are examples. The introduction shows just the
// two active tasks. The playground also includes sleeping and completed ones.
const activities = [
  {state:'running', title:['检查构建结果','Check the build'], time:'0:52',
    caption:['正在核对测试报告。','Reviewing the test results.']},
  {state:'persistent', title:['为菜单栏添加深色模式','Add dark mode'], time:'2:49',
    caption:['正在预览中英文布局。','Previewing both languages.']},
  {state:'sleeping', title:['跟进自动化测试','Follow up on tests'], time:'4:00',
    caption:['09:45 唤醒','Wakes at 09:45']},
  {state:'sleeping', title:['检查下一轮同步','Check the next sync'], time:'19:00',
    caption:['10:00 唤醒','Wakes at 10:00']},
  {state:'completed', title:['更新双语使用指南','Update the bilingual guide'], time:'09:36'},
  {state:'completed', title:['修复图标对齐问题','Align the menu bar icon'], time:'09:28'}
]
const statuses = {
  running:['运行中','Running'], persistent:['持续模式','Persistent'],
  sleeping:['休眠中','Sleeping'], completed:['已完成','Completed']
}
const indicators = {
  running:'<i class="running" aria-hidden="true"></i>',
  persistent:'<svg class="loop" viewBox="0 0 22 14" aria-hidden="true"><path pathLength="100" d="M11 7C8.6 3.5 7.2 2.7 5.4 2.7a4.3 4.3 0 0 0 0 8.6c4.3 0 6.4-8.6 11.2-8.6a4.3 4.3 0 0 1 0 8.6C14.6 11.3 13 10.1 11 7Z"/></svg>',
  sleeping:'<svg viewBox="0 0 22 18" aria-hidden="true"><path fill="currentColor" d="M8 1a7.9 7.9 0 1 0 9 12A8.6 8.6 0 0 1 8 1Z"/><path d="M12 4h3l-3 4h3m1.6-7h3l-3 4h3" stroke="currentColor" stroke-width="1.35" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>',
  completed:'<svg viewBox="0 0 20 18" aria-hidden="true"><circle cx="10" cy="9" r="8" fill="currentColor"/><path fill="none" stroke="#022d28" stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="m6 9 2.6 2.7L14 6"/></svg>'
}
function task({state,title,caption,time}, hero) {
  const text=caption?t(...caption):t('未查看','Unread')
  const status=hero?'':'<span class="status">'+t(...statuses[state])+'</span> · '
  const stamp=state==='sleeping'?t('还剩 ','In ')+time:time
  return '<div class="task" data-status="'+state+'">'+indicators[state]+
    '<div><b>'+t(...title)+'</b><span class="muted">'+status+text+'</span></div><time>'+stamp+'</time></div>'
}
function taskCount(count) {
  return count+t(' 个任务',' tasks')
}
function airLabel() {
  return '<svg viewBox="0 0 20 16"><path d="M1 5h10a2 2 0 1 0-2-2M5 8h12a2 2 0 1 0-2-2M1 11h9a2 2 0 1 1-2 2" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>'+t('空气','Air')+' ›'
}
function airView() {
  const readings=[['PM2.5',5,'μg/m³'],['PM10',12,'μg/m³'],['CO₂',1280,'ppm'],[t('温度','Temp'),23.6,'°C'],[t('湿度','Humidity'),52.3,'%'],['TVOC',126,'ppb']]
  return '<div class="room"><div class="device"><b>DAIKIN · '+t('书房','Study')+'</b><span class="muted"><span class="lan">'+t('局域网','Local')+'</span>　09:41</span></div><div class="readings">'+
    readings.map(([k,v,u])=>'<div'+(k==='CO₂'?' class="elevated"':'')+'><span class="muted">'+k+'</span><b>'+v+'</b> '+u+'</div>').join('')+'</div></div>'
}
function quotaView(hero=false) {
  const accounts='<div class="accounts">'+account('Codex','#23c9a3',84,38)+account('Antigravity','#26adff',59,21)+'</div>'
  const rows=(hero?activities.slice(0,2):activities).map(item=>task(item,hero)).join('')
  if(hero)return accounts+'<div class="tasks">'+rows+'</div>'
  return accounts+'<div class="activity"><div class="tasks" role="region" tabindex="0" aria-label="'+
    t('AI 活动，上下滚动查看更多','AI activity. Scroll vertically for more tasks.')+'">'+rows+'</div><span class="track" aria-hidden="true"></span></div>'
}
function overview(air) {
  const title=air?t('常醒','Awake'):taskCount(2)
  const label=air?'‹ AI · 2':airLabel()
  return '<div class="card-header"><span>'+title+'</span><span class="switch'+(air?' back':'')+'">'+label+'</span></div>'+
    (air?airView():quotaView(true))
}

function ensureVisible(){
  const bounds=desktop.getBoundingClientRect()
  if(bounds.top<$('header').offsetHeight||bounds.bottom>innerHeight+4)$('#features').scrollIntoView({block:'start'})
}
function buildChoices() {
  for (const item of features) {
    const block=document.createElement('div')
    block.className='choice'
    block.innerHTML='<h2><button aria-controls="about-'+item.id+'"><span class="full-name"></span></button></h2><div id="about-'+item.id+'"><p></p><small></small></div>'
    const button=$('button',block)
    button.dataset.feature=item.id
    button.onclick=()=>{
      if(current!==item.id) select(item.id)
      ensureVisible()
    }
    $('.choices').append(block)
  }
}
function labelChoices() {
  const blocks=$$('.choice')
  const before=blocks.map(el=>el.getBoundingClientRect().top)
  const switching=!!$('.choice.active')&&!reduced.matches
  blocks.forEach((block,i)=>{
    const item=features[i], active=current===item.id
    const button=$('button',block)
    $('.full-name',button).textContent=t(...item.title)
    button.dataset.short=t(...item.short)
    button.setAttribute('aria-label',t(...item.title))
    button.setAttribute('aria-expanded',active)
    button.setAttribute('aria-disabled',active)
    block.classList.toggle('active',active)
    const description=$('#about-'+item.id)
    description.hidden=!active
    if(!active)return
    $('p',block).textContent=t(...(touch.matches&&item.tap?item.tap:item.body))
    description.append($('.under'))
    const note=$('small',block)
    note.classList.toggle('try',interactive())
    note.hidden=!interactive()&&!item.note
    if(interactive()){
      const toggle=document.createElement('button')
      toggle.setAttribute('aria-controls','panel')
      toggle.onclick=()=>{expand(!open);ensureVisible()}
      note.replaceChildren(toggle,document.createTextNode(t('示例数据','Sample data')))
    }else note.textContent=item.note?t(...item.note):''
    if(switching)appear(description,[{opacity:.3,transform:'translateY(5px)'},{opacity:1,transform:'none'}],260)
  })
  if(switching&&!compact.matches)blocks.forEach((block,i)=>{
    const dy=before[i]-block.getBoundingClientRect().top
    if(Math.abs(dy)>1)appear(block,[{transform:'translateY('+dy+'px)'},{transform:'none'}],260)
  })
}
function buildKeys() {
  const rows=['esc · · · · · · · · · · · · ◉','~ 1 2 3 4 5 6 7 8 9 0 - = ⌫','⇥ Q W E R T Y U I O P [ ] |','⇪ A S D F G H J K L ; ’ ↵','⇧ Z X C V B N M , . / ⇧','◎ ⌃ ⌥ ⌘ _ ⌘ ⌥ ◀ ▲ ▶']
  $('.keys').innerHTML=rows.map((row,r)=>{
    const letters=row.split(' ')
    return '<div>'+letters.map((k,i)=>{
      const f = r===4&&(i===0||i===letters.length-1)?2.25:
        r===3&&(i===0||i===letters.length-1)?1.7:r===2&&i===0||r===1&&i===13?1.52:0
      return '<i'+(f?' style="flex:'+f+'"':'')+'>'+(k==='_'?'':k)+'</i>'
    }).join('')+'</div>'
  }).join('')
}


// The live interaction is confined to the two playgrounds. Pointer coordinates
// are measured on the projected display, not the surrounding laptop bezel.
let open=false, airPage=false, drag=null, swipe=null, moved=false, suppressClick=false
let leaveTimer
const surface=$('#trial')

function positionOrb() {
  if(current!=='orb')return
  const w=desktop.clientWidth,h=desktop.clientHeight
  let x=orb.offsetLeft,y=orb.offsetTop
  const side=orb.offsetWidth, gap=6
  if(!w||!h||surface.hidden)return
  // The left menu floats above the computer. Keep the grab handle and the
  // panel inside the part of the desktop that is actually reachable.
  const menu=$('.choices').getBoundingClientRect(), desk=desktop.getBoundingClientRect()
  const margin=compact.matches?3:Math.max(3,(menu.right-desk.left)*w/desk.width+10)
  const fit=(value,limit,min=3)=>clamp(value,min,limit-3)
  x=fit(x,w-side,margin);y=fit(y,h-side)
  if(open){
    const pw=panel.offsetWidth,ph=panel.offsetHeight
    let px=x+(side-pw)/2, py=y+side+gap
    if(y>=ph+gap && y+side/2>h/2)py=y-gap-ph
    else if(py+ph>h-3){
      if(Math.max(x-margin,w-x-side)>=pw+gap){
        px=x-margin>=pw+gap?x-gap-pw:x+side+gap
        py=y+(side-ph)/2
      }else{
        // On a small screen reserve a clear strip for the handle on release.
        const upper=y+side/2<h/2
        if(!drag)y=upper?Math.max(3,h-ph-side-gap-4):Math.min(h-side-3,ph+gap+4)
        py=upper?h-ph-3:3
      }
    }
    panel.style.left=fit(px,w-pw,margin)+'px'
    panel.style.top=fit(py,h-ph)+'px'
  }
  orb.style.left=x/w*100+'%'
  orb.style.top=y/h*100+'%'
}
// Keep both pages mounted, with one stable hit area. A two-finger gesture
// can then reverse over the last row without hitting the desktop underneath.
function buildPages() {
  const oldList=$('.tasks',panel)
  const offset=oldList?.scrollTop||0
  panel.innerHTML='<div class="card-header"><span></span><button class="switch" id="flip"></button></div>'+
    '<div class="pages"><div class="ai-page">'+quotaView()+'</div>'+airView()+'</div>'
  panel.lang=lang
  const list=$('.tasks',panel)
  list.scrollTop=offset
  list.addEventListener('scroll',updateTrack,{passive:true})
  $('#flip',panel).onclick=()=>switchPage(!airPage)
  updateTrack()
}
function updateTrack(){
  const list=$('.tasks',panel)
  if(!list?.clientHeight)return
  const progress=list.scrollTop/Math.max(1,list.scrollHeight-list.clientHeight)
  const track=$('.track',panel)
  const visible=list.clientHeight/list.scrollHeight
  track.style.setProperty('--thumb',100*visible+'%')
  track.style.setProperty('--offset',100*(1-visible)*clamp(progress,0,1)+'%')
  list.classList.toggle('past-start',progress>.01)
  list.classList.toggle('has-more',progress<.99)
}
function showPage() {
  const ai=$('.ai-page',panel),room=$('.room',panel),flip=$('#flip',panel)
  if(airPage&&ai.contains(document.activeElement))flip.focus({preventScroll:true})
  panel.classList.toggle('show-air',airPage)
  ai.inert=airPage
  room.inert=!airPage
  $('.card-header>span',panel).textContent=airPage?t('常醒','Awake'):taskCount(activities.length)
  flip.classList.toggle('back',airPage)
  flip.innerHTML=airPage?'‹ AI · '+activities.length:airLabel()
  flip.setAttribute('aria-label',airPage?t('返回 AI 任务','Back to AI tasks'):t('查看空气质量','Show air quality'))
  hint.textContent=airPage?t('左滑返回 AI 任务','Swipe left for AI tasks'):
    t('上下滚动查看任务，右滑或轻点「空气」切页','Scroll through tasks. Swipe right or tap Air.')
}
function refreshTrial() {
  const floating=current==='orb'
  const toggle=$('.active .try button')
  toggle.setAttribute('aria-expanded',open)
  toggle.textContent=open?t('收起面板','Collapse'):t('动手试试','Try it')
  notch.hidden=floating
  orb.hidden=!floating
  notch.setAttribute('aria-label',t('展开刘海','Open notch'))
  orb.setAttribute('aria-label',t('水晶悬浮球','Crystal orb'))
  notch.setAttribute('aria-expanded',open&&!floating)
  orb.setAttribute('aria-expanded',open&&floating)
  panel.setAttribute('aria-labelledby',floating?'orb':'notch')
  panel.hidden=!open
  promptButton.hidden=open||floating&&moved
  promptButton.textContent=floating?t('点一下水晶球','Tap the orb'):
    touch.matches?t('轻点刘海或这里','Tap here or the notch'):t('移到刘海或点这里','Hover or tap here')
  panel.classList.toggle('floating',floating)
  if(!floating){panel.style.left='';panel.style.top=''}
  if(!open){
    panel.replaceChildren()
    hint.textContent=floating?t('拖动小球换位置，轻点展开','Drag the orb or tap to expand'):
      t('悬停或轻点屏幕顶部的刘海','Hover over or tap the notch')
    return
  }
  if(!panel.firstElementChild||panel.lang!==lang)buildPages()
  showPage()
  positionOrb()
}
function expand(show) {
  clearTimeout(leaveTimer)
  if(!interactive()||open===show)return
  const focused=panel.contains(document.activeElement)||document.activeElement===promptButton
  open=show;airPage=false;swipe=null;resetWheel()
  refreshTrial()
  if(open){
    appear(panel,[{transform:current==='orb'?'scale(.8)':'scale(.53,.18)',opacity:.1},{transform:'none',opacity:1}])
    if(focused)$('#flip').focus({preventScroll:true})
  }else if(focused)(current==='orb'?orb:notch).focus({preventScroll:true})
}
function switchPage(air,fromWheel=false) {
  if(!interactive()||!open||air===airPage)return
  if(!fromWheel)resetWheel()
  airPage=air
  showPage()
  const page=$(air?'.room':'.ai-page',panel)
  page.getAnimations().forEach(a=>a.cancel())
  appear(page,[{opacity:.22,transform:'translateX('+(air?'-':'')+'12%)'},{opacity:1,transform:'none'}],275)
}
promptButton.onclick=()=>expand(true)
notch.onclick=()=>expand(true)
notch.onpointerenter=e=>{if(e.pointerType==='mouse')expand(true)}
panel.onpointerenter=()=>clearTimeout(leaveTimer)
panel.onpointerleave=e=>{
  if(current==='notch'&&e.pointerType==='mouse'&&!swipe)
    leaveTimer=setTimeout(()=>expand(false),240)
}
surface.onclick=e=>{if(e.target===surface)expand(false)}
surface.onkeydown=e=>{
  if(e.key==='Escape')expand(false)
  if(!open)return
  if(e.key==='ArrowLeft'||e.key==='ArrowRight'){
    e.preventDefault()
    switchPage(e.key==='ArrowRight')
  }else if(!airPage&&['ArrowUp','ArrowDown','Home','End'].includes(e.key)){
    e.preventDefault()
    const list=$('.tasks',panel)
    if(e.key==='Home')list.scrollTop=0
    else if(e.key==='End')list.scrollTop=list.scrollHeight
    else list.scrollTop+=(e.key==='ArrowDown'?1:-1)*$('.task',list).getBoundingClientRect().height
  }
}
// The browser scrolls the list on touchscreens. Mouse users can also drag it.
panel.onpointerdown=e=>{
  if(!e.isPrimary||e.button!==0||e.target.closest('button'))return
  const list=e.target.closest('.tasks')
  swipe={id:e.pointerId,x:e.clientX,y:e.clientY,vertical:false,
    list:e.pointerType==='mouse'?list:null,top:list?.scrollTop}
  panel.setPointerCapture(e.pointerId)
}
panel.onpointermove=e=>{
  if(!swipe?.list||swipe.id!==e.pointerId)return
  const dy=e.clientY-swipe.y
  if(Math.abs(dy)>Math.max(5,Math.abs(e.clientX-swipe.x)))swipe.vertical=true
  if(swipe.vertical)swipe.list.scrollTop=swipe.top-dy
}
panel.onpointercancel=panel.onlostpointercapture=e=>{if(swipe?.id===e.pointerId)swipe=null}
panel.onpointerup=e=>{
  if(swipe?.id!==e.pointerId)return
  const {x,y,vertical}=swipe
  swipe=null
  const dx=e.clientX-x,dy=e.clientY-y
  if(!vertical&&Math.abs(dx)>Math.max(22,Math.abs(dy)*1.15))switchPage(dx>0)
}

// Trackpads report a stream of small, often diagonal deltas. Accumulate
// movement before choosing an axis, then ignore the tail of a completed
// swipe. A deliberate reverse gesture can start without waiting for a timer.
let wheel
function resetWheel(){
  wheel={last:-Infinity,x:0,y:0,axis:'',turn:0,sent:0}
}
panel.addEventListener('wheel',e=>{
  if(!open||e.ctrlKey||e.metaKey)return
  const unit=e.deltaMode===1?16:e.deltaMode===2?panel.clientHeight:1
  const shifted=e.shiftKey&&!e.deltaX
  let dx=(shifted?e.deltaY:e.deltaX)*unit,dy=shifted?0:e.deltaY*unit
  if(!dx&&!dy)return
  if(e.timeStamp-wheel.last>175)resetWheel()
  wheel.last=e.timeStamp

  // A slow turn may arrive as several sub-pixel packets, including while
  // vertical momentum is decaying. Don't require a single large delta.
  if(wheel.axis){
    const horizontal=wheel.axis==='x'
    const across=horizontal?dy:dx,along=horizontal?dx:dy
    if(Math.abs(across)>2.1*Math.abs(along)){
      wheel.turn+=across
      if(Math.abs(wheel.turn)<8){
        e.preventDefault()
        return
      }
      dx=horizontal?0:wheel.turn
      dy=horizontal?wheel.turn:0
      resetWheel()
      wheel.last=e.timeStamp
    }else wheel.turn=0
  }
  if(wheel.sent){
    if(dx*wheel.sent>=0||Math.abs(dx)<=Math.abs(dy)){
      e.preventDefault()
      return
    }
    resetWheel()
    wheel.last=e.timeStamp
  }
  wheel.x+=dx
  wheel.y+=dy
  const x=Math.abs(wheel.x),y=Math.abs(wheel.y)
  if(!wheel.axis){
    // Wait through ambiguous diagonal starts instead of locking on a tie.
    if(x>=6&&x>y*1.18)wheel.axis='x'
    else if(y>=6&&y>x*1.18)wheel.axis='y'
    else if(Math.max(x,y)>=18)wheel.axis=x>y?'x':'y'
  }
  if(wheel.axis==='y'&&airPage)return
  e.preventDefault()
  if(wheel.axis==='y'){
    const list=$('.tasks',panel),target=list.scrollTop+wheel.y
    list.scrollTop=target
    // Carry fractional pixels, but discard any distance beyond a boundary.
    wheel.y=Math.abs(target-list.scrollTop)<1?target-list.scrollTop:0
  }else if(wheel.axis==='x'&&x>=22){
    wheel.sent=Math.sign(wheel.x)
    switchPage(wheel.sent<0,true)
  }
},{passive:false,capture:true})
orb.onpointerdown=e=>{
  if(!e.isPrimary||e.button!==0)return
  drag=[e.clientX,e.clientY,orb.offsetLeft,orb.offsetTop]
  suppressClick=false
  orb.setPointerCapture(e.pointerId)
}
orb.onpointermove=e=>{
  if(!drag||!e.isPrimary)return
  const dx=e.clientX-drag[0],dy=e.clientY-drag[1]
  if(!suppressClick&&Math.hypot(dx,dy)<4)return
  suppressClick=moved=true
  promptButton.hidden=true
  const rect=desktop.getBoundingClientRect()
  orb.style.left=drag[2]+dx*desktop.clientWidth/rect.width+'px'
  orb.style.top=drag[3]+dy*desktop.clientHeight/rect.height+'px'
  positionOrb()
}
orb.onpointerup=orb.onpointercancel=()=>{drag=null;positionOrb()}
orb.onclick=e=>{if(!suppressClick||!e.detail)expand(!open)}
new ResizeObserver(positionOrb).observe(desktop)

new ResizeObserver(updateTrack).observe(panel)

// The original demo GIFs loop. Use the app's own bilingual guide captures
// instead, with one cancellable timeline per selection. No device APIs.
function asset(key){
  return '<img src="guide/'+lang+'-'+key+'.png?v=4" alt="" draggable="false">'
}
// A display-only view in the header and a timed sequence in the demo.
// Both show the same power profile, with the optional lid mode authorized.
function awakeView(enabled = false) {
  const tabs = [t('额度','Quota'),t('常醒','Awake'),t('空气','Air'),t('流量','Traffic')]
  const times = [t('关闭','Off'),'15m','30m','1h','2h','4h','8h',t('自定义','Custom')]
  const clock = enabled?'29:58':'29:59'
  const mode = enabled?t('合盖不休眠','Closed-Lid'):t('防空闲休眠','Idle Awake')
  const icon = path=>'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.9">'+path+'</svg>'
  const tools = icon('<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/><rect x="14" y="14" width="7" height="7" rx="2"/>')+
    icon('<path d="m9 3 .7-1h4.6l.9 2.6 2.4 1.5 2.7-.4 2.1 4.1L20 12l.2 2.1 1.4 1.4-2.1 3.6-2.5-.5-2.2 1.1-.8 2.3h-4l-.8-2.3-2.3-1.1-2.4.5-2.2-3.6 1.5-1.8v-3.4L2 8.7l2.3-3.5 2.1.6L9 4.5Z"/><circle cx="12" cy="12" r="3.4"/>')+
    icon('<path d="M12 2v9M6 5a9 9 0 1 0 12 0"/>')
  const plug = icon('<path fill="currentColor" stroke="none" d="M0 10h5a6 6 0 0 1 6-5h5v14h-5a6 6 0 0 1-6-5H0Z"/><path d="M15 9h7M15 15h7" stroke-width="3.2"/>')
  return '<div class="window awake-window">'+
    '<div class="toolbar"><div class="tabs">'+tabs.map((item,i)=>'<span'+(i===1?' class="current"':'')+'>'+item+'</span>').join('')+'</div>'+tools+'</div>'+
    '<div class="powerline">'+plug+t('常醒','Awake')+' <em>'+mode+'</em><b>'+clock+'</b></div>'+
    '<div class="tabs source"><span class="current">'+t('使用电源供电时','Power Adapter')+'</span><span>'+t('使用电池供电时','Battery')+'</span></div>'+
    '<div class="timer">'+t('定时关闭','Auto-Off Timer')+'<strong>'+clock+'</strong>'+
    '<div class="presets">'+times.map((time,i)=>'<span'+(i===2?' class="chosen"':'')+'>'+time+'</span>').join('')+'</div></div>'+
    '<div class="switch-line'+(enabled?' on':'')+'">'+t('合盖不休眠','Closed-Lid Awake')+' <em>'+t('已授权','Authorized')+'</em><i></i></div></div>'
}
function view(id){
  if(id==='awake')return awakeView()
  if(id==='air')return '<div class="history">'+asset('trend')+'<div class="point">'+asset('trend-point')+'</div></div>'+
    '<div class="window air-window">'+asset('air')+'<div class="focus"></div></div>'
  return '<div class="window traffic-window">'+asset('traffic')+
    '<div class="plot"></div><div class="app-row"></div></div>'
}
let activeRun
function stopFilm(){
  activeRun?.abort()
  film.getAnimations({subtree:true}).forEach(a=>a.cancel())
  clearTimeout(leaveTimer)
}
function timeline(signal){
  const wait=(ms)=>new Promise(resolve=>{
    if(signal.aborted){resolve();return}
    const id=setTimeout(resolve,ms)
    signal.addEventListener('abort',()=>{clearTimeout(id);resolve()},{once:true})
  })
  const play=(selector,frames,duration,delay=0,easing=ease)=>{
    if(signal.aborted)return
    const node=$(selector,film)
    if(reduced.matches){Object.assign(node.style,frames.at(-1));return}
    return node.animate(frames,{duration,delay,fill:'both',easing}).finished.catch(()=>{})
  }
  return {wait,play}
}
async function hinge(closed) {
  scene.classList.toggle('closed',closed)
  // Wait for the real transform transition, including a reversal mid-flight.
  const animations=$('.lid').getAnimations().filter(a=>a.transitionProperty==='transform')
  await Promise.allSettled(animations.map(a=>a.finished))
}
async function awakeDemo(signal){
  const {play,wait}=timeline(signal)
  const tip=$('.switch-line i',film), win=$('.awake-window',film)
  const hit={
    left:100*(win.offsetLeft+tip.offsetLeft+tip.offsetWidth*.41)/desktop.clientWidth+'%',
    top:100*(win.offsetTop+tip.offsetTop+tip.offsetHeight*.55)/desktop.clientHeight+'%'
  }
  await play('.pointer',[
    {opacity:0,left:'31%',top:'49%'},{opacity:1,offset:.2},
    {...hit,opacity:1,offset:.86},{...hit,opacity:1,transform:'scale(.83)'}
  ],1150,480,'ease-in-out')
  if(signal.aborted)return
  $('.switch-line',film).classList.add('on')
  $('.powerline em',film).textContent=t('合盖不休眠','Closed-Lid')
  $('.powerline b',film).textContent=$('.timer strong',film).textContent='29:58'
  hint.textContent=t('合盖不休眠已开启','Closed-Lid Awake is on')
  play('.pointer',[{opacity:1,transform:'scale(.83)'},{opacity:0,transform:'none'}],380,140)
  await wait(reduced.matches?1800:1150)
  if(signal.aborted)return
  stage.dataset.state='closing'
  await hinge(true)
  if(signal.aborted)return
  stage.classList.add('finished')
  const result=$('.result')
  result.innerHTML='<i></i>'+t('合上屏幕，构建仍在继续。','Lid closed. The build continues.')
  appear(result,[{opacity:0,transform:'translateY(10px)'},{opacity:1,transform:'none'}],430)
}
async function airDemo(signal){
  const {play}=timeline(signal)
  const click=compact.matches?{left:'61%',top:'42%'}:{left:'68%',top:'36%'}
  const point=compact.matches?{left:'36%',top:'39%'}:{left:'50%',top:'40%'}
  const pointer=play('.pointer',[
    {opacity:0,left:'78%',top:'15%'},{opacity:1,offset:.1},
    {...click,opacity:1,offset:.34},{...click,opacity:1,transform:'scale(.8)',offset:.39},
    {...click,opacity:1,transform:'none',offset:.5},
    {...point,opacity:1,offset:.79},{...point,opacity:1,offset:.93},
    {...point,opacity:0}
  ],3200,360,'ease-in-out')
  play('.focus',[{opacity:0},{opacity:1}],240,1480)
  play('.history',[{opacity:0,transform:'translateX(18%) scale(.9)'},{opacity:1,transform:'none'}],620,1610)
  await Promise.all([pointer,play('.point',[{opacity:0},{opacity:1}],450,2900)])
}
async function trafficDemo(signal){
  const {play}=timeline(signal)
  play('.plot',[{transform:'scaleX(1)'},{transform:'scaleX(0)'}],1750,460,'ease-in-out')
  const pointer=play('.pointer',[
    {left:'45%',top:'39%',opacity:0},{opacity:1,offset:.15},
    {left:'82%',top:'39%',opacity:1,offset:.48},
    {left:'69%',top:'84%',opacity:1,offset:.8},{left:'69%',top:'84%',opacity:0}
  ],2880,650,'ease-in-out')
  await Promise.all([pointer,play('.app-row',[{opacity:0},{opacity:1}],460,2790)])
}
async function select(id) {
  stopFilm()
  const controller=new AbortController()
  activeRun=controller
  const signal=controller.signal
  current=id; open=airPage=moved=suppressClick=false
  drag=swipe=null;resetWheel()
  orb.removeAttribute('style')
  labelChoices()
  stage.classList.remove('finished')
  $('.result').textContent=''
  again.hidden=interactive()
  hint.textContent=''
  const opening=scene.classList.contains('closed')||$('.lid').getAnimations().length>0
  stage.dataset.state=opening?'opening':'loading'
  surface.hidden=true
  panel.hidden=true
  film.replaceChildren()
  if(opening)await hinge(false)
  if(signal.aborted)return
  stage.classList.toggle('playable',interactive())
  if(interactive()){
    surface.hidden=false
    refreshTrial()
    stage.dataset.state='interactive'
    appear(current==='orb'?orb:promptButton,[{opacity:0},{opacity:1}],350)
    return
  }
  hint.textContent=t('功能演示 · 示例数据','Demo · Sample data')
  film.innerHTML=view(id)+'<i class="pointer"></i>'
  const imgs=$$('img',film)
  film.hidden=imgs.length>0
  try{
    await Promise.all(imgs.map(img=>img.decode()))
  }catch{
    if(!signal.aborted) {
      hint.textContent=t('演示未能加载，请重播。','Could not load demo. Please replay.')
      film.replaceChildren()
      stage.dataset.state='error'
    }
    return
  }
  if(signal.aborted)return
  film.hidden=false
  stage.dataset.state='playing'
  const {play}=timeline(signal)
  play('.window',[{opacity:0,transform:'translateY(-2%) scale(.96)'},{opacity:1,transform:'none'}],420)
  await ({awake:awakeDemo,air:airDemo,traffic:trafficDemo})[current](signal)
  if(!signal.aborted)stage.dataset.state='ended'
}
again.onclick=()=>select(current)
reduced.addEventListener('change',()=>{if(!interactive())select(current);scrollScene()})
function localize(){
  document.documentElement.lang=t('zh-CN','en')
  translations.forEach(el=>el.textContent=el.dataset[lang])
  $$('.bar').forEach(bar=>bar.innerHTML=menu())
  portrait.setAttribute('aria-label',t(
    'Skylight 示例。左侧水晶球显示空气质量，中央刘海显示 AI 任务，右侧菜单栏已开启合盖不休眠。',
    'Skylight preview. Air quality in the orb on the left, AI tasks in the notch, and Closed-Lid Awake in the menu bar on the right.'
  ))
  const hero=$('.hero-card'), air=$('.hero-orb .card')
  hero.innerHTML=overview(false)
  air.innerHTML=overview(true)
  $('.hero-menu').innerHTML=awakeView(true)
  hero.style.visibility=air.style.visibility='visible'
}
$('#lang').onclick=()=>{
  lang=t('en','zh')
  localize()
  if(interactive()){labelChoices();refreshTrial()}
  else select(current)
}

// Only the framing follows the scroll. The opening animation plays once.
const intro=$('#intro'), portrait=$('.portrait'), headline=$('.headline')
let lastPosition=-1
function scrollScene(){
  const distance=intro.offsetHeight-$('.hero').offsetHeight
  const progress=reduced.matches||distance<=0?0:clamp(scrollY/distance,0,1)
  if(progress===lastPosition)return
  lastPosition=progress
  const p=progress*progress*(3-2*progress)
  portrait.style.transform='translate(-50%,'+(-p*(portrait.offsetTop-57))+'px) scale('+(1+.048*p)+')'
  headline.style.opacity=Math.max(0,1-2*p)
  headline.style.visibility=p>=.5?'hidden':'visible'
  headline.style.transform='translateY('+(-p*175)+'px)'
}
addEventListener('scroll',scrollScene,{passive:true})
addEventListener('resize',()=>{lastPosition=-1;scrollScene()})
buildChoices()
buildKeys()
localize()
select(current)
scrollScene()
