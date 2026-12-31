package com.skyline.daikinair;

import org.json.JSONArray;
import org.json.JSONObject;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/** The launcher receives just this view model. Resolve before crossing the process boundary. */
final class WidgetState {
    enum Status { CONNECT, WAITING, PAUSED, OFFLINE, UPDATED }
    final Status status;
    final String title,time;
    private final String[] readings=new String[6];

    WidgetState(JSONObject settings,JSONObject sample,boolean failed,String appName) throws Exception {
        JSONObject p=Settings.active(settings);
        title=p==null ? appName : p.getString("name");
        long at=p==null?0:sample.optLong("at");
        JSONArray raw=sample.optJSONArray("values");
        boolean available=false;
        if (at>0 && raw!=null) for (int i=0;i<readings.length;i++) {
            Object val=raw.opt(i);
            if (!Sensor.valid(i,val)) continue;
            readings[i]=String.format(Locale.ROOT,i==3||i==4?"%.1f":"%.0f",((Number)val).doubleValue());
            available=true;
        }
        time=available?new SimpleDateFormat("MM/dd HH:mm",Locale.ROOT).format(new Date(at)):"";
        status=p==null ? Status.CONNECT : !settings.optBoolean("enabled",true)?Status.PAUSED :
                failed ? Status.OFFLINE : available ? Status.UPDATED : Status.WAITING;
    }

    String number(int i) { return readings[i]==null?"—":readings[i]; }
    String unit(int i,boolean wide) {
        return readings[i]!=null && (wide||i==3||i==4) ? " "+Sensor.UNITS[i] : "";
    }
    String content() {
        return status.name()+"|"+title+"|"+time+"|"+java.util.Arrays.toString(readings);
    }
    static boolean defer(WidgetState last,WidgetState next,long elapsed) {
        return last!=null && elapsed>=0 && elapsed<4000 && last.status==Status.UPDATED &&
                next.status==Status.UPDATED && last.title.equals(next.title) && last.time.equals(next.time);
    }
}
