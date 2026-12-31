// Simulate Android's origin-scoped port and a single MQTT 3.1.1 sensor, offline.
(function(){
    const wire=new MessageChannel();
    window.qa={ops:[],notifications:[],messages:[],network:[],closed:0,sent:0};
    window.qaEnv=extra=>{
        const env=Object.assign({event:'environment',visible:true,en:false,dark:false,font:1,radius:28},extra);
        wire.port1.postMessage(JSON.stringify(env));
    };
    window.fromHost=value=>wire.port1.postMessage(value);
    wire.port1.onmessage=e=>{
        const r=JSON.parse(e.data);
        qa.ops.push(r.op);
        if(r.op==='ready') return qaEnv({});
        if(r.op==='monitor') {qa.notifications.push(r.active);return;}
        if(r.op==='close'){qa.closed++;return;}
        if(!r.id || /"password"|"secret"|"user"/i.test(e.data)) throw Error('Unexpected sensitive data');
        if(r.op==='save') qa.messages.push(r.settings);
        toHost(e.data);
    };
    addEventListener('load',()=>window.postMessage('skylight-air',location.origin,[wire.port2]));
    const text=s=>Array.from(new TextEncoder().encode(s));
    const packet=(head,data)=>{let n=data.length,bytes=[head];do{const a=n%128;n=Math.floor(n/128);bytes.push(a|(n?128:0));}while(n);return new Uint8Array([...bytes,...data]).buffer;};
    const publish=(topic,obj)=>{
        const bytes=text(topic);
        return packet(48,[bytes.length>>8,bytes.length&255,...bytes,...text(JSON.stringify(obj))]);
    };
    window.WebSocket=class MockWebSocket {
        constructor(url,protocol){
            if(!/^wss:\/\/mqtt\.fjrcn\.(cn|com)\/mqtt$/.test(url)||protocol!=='mqtt') throw Error('Unexpected broker');
            qa.network.push(url); setTimeout(()=>{if(this.onopen)this.onopen();},2);
        }
        message(data){setTimeout(()=>{if(this.onmessage)this.onmessage({data});},3);}
        send(bytes){
            const command=bytes[0];
            if(command===16){this.message(packet(32,[0,0]));return;}
            if(command===130){
                this.message(packet(144,[0,1,0]));
                const topic=new TextDecoder().decode(bytes).match(/phicomm[^\x00]+/)[0];
                this.base=topic.slice(0,-1);
                if(topic.endsWith('/+')) this.message(publish(this.base+'aabbcc000011',
                    {model:'DAIKIN offline fixture',name:'书房',device_id:'aabbcc000011'}));
                return;
            }
            if(command===50){
                const query=JSON.parse(new TextDecoder().decode(bytes).split('{').slice(1).join('{').replace(/^/,'{'));
                this.message(publish(this.base+'result',{request_id:query.request_id,code:'ok',data:{
                    device_id:'aabbcc000011',sensor_valid:true,co2:1510,pm25:7,pm10:10,temperature:23,humidity:56,tvoc:110
                }}));return;
            }
            throw Error('Unknown packet');
        }
        close(){qa.sent++;}
    };
})();
