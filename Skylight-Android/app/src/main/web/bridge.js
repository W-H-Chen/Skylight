const Air=require('./air'), H=require('./history'), Texts=require('./presentation');
const {AirController}=require('./controller'), {Sources}=require('./network');
const {AirError, METRICS, band, label, active, displayValue, fraction, stamp}=Air;
const {Scale,Bubble,chartRGB,tangent}=Texts;
const $=id=>document.getElementById(id);
function el(tag,classes='',text='') {
    const node=document.createElement(tag);
    if(classes) node.className=classes;
    if(text!=='') node.textContent=text;
    return node;
}
function clear(node){while(node.firstChild) node.removeChild(node.firstChild);}
function button(text,callback,cls='') {
    const node=el('button',cls,text);
    node.type='button'; node.addEventListener('click',callback);
    return node;
}
function pressed(node,on) { node.setAttribute('aria-pressed',on?'true':'false'); }
function setText(node,text){ if(node.textContent!==text) node.textContent=text; }
const env={en:false,dark:false,visible:false,radius:0,font:1};
const t=(zh,en)=>env.en?en:zh;
const rpc=new Map();
let channel, counter=0;
function send(message) { channel.postMessage(JSON.stringify(message)); }
function request(op,args={},token) {
    return new Promise((resolve,reject)=>{
        if (token) token.check();
        const id=++counter;
        function end(value,err) {
            const entry=rpc.get(id);
            if (!entry) return;
            clearTimeout(entry.timer);
            rpc.delete(id);
            if (token) token.clear();
            if (err) reject(new AirError(err)); else resolve(value);
        }
        const timer=setTimeout(()=>{
            if (token) send({op:'cancel',id});
            end(null,op==='lan'?'timeout':'storage');
        },op==='lan'?19000:30000);
        rpc.set(id,{timer,end});
        if (token) token.watch(()=>{ send({op:'cancel',id});end(null,'cancelled'); });
        send(Object.assign({op,id},args));
    });
}
function unique(length=12) {
    const a=crypto.getRandomValues(new Uint8Array(length/2));
    return Array.from(a,b=>b.toString(16).padStart(2,'0')).join('');
}

class CloudSocket {
    start(url,open,receive,fail) {
        if (url!=='wss://mqtt.fjrcn.cn/mqtt' && url!=='wss://mqtt.fjrcn.com/mqtt') throw new AirError('address');
        const socket=this.socket=new WebSocket(url,'mqtt');
        socket.binaryType='arraybuffer';
        socket.onopen=open;
        socket.onmessage=e=>e.data instanceof ArrayBuffer?receive(new Uint8Array(e.data)):fail();
        socket.onerror=socket.onclose=fail;
    }
    send(bytes) { this.socket.send(bytes); }
    close() {
        const s=this.socket;
        if (!s) return;
        s.onopen=s.onmessage=s.onclose=s.onerror=null;
        s.close();
        this.socket=null;
    }
}
class AndroidSources extends Sources {
    constructor() { super({nonce:()=>unique(),socket:()=>new CloudSocket()}); }
    async lan(address,token) {
        const sample=await request('lan',{endpoint:Air.endpoint(address)},token);
        token.check();
        return Object.assign(new Air.Sample(),sample);
    }
}
const archive={
    async settings() {
        const config=await request('settings');
        return config.profiles?Air.loadSettings(JSON.stringify(config)):new Air.Settings();
    },
    async save(next,remove='') {
        const settings=Air.copySettings(next);
        return Air.loadSettings(JSON.stringify(await request('save',{settings,remove})));
    },
    async record(config,sample) {
        await request('record',{key:config.selected,revision:config.revision,sample:Air.loadSample(JSON.stringify(sample))});
    },
    async latest(key) {
        const data=await request('latest',{key});
        return data.at?Air.loadSample(JSON.stringify(data)):new Air.Sample();
    },
    async trend(key,metric,period,now) {
        const data=await request('trend',{key,metric,period,now});
        const trend=new H.Trend(data.rows.map(r=>new H.Point(...r)),now,period);
        trend.step=data.step;
        return trend;
    }
};
