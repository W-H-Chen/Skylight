const { core } = require('./load.cjs');
const { test } = require('node:test');
const a = require('node:assert/strict');
const { endpoint, band, fraction, displayValue, Profile, Settings, loadSettings, hasData } = core('air');
const { parseSample, query, decode, utf8, fromUTF8, joinBytes } = core('codec');
const { prefix, Reader, packet, field, Account, Discovered, Exchange } = core('mqtt');
const { Sources, HttpReply, Cancellation } = core('network');
const id = '123456789abc', nonce = 'offline_1234', time = 1800000000000, address = '10.10.0.7';
const account = new Account('cn', 'test-only', 'mock-only');
const target = new Discovered(id, 'Office', 'json');
const scope = prefix(account.user);
const root = scope + '/daikin/' + id;
const ack = Uint8Array.of(0x20,2,0,0), suback = Uint8Array.of(0x90,3,0,1,0);
const bytes = obj => utf8(JSON.stringify(obj));
const pub = (topic, value, retained = false) => packet(retained?0x31:0x30, joinBytes([field(topic), bytes(value)]));
const body = { identity: { mac: '12:34:56:78:9A:BC' }, sensors: {
  co2:{value:680,valid:true,unit:'ppm'}, temperature:{value:22.65,valid:true,unit:'℃'},
  pm25:{value:0,valid:true,unit:'ug/m3'},pm10:{value:16,valid:true,unit:'μg/m³'},
  humidity:{value:47.1,valid:true,unit:'%RH'},tvoc:{value:95,valid:true,unit:'ppb'}
} };
const reply = { code:'ok', request_id:nonce, data:body };
const ready = () => {
  const x = new Exchange(account.user,nonce,target);
  x.receive(ack,time); x.receive(suback,time);
  return x;
};
test('only canonical private IPv4 endpoints with optional TCP port are accepted', () => {
  for (const addr of ['10.1.2.3', '172.16.0.1', '172.31.255.1', '192.168.2.3:8080']) {
    a.equal(endpoint(' ' + addr + '/ '), 'http://' + addr);
    a.equal(endpoint('https://' + addr), 'https://' + addr);
  }
  for (const bad of ['127.0.0.1','http://user@10.0.0.1','10.0.0.1/a','10.0.0.1?x','10.0.0.1#x',
    '0.0.0.0','010.0.1.2','10.0.0.999','172.15.1.1','172.32.1.1','169.254.169.254','10.1.2.3:0',
    '10.1.2.3:65536','192.168.1.1.evil','host.local','https://example.com','file:///tmp','::1']) {
    a.throws(()=>endpoint(bad), {key:'address'});
  }
});
test('all six channels in dashboard order, units, zero and cold-start invalid flags', () => {
  const s = parseSample(decode(bytes(reply)),'lan',time,nonce);
  a.equal(s.device,id);
  a.deepEqual(s.values,[0,16,680,22.65,47.1,95]);
  const warming = parseSample({sensors:{pm25:{valid:false,value:20},pm10:{valid:true,value:false},
    tvoc:{valid:true,value:0.8,unit:'mg/m³'},humidity:{value:101,valid:true},co2:{value:'95',valid:true}}},'lan',time);
  a.ok(!hasData(warming));
  a.deepEqual(parseSample({sensor_valid:true, co2:655,temperature:-2},'cloud',time).values,[null,null,655,-2,null,null]);
  a.throws(()=>parseSample(reply,'lan',time,'other'),{key:'invalid'});
  a.throws(()=>parseSample({ok:false,data:body},'lan',time),{key:'invalid'});
  a.throws(()=>parseSample({sensors:{other:{}}},'lan',time),{key:'invalid'});
});
test('metric precision, scale and exact band cutoffs match Mac', () => {
  a.equal(displayValue(0,0),'0'); a.equal(displayValue(3,22),'22.0'); a.equal(displayValue(0,null),'—');
  for (const [i,v,expect] of [[0,35,'优'],[0,60,'良'],[0,115,'轻度'],[0,251,'严重'],[1,50,'优'],[1,350,'中度'],
    [2,1000,'舒适'],[2,1501,'建议通风'],[3,18,'偏凉'],[4,40,'偏干'],[4,60,'舒适'],[5,300,'参考内']]) {
    a.equal(band(i,v).zh,expect);
  }
  a.equal(fraction(3,-4),0); a.equal(fraction(5,1100),1);
});
test('only status.get can be sent, JSON and MessagePack round trip, corrupt frames rejected',()=>{
  for(const fmt of ['json','msgpack']) a.deepEqual(JSON.parse(JSON.stringify(decode(query(nonce,fmt)))),
    {request_id:nonce,action:'status.get',params:{}});
  const pack = Uint8Array.from(Buffer.from('81a773656e736f727381a3636f3282a576616c7565cd02bca576616c6964c3','hex'));
  a.equal(parseSample(decode(pack),'lan',time).values[2],700);
  for(const bad of [pack.slice(0,-1),joinBytes([pack,ack]),Uint8Array.of(0x81,0xa1,97,0xdd,255,255,255,255),
      bytes([]),new Uint8Array(524289),Uint8Array.of(0x81,0xa1,97,...Array(50).fill(0x91),1)]) {
    a.throws(()=>decode(bad),{key:'invalid'});
  }
  for(const string of ['书房 🌫️ μg/m³','卧室 22.5 ℃','Z'.repeat(9999)]) a.equal(fromUTF8(utf8(string)),string);
  a.throws(()=>fromUTF8(Uint8Array.of(0xe0,0x80,0x80)),{key:'invalid'});
});
test('configuration allowlist drops credentials and rejects invalid restored URLs',()=>{
  const p=Object.assign(new Profile(),{endpoint:endpoint(address),key:'room',password:'discard',mqttToken:'discard'});
  const saved = JSON.stringify(loadSettings(JSON.stringify({...new Settings(), profiles:[p], secret:'discard'})));
  a.ok(!saved.includes('discard'));
  a.throws(()=>loadSettings(saved.replace(address,'example.org')),{key:'address'});
});
test('MQTT fragmented and coalesced payloads, authentication and subscription refusal',()=>{
  const rdr=new Reader(), frame=pub(root+'/result',reply);
  let list=[];
  for(const b of frame) list.push(...rdr.push(Uint8Array.of(b)));
  a.equal(list.length,1); a.equal(rdr.push(joinBytes([frame,frame])).length,2);
  a.throws(()=>new Reader().push(Uint8Array.of(0x30,128,128,128,128)),{key:'invalid'});
  a.throws(()=>new Exchange(account.user,nonce).receive(Uint8Array.of(32,2,0,5),time),{key:'credentials'});
  const x=new Exchange(account.user,nonce);
  x.receive(ack,time);
  a.throws(()=>x.receive(Uint8Array.of(144,3,0,1,128),time),{key:'denied'});
});
test('MQTT discovery filters unrelated models, other accounts and duplicates',()=>{
  a.equal(prefix('ab'),'phicomm/v2/u_6162');
  const x=new Exchange(account.user,nonce);
  const topic=scope+'/discovery/'+id, discovery=pub(topic,{model:'Daikin',name:'书房'},true);
  x.receive(joinBytes([ack,pub(topic,{model:'TC1'}),pub('foreign/discovery/'+id,{model:'Daikin'}),discovery,suback,discovery]),time);
  a.equal(x.finish().found.length,1);a.equal(x.finish().found[0].name,'书房');
});
test('retained, wrong device and mismatched request cannot update live air data',()=>{
  const x=ready();
  for(const p of [pub(root+'/state',body,true),pub(root+'/result',reply,true),
    pub(root+'/result',{...reply,request_id:'old'}),pub(scope+'/daikin/abc123456789/state',body)]) x.receive(p,time);
  a.ok(!x.ready());
  a.throws(()=>x.receive(pub(root+'/state',{...body,identity:{mac:'001122334455'}}),time),{key:'changed'});
  x.receive(pub(root+'/result',reply),time); a.equal(x.finish().sample.values[2],680);
});
test('LAN first, no duplicate cloud sampling, format negotiation and real MQTT exchange with a fake socket',async()=>{
  let opens=0, closes=0, mode=0; const sent=[];
  const io={nonce:()=>nonce, post:async(url,wire,req)=>{
    a.equal(url,'http://'+address+'/api/v1/command');a.equal(decode(req).action,'status.get');
    if(mode===1) throw Error('offline');
    if(mode===2)return new HttpReply(200,bytes({sensor_valid:true,co2:10,device_id:'001122334455'}));
    if(mode===3)return new HttpReply(302,bytes(reply));
    return wire==='json'?new HttpReply(415,new Uint8Array()):new HttpReply(200,bytes(reply));
  }, socket:()=>({start(url,open,data){opens++;a.equal(url,'wss://mqtt.fjrcn.cn/mqtt');open();
    data(ack);data(suback);data(pub(root+'/result',reply));},send(b){sent.push(b[0])},close(){closes++;}})};
  const sources=new Sources(io), p=Object.assign(new Profile(),{device:id,endpoint:address,cloud:true});
  a.equal((await sources.read(p,account,new Cancellation())).source,'lan');a.equal(opens,0);
  mode=1; a.equal((await sources.read(p,account,new Cancellation())).source,'cloud');
  a.deepEqual(sent,[0x10,0x82,0x32]);a.equal(closes,1);
  mode=2; await a.rejects(sources.read(p,undefined,new Cancellation()),{key:'changed'});
  mode=3; await a.rejects(sources.lan(address,new Cancellation()),{key:'redirect'});
});
test('cancelling a cloud query closes its socket, ignores late events and waits for no timer',async()=>{
  let closes=0, late;
  const sources=new Sources({nonce:()=>nonce,socket:()=>({start(url,open,data){late=data;},close(){closes++;}})});
  const token=new Cancellation(); const promise=sources.cloud(account,target,token);
  token.cancel();token.cancel();late(ack);
  await a.rejects(promise,{key:'cancelled'}); a.equal(closes,1);
});
