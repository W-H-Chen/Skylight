package com.skyline.daikinair;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.style.RelativeSizeSpan;
import android.util.SizeF;
import android.view.View;
import android.widget.RemoteViews;
import android.os.Handler;
import android.os.Looper;
import org.json.JSONObject;
import java.util.LinkedHashMap;
import java.util.Map;

public final class AirWidget extends AppWidgetProvider {
    private static final int[] CELLS={R.id.pm,R.id.pm10,R.id.co2,R.id.temp,R.id.humidity,R.id.tvoc};
    private static WidgetState last;
    private static final Handler MAIN=new Handler(Looper.getMainLooper());
    private static Runnable trailing;
    private static long lastSent;
    static boolean present(Context c) {
        AppWidgetManager manager=AppWidgetManager.getInstance(c);
        return manager!=null && manager.getAppWidgetIds(new ComponentName(c,AirWidget.class)).length!=0;
    }
    @Override public void onReceive(Context c,Intent action) {
        if (Intent.ACTION_LOCALE_CHANGED.equals(action.getAction())) update(c);
        else super.onReceive(c,action);
    }
    @Override public void onUpdate(Context c,AppWidgetManager m,int[] ids) { update(c); }
    @Override public void onAppWidgetOptionsChanged(Context c,AppWidgetManager m,int id,Bundle options) { update(c); }
    @Override public void onDisabled(Context c) { update(c); }
    private void update(Context context) {
        Context c=context.getApplicationContext();
        PendingResult token=goAsync();
        PollJob.DATA.execute(()->{
            try { refresh(c,false,true); PollJob.sync(c); }
            finally { if (token!=null) token.finish(); }
        });
    }

    // Called only on DATA. Never hand an endpoint, identifier or credential to the launcher.
    static void refresh(Context c,boolean failed,boolean force) {
        try {
            AppWidgetManager manager=AppWidgetManager.getInstance(c);
            int[] ids=manager.getAppWidgetIds(new ComponentName(c,AirWidget.class));
            if (trailing!=null) { MAIN.removeCallbacks(trailing); trailing=null; }
            if (ids.length==0) { last=null; return; }
            AirStore db=PollJob.store(c);
            JSONObject settings=db.settings(), p=Settings.active(settings);
            JSONObject data=p==null ? new JSONObject() : db.latest(p.getString("key"));
            WidgetState state=new WidgetState(settings,data,failed,c.getString(R.string.app_name));
            long elapsed=android.os.SystemClock.elapsedRealtime();
            if (!force && last!=null && last.content().equals(state.content())) return;
            if (!force && WidgetState.defer(last,state,elapsed-lastSent)) {
                // Keep the last refresh even when a rapid series stops. First values, errors,
                // minute changes, profile changes and pause/resume always appear immediately.
                trailing=()->PollJob.DATA.execute(()->refresh(c,false,false));
                MAIN.postDelayed(trailing,4000-(elapsed-lastSent));
                return;
            }
            RemoteViews compact=view(c,state,false), wide=view(c,state,true);
            if (Build.VERSION.SDK_INT>=31) {
                Map<SizeF,RemoteViews> sizes=new LinkedHashMap<>();
                sizes.put(new SizeF(120,104),compact);
                sizes.put(new SizeF(245,104),wide);
                manager.updateAppWidget(ids,new RemoteViews(sizes));
            } else {
                for (int id:ids) {
                    Bundle opts=manager.getAppWidgetOptions(id);
                    RemoteViews portrait=opts.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)>=245 ? wide : compact;
                    RemoteViews landscape=opts.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH)>=245 ? wide : compact;
                    manager.updateAppWidget(id,portrait==landscape ? portrait : new RemoteViews(landscape,portrait));
                }
            }
            lastSent=elapsed;
            last=state;
        } catch (Exception ignored) { /* An unavailable launcher must never prevent a reading. */ }
    }
    private static RemoteViews view(Context c,WidgetState state,boolean wide) {
        RemoteViews rv=new RemoteViews(c.getPackageName(),R.layout.air_widget);
        rv.setTextViewText(R.id.room,state.title);
        int status;
        switch (state.status) {
            case CONNECT: status=R.string.connect; break;
            case PAUSED: status=R.string.paused; break;
            case OFFLINE: status=R.string.offline; break;
            case WAITING: status=R.string.waiting; break;
            default: status=R.string.updated;
        }
        String prefix=!wide && status==R.string.updated ? "" : c.getString(status);
        rv.setTextViewText(R.id.sample_time,(prefix+" "+state.time).trim());
        for (int i=0;i<CELLS.length;i++) {
            String n=state.number(i), unit=state.unit(i,wide);
            SpannableString text=new SpannableString(n+unit);
            if (!unit.isEmpty()) text.setSpan(new RelativeSizeSpan(.64f),n.length(),text.length(),Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
            rv.setTextViewText(CELLS[i],text);
        }
        rv.setViewVisibility(R.id.box_pm10,wide?View.VISIBLE:View.GONE);
        rv.setViewVisibility(R.id.box_tvoc,wide?View.VISIBLE:View.GONE);
        Intent launch=new Intent(c,AirActivity.class).setAction(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK|Intent.FLAG_ACTIVITY_CLEAR_TOP);
        rv.setOnClickPendingIntent(R.id.snapshot,PendingIntent.getActivity(c,0,launch,
                PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE));
        return rv;
    }
}
