package com.skyline.daikinair;

import org.json.JSONArray;
import org.json.JSONObject;
import java.util.HashSet;
import java.util.Set;

/** Explicit persistence schema. A draft, network body, username or password has no slot here. */
final class Settings {
    private static final int MONTH=30*86400;
    private Settings() {}

    static JSONObject clean(JSONObject raw) throws Exception {
        JSONArray items=raw.getJSONArray("profiles");
        if (items.length()>12) throw new AirError("limit");
        Set<String> seen=new HashSet<>();
        JSONArray profiles=new JSONArray();
        for (int i=0;i<items.length();i++) {
            JSONObject item=items.getJSONObject(i);
            String key=item.getString("key");
            if (!key.matches("[a-zA-Z0-9-]{1,64}") || !seen.add(key)) throw AirError.invalid();
            String address=item.optString("endpoint","");
            if (!address.isEmpty()) address=Sensor.endpoint(address);
            String device=Sensor.device(item.opt("device"));
            if (device.isEmpty() && !item.optString("device","").isEmpty()) throw AirError.invalid();
            boolean cloud=!device.isEmpty() && item.optBoolean("cloud");
            String route=item.optString("route","auto");
            if (!route.matches("auto|lan|cloud") || (address.isEmpty() && (!cloud || route.equals("lan"))) ||
                    (!cloud && route.equals("cloud"))) throw AirError.invalid();
            String name=Sensor.name(item.opt("name"));
            profiles.put(new JSONObject().put("key",key).put("name",name.isEmpty()?"DAIKIN":name)
                    .put("endpoint",address).put("device",device).put("route",route)
                    .put("cloud",cloud).put("region","us".equals(item.optString("region"))?"us":"cn")
                    .put("wire","msgpack".equals(item.optString("wire"))?"msgpack":"json"));
        }
        String selected=raw.getString("selected");
        if (!(seen.isEmpty() && selected.isEmpty()) && !seen.contains(selected)) throw AirError.invalid();
        int seconds=raw.getInt("interval"), minutes=raw.getInt("backgroundMinutes");
        if (seconds<1 || seconds>MONTH || minutes<0 || minutes>MONTH/60 || (minutes!=0 && minutes<5)) throw AirError.invalid();
        return new JSONObject().put("profiles",profiles).put("selected",selected)
                .put("enabled",raw.getBoolean("enabled")).put("widgetPoll",raw.optBoolean("widgetPoll"))
                .put("interval",seconds).put("backgroundMinutes",minutes)
                .put("foregroundUnit",unit(raw.optInt("foregroundUnit"),seconds,false))
                .put("backgroundUnit",unit(raw.optInt("backgroundUnit"),minutes*60,true))
                .put("revision",raw.getLong("revision"));
    }

    static int unit(int u,int s,boolean background) {
        return s>0 && (u==60 || u==3600 || u==86400 || (u==1 && !background)) && s%u==0 ? u : 0;
    }
    static JSONObject lookup(JSONObject config,String key) throws Exception {
        JSONArray list=config.optJSONArray("profiles");
        if (list!=null) for (int i=0;i<list.length();i++) {
            JSONObject p=list.getJSONObject(i);
            if (key.equals(p.optString("key"))) return p;
        }
        return null;
    }
    static JSONObject active(JSONObject config) throws Exception {
        return lookup(config,config.optString("selected",""));
    }
    static boolean mayPoll(JSONObject config) throws Exception {
        JSONObject p=active(config);
        return p!=null && config.optBoolean("enabled") &&
                !p.optString("endpoint","").isEmpty() && !"cloud".equals(p.optString("route"));
    }
    static long delay(JSONObject config,boolean hasWidget) throws Exception {
        if (!mayPoll(config)) return 0L;
        long minutes=config.optInt("backgroundMinutes");
        // Android's ordinary widget update period is 30 minutes. Coalesce both requests.
        if (hasWidget && config.optBoolean("widgetPoll") && (minutes==0 || minutes>30)) minutes=30;
        return minutes>=5 && minutes<=MONTH/60 ? minutes*60000L : 0L;
    }
}
