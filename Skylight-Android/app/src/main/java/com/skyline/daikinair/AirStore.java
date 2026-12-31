package com.skyline.daikinair;

import org.json.JSONArray;
import org.json.JSONObject;

/** One process-wide instance. All writes, including profile removal and rollup, are atomic. */
final class AirStore {
    interface Sql {
        void run(String statement, Object... args) throws Exception;
        JSONArray rows(String statement, Object... args) throws Exception;
        void begin() throws Exception;
        void end(boolean commit) throws Exception;
    }
    static final long DAY=86400000L, BUCKET=300000L, HALF=DAY/2;
    static final long[] WINDOWS={DAY,7*DAY,30*DAY,182*DAY,0};
    static final long[] STEPS={BUCKET,6*BUCKET,24*BUCKET,HALF,DAY};
    private final Sql sql;
    private long compacted;
    private static final String COLUMNS="(device TEXT NOT NULL, metric INTEGER NOT NULL, slot INTEGER NOT NULL, "+
            "total REAL NOT NULL, n INTEGER NOT NULL, low REAL NOT NULL, high REAL NOT NULL, "+
            "first_ms INTEGER NOT NULL, last_ms INTEGER NOT NULL, PRIMARY KEY(device,metric,slot))";

    AirStore(Sql sql) { this.sql=sql; }

    static void schema(Sql sql) throws Exception {
        sql.run("CREATE TABLE prefs(id INTEGER PRIMARY KEY,state TEXT NOT NULL)");
        sql.run("INSERT INTO prefs VALUES(1,'')");
        sql.run("CREATE TABLE recent(device TEXT PRIMARY KEY, at_ms INTEGER NOT NULL, sample TEXT NOT NULL)");
        sql.run("CREATE TABLE history"+COLUMNS);
        sql.run("CREATE INDEX history_age ON history(slot)");
        sql.run("CREATE TABLE halfdays"+COLUMNS);
    }
    synchronized JSONObject settings() throws Exception {
        String raw=sql.rows("SELECT state FROM prefs WHERE id=1").getJSONArray(0).getString(0);
        return raw.isEmpty() ? new JSONObject().put("revision",0) : Settings.clean(new JSONObject(raw));
    }
    synchronized JSONObject save(JSONObject next,String remove) throws Exception {
        JSONObject value=Settings.clean(next);
        long revision=value.getLong("revision");
        sql.begin();
        boolean commit=false;
        try {
            JSONObject previous=settings();
            if (previous.getLong("revision")!=revision) throw new AirError("storage");
            if (!remove.isEmpty()) {
                if (Settings.lookup(previous,remove)==null || Settings.lookup(value,remove)!=null) throw AirError.invalid();
                sql.run("DELETE FROM recent WHERE device=?",remove);
                sql.run("DELETE FROM history WHERE device=?",remove);
                sql.run("DELETE FROM halfdays WHERE device=?",remove);
            }
            value.put("revision",revision+1);
            sql.run("UPDATE prefs SET state=? WHERE id=1",value.toString());
            commit=true;
            return value;
        } finally { sql.end(commit); }
    }
    synchronized JSONObject latest(String key) throws Exception {
        JSONArray data=sql.rows("SELECT sample FROM recent WHERE device=?",key);
        return data.length()==0 ? new JSONObject() : new JSONObject(data.getJSONArray(0).getString(0));
    }

    synchronized boolean record(long revision,String key,JSONObject sample) throws Exception {
        long at=sample.getLong("at"), slot=at/BUCKET*BUCKET;
        if (at<=0 || at>System.currentTimeMillis()+60000) throw AirError.invalid();
        JSONArray values=sample.getJSONArray("values");
        if (values.length()!=6) throw AirError.invalid();
        String device=Sensor.device(sample.opt("device"));
        String source=sample.getString("source");
        if (!source.equals("lan") && !source.equals("cloud")) throw AirError.invalid();
        boolean cleanup=at-compacted>=DAY;
        boolean success=false;
        sql.begin();
        try {
            JSONObject config=settings(), profile=Settings.active(config);
            if (profile==null || !config.getBoolean("enabled") || revision!=config.getLong("revision")
                    || !key.equals(profile.getString("key"))
                    || (!profile.getString("device").isEmpty() && !profile.getString("device").equals(device))
                    || !(source.equals(profile.getString("route")) || "auto".equals(profile.getString("route")))
                    || (source.equals("cloud") ? !profile.getBoolean("cloud") : profile.getString("endpoint").isEmpty()))
                throw new AirError("changed");
            if (latest(key).optLong("at")>=at) return false;
            JSONArray clean=new JSONArray();
            for (int i=0;i<values.length();i++) {
                Object raw=values.opt(i);
                if (!Sensor.valid(i,raw)) { clean.put(JSONObject.NULL); continue; }
                double value=((Number)raw).doubleValue();
                clean.put(value);
                // INSERT OR IGNORE works on Android 8 SQLite as well as recent versions.
                sql.run("INSERT OR IGNORE INTO history VALUES(?,?,?,0,0,?,?,?,?)",key,i,slot,value,value,at,at);
                sql.run("UPDATE history SET total=total+?,n=n+1,low=MIN(low,?),high=MAX(high,?),last_ms=? "+
                        "WHERE device=? AND metric=? AND slot=?",value,value,value,at,key,i,slot);
            }
            JSONObject fresh=new JSONObject().put("at",at).put("source",source).put("device",device).put("values",clean);
            sql.run("INSERT OR REPLACE INTO recent VALUES(?,?,?)",key,at,fresh.toString());
            if (cleanup) rollup((slot-31*DAY)/HALF*HALF);
            success=true;
        } finally { sql.end(success); }
        if (cleanup) compacted=at;
        return true;
    }

    private void rollup(long cutoff) throws Exception {
        // A clock correction may revisit a compacted half day. Merge its prior totals exactly once.
        sql.run("INSERT OR REPLACE INTO halfdays "+
                "SELECT g.device,g.metric,g.bucket,g.total+COALESCE(o.total,0),g.n+COALESCE(o.n,0),"+
                "MIN(g.low,COALESCE(o.low,g.low)),MAX(g.high,COALESCE(o.high,g.high)),"+
                "MIN(g.f,COALESCE(o.first_ms,g.f)),MAX(g.l,COALESCE(o.last_ms,g.l)) FROM "+
                "(SELECT device,metric,CAST(slot/? AS INTEGER)*? AS bucket,SUM(total) AS total,SUM(n) AS n,"+
                "MIN(low) AS low,MAX(high) AS high,MIN(first_ms) AS f,MAX(last_ms) AS l FROM history "+
                "WHERE slot<? GROUP BY device,metric,3) g LEFT JOIN halfdays o ON "+
                "o.device=g.device AND o.metric=g.metric AND o.slot=g.bucket",HALF,HALF,cutoff);
        sql.run("DELETE FROM history WHERE slot<?",cutoff);
    }

    synchronized JSONObject trend(String key,int metric,int period,long now) throws Exception {
        if (metric<0 || metric>=6 || period<0 || period>=WINDOWS.length) throw AirError.invalid();
        long from=period==4 ? 0 : now-WINDOWS[period], step=STEPS[period];
        String filter=" WHERE device=? AND metric=? AND slot>=? AND last_ms<=?";
        String source="SELECT * FROM history"+filter;
        if (period>=3) source+=" UNION ALL SELECT * FROM halfdays"+filter;
        if (period==4) {
            long span=sql.rows("SELECT COALESCE(MAX(last_ms)-MIN(first_ms),0) FROM ("+source+")",
                    key,metric,from,now,key,metric,from,now).getJSONArray(0).getLong(0);
            long grain=span>31*DAY ? HALF : BUCKET;
            step=Math.max(1L,(span+600*grain-1)/(600*grain))*grain;
        }
        Object[] args=period>=3 ? new Object[]{key,metric,from,now,key,metric,from,now,step}
                : new Object[]{key,metric,from,now,step};
        JSONArray rows=sql.rows("SELECT MIN(first_ms),MAX(last_ms),1.0*SUM(total)/SUM(n),MIN(low),MAX(high),SUM(n) "+
                "FROM ("+source+") GROUP BY CAST(slot/? AS INTEGER) ORDER BY MIN(first_ms)",args);
        return new JSONObject().put("step",step).put("rows",rows);
    }
}
