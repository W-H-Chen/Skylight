package com.skyline.daikinair;

import android.app.job.JobInfo;
import android.app.job.JobParameters;
import android.app.job.JobScheduler;
import android.app.job.JobService;
import android.content.ComponentName;
import android.content.Context;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.NetworkRequest;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.PersistableBundle;
import org.json.JSONObject;
import java.net.HttpURLConnection;
import java.net.Proxy;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** User-requested, deferred LAN checks. No wake lock, exact alarm, polling service or cloud login. */
public final class PollJob extends JobService {
    static final ExecutorService DATA=Executors.newSingleThreadExecutor();
    static final ExecutorService IO=Executors.newFixedThreadPool(2);
    private static final int ID=41037;
    private static AirStore archive;
    private static volatile boolean monitoring;
    static void foreground(boolean home) { monitoring=home; }
    static synchronized AirStore store(Context context) {
        if (archive==null) archive=new AirStore(new Sqlite(context.getApplicationContext()));
        return archive;
    }
    static boolean sync(Context context) {
        try {
            JobScheduler jobs=context.getSystemService(JobScheduler.class);
            JSONObject config=store(context).settings();
            long ms=Settings.delay(config,AirWidget.present(context));
            JobInfo existing=jobs.getPendingJob(ID);
            if (ms==0) {
                if (existing!=null) jobs.cancel(ID);
                return true;
            }
            long revision=config.getLong("revision");
            if (existing!=null && existing.getExtras().getLong("revision")==revision &&
                    existing.getExtras().getLong("interval")==ms) return true;
            return arm(context,jobs,config,ms);
        } catch (Exception e) { return false; }
    }
    private static boolean arm(Context c,JobScheduler jobs,JSONObject config,long ms) throws Exception {
        long last=store(c).latest(config.getString("selected")).optLong("at");
        long age=System.currentTimeMillis()-last;
        long delay=last==0 || age<0 ? ms : Math.max(1000,ms-age);
        return submit(c,jobs,config,ms,delay);
    }
    private static boolean submit(Context c,JobScheduler jobs,JSONObject config,long ms,long delay) throws Exception {
        PersistableBundle extras=new PersistableBundle();
        extras.putLong("revision",config.getLong("revision"));
        extras.putLong("interval",ms);
        JobInfo.Builder job=new JobInfo.Builder(ID,new ComponentName(c,PollJob.class)).setPersisted(true)
                .setMinimumLatency(delay).setExtras(extras).setBackoffCriteria(300000,JobInfo.BACKOFF_POLICY_LINEAR);
        if (Build.VERSION.SDK_INT>=28) {
            job.setRequiredNetwork(new NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI).build());
        } else job.setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY);
        return jobs.schedule(job.build())==JobScheduler.RESULT_SUCCESS;
    }

    private static final class Run {
        volatile boolean cancelled;
        volatile Lan client;
        final JobParameters params;
        Run(JobParameters params) { this.params=params; }
    }
    private Run active;
    private final Handler main=new Handler(Looper.getMainLooper());

    @Override public boolean onStartJob(JobParameters params) {
        Run run=new Run(params);
        active=run;
        IO.execute(()->sample(run));
        return true;
    }
    @Override public boolean onStopJob(JobParameters params) {
        Run current=active;
        if (current!=null && current.params.getJobId()==params.getJobId()) {
            current.cancelled=true;
            active=null;
            Lan client=current.client;
            if (client!=null) IO.execute(client::cancel);
        }
        return true;
    }
    private void sample(Run run) {
        long interval=run.params.getExtras().getLong("interval");
        long revision=run.params.getExtras().getLong("revision");
        boolean failed=false;
        long delay=interval;
        try {
            AirStore db=store(this);
            JSONObject config=db.settings();
            if (run.cancelled || config.getLong("revision")!=revision ||
                    Settings.delay(config,AirWidget.present(this))!=interval || interval<=0) return;
            JSONObject profile=Settings.active(config);
            String key=config.getString("selected");
            long age=System.currentTimeMillis()-db.latest(key).optLong("at");
            if (age>=0 && age<interval-5000) { delay=interval-age; return; }
            if (monitoring && config.getInt("interval")*1000L<=interval) return;
            ConnectivityManager cm=getSystemService(ConnectivityManager.class);
            Network network=Build.VERSION.SDK_INT>=28 ? run.params.getNetwork() : cm.getActiveNetwork();
            NetworkCapabilities caps=network==null ? null : cm.getNetworkCapabilities(network);
            if (caps==null || !caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) return;
            Lan client=new Lan(url->(HttpURLConnection)network.openConnection(url,Proxy.NO_PROXY));
            run.client=client;
            if (run.cancelled) return;
            JSONObject result=client.read(profile.getString("endpoint"));
            if (!run.cancelled) db.record(revision,key,result);
        } catch (Exception ignored) { failed=true; }
        finally {
            final boolean error=failed;
            final long next=Math.max(1000,delay);
            main.post(()->{
                if (run.cancelled || active!=run) return;
                active=null;
                jobFinished(run.params,false);
                DATA.execute(()->{
                    try {
                        JSONObject config=store(this).settings();
                        if (config.getLong("revision")!=revision ||
                                Settings.delay(config,AirWidget.present(this))!=interval || interval<=0) {
                            sync(this);
                            return;
                        }
                        AirWidget.refresh(this,error,true);
                        submit(this,getSystemService(JobScheduler.class),config,interval,next);
                    } catch (Exception ignored) { /* A future launch synchronizes scheduling again. */ }
                });
            });
        }
    }
}
