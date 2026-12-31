package com.skyline.daikinair;

import java.io.*;
import java.nio.charset.StandardCharsets;
import org.json.JSONObject;

/** Offline QA adapter. No Android, account, network or user files. Linked only into tests. */
public final class Host {
    public static void main(String[] args) throws Exception {
        CoreTest.Memory memory=new CoreTest.Memory();
        AirStore db=new AirStore(memory);
        try(BufferedReader reader=new BufferedReader(new InputStreamReader(System.in,StandardCharsets.UTF_8))) {
            for(String line;(line=reader.readLine())!=null;) {
                JSONObject req=new JSONObject(line);
                String op=req.getString("op");
                JSONObject response=new JSONObject().put("id",req.getInt("id"));
                try {
                    Object result;
                    switch (op) {
                        case "settings": result=db.settings(); break;
                        case "latest": result=db.latest(req.getString("key")); break;
                        case "save": result=db.save(req.getJSONObject("settings"),req.optString("remove","")); break;
                        case "trend": result=db.trend(req.getString("key"),req.getInt("metric"),req.getInt("period"),req.getLong("now")); break;
                        case "record": result=db.record(req.getLong("revision"),req.getString("key"),req.getJSONObject("sample")); break;
                        case "lan":
                            String addr=Sensor.endpoint(req.getString("endpoint"));
                            if(addr.endsWith(".99")) throw new AirError("offline");
                            JSONObject obj=new JSONObject().put("sensor_valid",true).put("name","空气传感器")
                                    .put("device_id",addr.endsWith(".21")?"aabbcc000022":"aabbcc000011")
                                    .put("co2",1040).put("temperature",23.6).put("humidity",55.4)
                                    .put("pm25",8).put("pm10",11).put("tvoc",121);
                            result=Sensor.sample(obj,"",System.currentTimeMillis());
                            break;
                        case "cancel": continue;
                        case "plan": case "offline": result=true;break;
                        default: throw new AssertionError(op);
                    }
                    response.put("data",result).put("error","");
                } catch (AirError problem) { response.put("error",problem.code); }
                System.out.println(response.toString());
            }
        } finally { memory.c.close(); }
    }
}
