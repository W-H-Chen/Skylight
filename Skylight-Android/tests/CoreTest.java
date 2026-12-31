package com.skyline.daikinair;

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.sql.*;
import java.util.*;
import org.json.JSONArray;
import org.json.JSONObject;

public final class CoreTest {
    private static int checks;
    interface Attempt { void run() throws Exception; }
    private static void ok(boolean b) {
        if (!b) throw new AssertionError("Check "+(checks+1)+" failed");
        checks++;
    }
    private static void fails(String code, Attempt attempt) throws Exception {
        try { attempt.run(); throw new AssertionError("Accepted "+code); }
        catch (AirError e) { ok(code.equals(e.code)); }
    }
    static final class Memory implements AirStore.Sql {
        final Connection c;
        boolean injectFailure;
        Memory() throws Exception { c=DriverManager.getConnection("jdbc:sqlite::memory:"); AirStore.schema(this); }
        @Override public void run(String statement,Object... args) throws Exception {
            if (injectFailure && statement.startsWith("UPDATE prefs")) throw new SQLException("injected");
            try (PreparedStatement s=c.prepareStatement(statement)) {
                for(int i=0;i<args.length;i++) s.setObject(i+1,args[i]);
                s.executeUpdate();
            }
        }
        @Override public JSONArray rows(String query,Object... args) throws Exception {
            try (PreparedStatement s=c.prepareStatement(query)) {
                // Android rawQuery sends all selection arguments as strings.
                for (int i=0;i<args.length;i++) s.setString(i+1,args[i].toString());
                try (ResultSet r=s.executeQuery()) {
                    JSONArray rows=new JSONArray();
                    while (r.next()) {
                        JSONArray row=new JSONArray();
                        for (int i=1;i<=r.getMetaData().getColumnCount();i++) row.put(r.getObject(i));
                        rows.put(row);
                    }
                    return rows;
                }
            }
        }
        @Override public void begin() throws Exception { c.setAutoCommit(false); }
        @Override public void end(boolean commit) throws Exception {
            if (commit) c.commit(); else c.rollback();
            c.setAutoCommit(true);
        }
    }
    static final class Fake extends HttpURLConnection {
        final int status;
        final byte[] data;
        final ByteArrayOutputStream sent=new ByteArrayOutputStream();
        boolean disconnected;
        Fake(URL url,int status,byte[] data) { super(url); this.status=status; this.data=data; }
        @Override public void connect() {}
        @Override public boolean usingProxy() { return false; }
        @Override public void disconnect() { disconnected=true; }
        @Override public int getResponseCode() throws IOException {
            if (status==-1) throw new SocketTimeoutException();
            return status;
        }
        @Override public InputStream getInputStream() { return new ByteArrayInputStream(data); }
        @Override public OutputStream getOutputStream() { return sent; }
    }
    static byte[] bytes(String text) { return text.getBytes(StandardCharsets.UTF_8); }
    static JSONObject profile() throws Exception {
        return new JSONObject().put("name","书房").put("key","room-a").put("cloud",true)
                .put("device","aabbcc000011").put("route","auto").put("endpoint","192.168.1.20");
    }
    static JSONObject config() throws Exception {
        return new JSONObject().put("profiles",new JSONArray().put(profile())).put("selected","room-a")
                .put("revision",0).put("interval",5).put("backgroundMinutes",5).put("enabled",true);
    }
    static JSONObject sample(long at,int n) throws Exception {
        return new JSONObject().put("at",at).put("values",new JSONArray("["+n+",null,680,22.3,55.4,35]"))
                .put("source","lan").put("device","aabbcc000011");
    }
    static void decode() throws Exception {
        for (String s : new String[]{"http://127.0.0.1","HTTPS://10.0.0.01","192.168.01.4","10.0.0.256","10.0.0.1:0",
                "localhost","172.15.0.1","172.32.0.1","192.168.0.1/path","169.254.169.254","0.0.0.0",
                "8.8.8.8","https://user@10.1.1.1","192.168.0.1:65536","192.168.0.1?x=1","10.0.0.1#123"})
            fails("address",()->Sensor.endpoint(s));
        ok(Sensor.endpoint("HTTPS://172.31.255.1:65535/").equals("https://172.31.255.1:65535"));
        ok(Sensor.endpoint("192.168.1.20").equals("http://192.168.1.20"));
        ok(Sensor.name(" A\u202e☁️ \n").equals("A☁️"));
        JSONObject data=Sensor.decode(bytes("{\"request_id\":\"test\",\"data\":{\"identity\":{\"mac\":\"AA:BB:CC:00:00:11\",\"name\":\"书房\"},"+
                "\"sensors\":{\"pm25\":{\"value\":12,\"valid\":true,\"unit\":\"μg/m^3\"},\"co2\":{\"value\":0,\"valid\":true},"+
                "\"pm10\":{\"value\":12,\"valid\":false},\"temperature\":{\"value\":-3.1,\"unit\":\"℃\",\"valid\":true},"+
                "\"humidity\":{\"value\":103,\"valid\":true},\"tvoc\":{\"value\":0.4,\"valid\":true,\"unit\":\"ppm\"}}}}"));
        JSONObject reading=Sensor.sample(data,"test",1);
        ok(reading.getString("device").equals("aabbcc000011"));
        ok(reading.getString("name").equals("书房"));
        ok(reading.getJSONArray("values").toString().equals("[12,null,0,-3.1,null,null]"));
        fails("invalid",()->Sensor.sample(data,"wrong",1));
        for (String raw:new String[]{"","{} trailing","[1]","{\"a\":","{\"x\":1}{}","{{{{{{{{{{{{{{{{{{{{{{{{{{{{{{{"})
            fails("invalid",()->Sensor.decode(bytes(raw)));
        for (String raw:new String[]{"{}","{\"ok\":false,\"pm25\":1}","{\"code\":1,\"pm25\":1}"})
            fails("invalid",()->Sensor.sample(Sensor.decode(bytes(raw)),"",1));
        fails("invalid",()->Sensor.decode(new byte[Sensor.LIMIT+1]));
        fails("invalid",()->Sensor.decode(new byte[]{(byte)0x81,(byte)0xff}));
        fails("invalid",()->Sensor.decode(new byte[]{(byte)0xdf,127,-1,-1,-1}));
        fails("invalid",()->Sensor.decode(new byte[]{(byte)0x81,(byte)0xa1,(byte)0xff,1}));
        for (boolean packed:new boolean[]{true,false}) {
            JSONObject query=Sensor.decode(Sensor.request("request-123",packed));
            ok(query.getString("request_id").equals("request-123") && query.getString("action").equals("status.get")
                    && query.getJSONObject("params").length()==0);
        }
        ok(Sensor.sample(Sensor.decode(bytes("{\"sensor_valid\":false,\"pm10\":1}")),"",1)
                .getJSONArray("values").isNull(1));
        List<Fake> seen=new ArrayList<>();
        Lan client=new Lan(url->{
            Fake f=seen.isEmpty()? new Fake(url,415,new byte[0]) : new Fake(url,200,
                    new byte[]{-126,-93,99,111,50,-51,3,-24,-84,115,101,110,115,111,114,95,118,97,108,105,100,-61});
            seen.add(f);
            return f;
        });
        ok(client.read("10.0.0.13").getJSONArray("values").getInt(2)==1000);
        ok(seen.size()==2 && seen.get(1).getURL().getPath().equals("/api/v1/command"));
        for (Fake f:seen) {
            ok(f.disconnected && !f.getInstanceFollowRedirects() && f.getRequestMethod().equals("POST"));
            ok(Sensor.decode(f.sent.toByteArray()).getString("action").equals("status.get"));
        }
        client.cancel();
        fails("cancelled",()->client.read("10.0.0.1"));
        int[] codes={401,403,301,307,502,-1,200};
        String[] expected={"auth","auth","redirect","redirect","offline","timeout","invalid"};
        for (int i=0;i<codes.length;i++) {
            int c=codes[i];
            fails(expected[i],()->new Lan(url->new Fake(url,c,new byte[0])).read("10.0.0.1"));
        }
    }
    static void history() throws Exception {
        Memory mem=new Memory();
        AirStore store=new AirStore(mem);
        JSONObject cfg=config().put("password","NOT_PERSISTED");
        cfg.getJSONArray("profiles").getJSONObject(0).put("user","NOT_PERSISTED");
        ok(store.settings().getLong("revision")==0);
        JSONObject first=store.save(cfg,"");
        ok(!store.settings().toString().contains("NOT_PERSISTED"));
        ok(Settings.delay(first,false)==300000);
        ok(Settings.delay(config().put("enabled",false),true)==0);
        JSONObject cloud=config();
        Settings.active(cloud).put("route","cloud");
        ok(Settings.delay(cloud,true)==0);
        ok(Settings.delay(config().put("widgetPoll",true).put("backgroundMinutes",60),true)==1800000L);
        ok(Settings.delay(config().put("widgetPoll",true).put("backgroundMinutes",0),false)==0L);
        ok(Settings.delay(config().put("backgroundMinutes",43200),false)==2592000000L);
        fails("invalid",()->Settings.clean(config().put("backgroundMinutes",4)));
        fails("invalid",()->Settings.clean(config().put("interval",0)));
        fails("invalid",()->Settings.clean(config().put("interval",2592001)));
        fails("storage",()->store.save(cfg,""));
        long now=System.currentTimeMillis()/AirStore.BUCKET*AirStore.BUCKET;
        long old=now-40*AirStore.DAY;
        ok(store.record(1,"room-a",sample(old,1).put("private","NOT_PERSISTED")));
        ok(!store.latest("room-a").toString().contains("NOT_PERSISTED"));
        ok(!store.record(1,"room-a",sample(old,90)));
        ok(!store.record(1,"room-a",sample(old-1,90)));
        ok(store.record(1,"room-a",sample(old+1,9)));
        ok(store.record(1,"room-a",sample(old+AirStore.BUCKET,20)));
        fails("changed",()->store.record(1,"room-a",sample(now,65).put("device","cccccccccccc")));
        ok(store.record(1,"room-a",sample(now-100000,30)));
        ok(store.record(1,"room-a",sample(now-60000,60)));
        ok(mem.rows("SELECT n FROM halfdays WHERE metric=0").getJSONArray(0).getInt(0)==3);
        for(int i=0;i<5;i++) {
            JSONObject trend=store.trend("room-a",0,i,now);
            JSONArray rows=trend.getJSONArray("rows");
            ok(rows.length()==(i<3?1:2));
            if (i>=3) {
                JSONArray r=rows.getJSONArray(0);
                ok(r.getDouble(2)==10 && r.getDouble(3)==1 && r.getDouble(4)==20 && r.getInt(5)==3);
            }
            JSONArray last=rows.getJSONArray(rows.length()-1);
            ok(last.getDouble(2)==45 && last.getInt(5)==2);
            ok(store.trend("room-a",1,i,now).getJSONArray("rows").length()==0);
        }
        JSONObject paused=store.save(first.put("enabled",false),"");
        fails("changed",()->store.record(1,"room-a",sample(now,0)));
        fails("changed",()->store.record(2,"room-a",sample(now,0)));
        JSONObject removed=paused.put("profiles",new JSONArray()).put("selected","");
        mem.injectFailure=true;
        try { store.save(removed,"room-a"); throw new AssertionError(); } catch (SQLException expected) { checks++; }
        ok(store.latest("room-a").getLong("at")==now-60000);
        mem.injectFailure=false;
        store.save(removed,"room-a");
        ok(store.latest("room-a").length()==0);
        ok(store.trend("room-a",0,4,now).getJSONArray("rows").length()==0);
        fails("changed",()->store.record(1,"room-a",sample(now,60)));
        mem.c.close();
    }
    static void widget() throws Exception {
        JSONObject cfg=config();
        long time=System.currentTimeMillis()/60000*60000;
        JSONObject first=sample(time,0);
        WidgetState empty=new WidgetState(new JSONObject(),first,false,"Skylight · 空气");
        WidgetState waiting=new WidgetState(cfg,new JSONObject(),false,"test");
        WidgetState actual=new WidgetState(cfg,first,false,"test");
        ok(empty.title.equals("Skylight · 空气") && empty.status==WidgetState.Status.CONNECT && empty.time.isEmpty());
        ok(waiting.status==WidgetState.Status.WAITING);
        ok(actual.title.equals("书房") && !actual.time.isEmpty() && actual.status==WidgetState.Status.UPDATED);
        ok(actual.number(0).equals("0") && actual.number(1).equals("—") && actual.number(3).equals("22.3"));
        ok(actual.unit(2,false).isEmpty() && actual.unit(2,true).equals(" ppm"));
        ok(!actual.content().contains("192.168") && !actual.content().contains("aabbcc"));
        ok(!WidgetState.defer(waiting,actual,20));
        ok(!WidgetState.defer(empty,actual,20));
        ok(WidgetState.defer(actual,new WidgetState(cfg,sample(time+1000,9),false,""),1000));
        ok(!WidgetState.defer(actual,new WidgetState(cfg,sample(time+60000,9),false,""),1000));
        ok(!WidgetState.defer(actual,actual,4000));
        WidgetState bad=new WidgetState(cfg,first,true,"");
        ok(bad.status==WidgetState.Status.OFFLINE && bad.time.equals(actual.time));
        ok(!WidgetState.defer(actual,bad,10));
        ok(!WidgetState.defer(bad,actual,10));
        JSONObject warm=sample(time,0).put("values",new JSONArray("[null,null,null,null,null,null]"));
        ok(new WidgetState(cfg,warm,false,"").status==WidgetState.Status.WAITING);
        Settings.active(cfg).put("name","阳台");
        ok(!WidgetState.defer(actual,new WidgetState(cfg,first,false,""),10));
        ok(new WidgetState(cfg.put("enabled",false),first,true,"").status==WidgetState.Status.PAUSED);
    }
    public static void main(String[] args) throws Exception {
        decode(); history(); widget();
        System.out.println("PASS "+checks+" Java checks | fake LAN, Android JSON, SQLite in memory, widget states");
    }
}
