package com.skyline.daikinair;

import android.content.Context;
import java.util.function.Consumer;
import org.json.JSONObject;

/** A closed message protocol. No arbitrary URLs, headers, SQL, files or application launches. */
final class NativeCalls {
    private final Context context;
    private final Consumer<JSONObject> reply;
    private volatile boolean disposed;
    private Lan current;
    private int currentId;
    NativeCalls(Context context,Consumer<JSONObject> reply) { this.context=context; this.reply=reply; }

    void cancel() {
        Lan old=current;
        current=null;
        if (old!=null) PollJob.IO.execute(old::cancel);
    }
    void dispose() { disposed=true; cancel(); }

    void call(JSONObject request,boolean visible) {
        int id=request.optInt("id",-1);
        String op=request.optString("op");
        if (disposed || id<=0) return;
        if ("cancel".equals(op)) {
            if (id==currentId) cancel();
            return;
        }
        if ("lan".equals(op)) {
            if (!visible) { result(id,null,"cancelled"); return; }
            cancel();
            Lan task=new Lan(Lan.DIRECT);
            current=task; currentId=id;
            PollJob.IO.execute(()->{
                try { result(id,task.read(request.optString("endpoint")),""); }
                catch (AirError e) { result(id,null,e.code); }
                catch (Exception e) { result(id,null,"offline"); }
            });
            return;
        }
        PollJob.DATA.execute(()->{
            if (disposed && !"save".equals(op) && !"record".equals(op)) return;
            try { result(id,handle(op,request),""); }
            catch (AirError e) { result(id,null,e.code); }
            catch (Exception e) { result(id,null,"storage"); }
        });
    }

    private Object handle(String op,JSONObject req) throws Exception {
        AirStore db=PollJob.store(context);
        switch (op) {
            case "settings": return db.settings();
            case "latest": return db.latest(req.getString("key"));
            case "trend": return db.trend(req.getString("key"),req.getInt("metric"),req.getInt("period"),req.getLong("now"));
            case "save":
                JSONObject changed=db.save(req.getJSONObject("settings"),req.optString("remove",""));
                PollJob.sync(context);
                AirWidget.refresh(context,false,true);
                return changed;
            case "record":
                boolean accepted=db.record(req.getLong("revision"),req.getString("key"),req.getJSONObject("sample"));
                if (accepted) AirWidget.refresh(context,false,false);
                return accepted;
            case "plan": return PollJob.sync(context);
            case "offline": AirWidget.refresh(context,true,false); return true;
            default: throw AirError.invalid();
        }
    }
    private void result(int id,Object data,String error) {
        if (disposed) return;
        try {
            reply.accept(new JSONObject().put("id",id).put("error",error).put("data",data==null?JSONObject.NULL:data));
        } catch (Exception ignored) {}
    }
}
