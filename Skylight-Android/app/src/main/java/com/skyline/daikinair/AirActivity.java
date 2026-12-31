package com.skyline.daikinair;

import android.app.Activity;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.view.Gravity;
import android.view.RoundedCorner;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.CookieManager;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebMessage;
import android.webkit.WebMessagePort;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.window.OnBackInvokedDispatcher;
import org.json.JSONObject;
import java.io.ByteArrayInputStream;
import java.io.InputStream;
import java.util.Collections;
import java.util.Locale;

@SuppressWarnings("deprecation")
public final class AirActivity extends Activity {
    private static final String ORIGIN="https://appassets.androidplatform.net";
    private static final String START=ORIGIN+"/index.html";
    private FrameLayout frame;
    private WebView web;
    private WebMessagePort port;
    private NativeCalls api;
    private boolean visible,ready;
    private int physical;

    @Override protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        frame=new FrameLayout(this);
        setContentView(frame);
        if (Build.VERSION.SDK_INT>=30) {
            getWindow().setDecorFitsSystemWindows(false);
            frame.setOnApplyWindowInsetsListener((v,w)->{
                Insets i=w.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());
                v.setPadding(i.left,i.top,i.right,i.bottom);
                if (Build.VERSION.SDK_INT>=31) {
                    RoundedCorner corner=w.getRoundedCorner(RoundedCorner.POSITION_TOP_LEFT);
                    int radius=corner==null ? 0 : Math.round(corner.getRadius()/getResources().getDisplayMetrics().density);
                    if (physical!=radius) { physical=radius; appearance(); }
                }
                return WindowInsets.CONSUMED;
            });
        }
        if (Build.VERSION.SDK_INT>=33) {
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT,this::back);
        }
        appearance();
        load();
    }

    private void load() {
        try {
            web=new WebView(this);
            web.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
            web.setSaveEnabled(false);
            web.setOverScrollMode(View.OVER_SCROLL_NEVER);
            web.setHorizontalScrollBarEnabled(false);
            web.setVerticalScrollBarEnabled(false);
            WebSettings s=web.getSettings();
            s.setJavaScriptEnabled(true);
            s.setAllowContentAccess(false);
            s.setAllowFileAccess(false);
            s.setAllowFileAccessFromFileURLs(false);
            s.setAllowUniversalAccessFromFileURLs(false);
            s.setJavaScriptCanOpenWindowsAutomatically(false);
            s.setGeolocationEnabled(false);
            s.setDomStorageEnabled(false);
            s.setCacheMode(WebSettings.LOAD_NO_CACHE);
            s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
            s.setSaveFormData(false);
            CookieManager.getInstance().setAcceptCookie(false);
            web.setWebViewClient(new LocalOnly());
            frame.addView(web,new FrameLayout.LayoutParams(-1,-1));
            appearance();
            web.loadUrl(START);
            WebView opening=web;
            frame.postDelayed(()->{ if (opening==web && !ready) unavailable(); },12000);
        } catch (RuntimeException problem) { unavailable(); }
    }

    private final class LocalOnly extends WebViewClient {
        @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r) { return true; }
        @Override public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest request) {
            String url=request.getUrl().toString();
            try {
                if (!"GET".equals(request.getMethod())) return blocked();
                String file,mime;
                if (url.equals(START) && request.isForMainFrame()) { file="index.html"; mime="text/html"; }
                else if (url.equals(ORIGIN+"/air.css")) { file="air.css"; mime="text/css"; }
                else if (url.equals(ORIGIN+"/air.js")) { file="air.js"; mime="application/javascript"; }
                else if (url.equals(ORIGIN+"/air.png")) { file="air.png"; mime="image/png"; }
                else return blocked();
                InputStream stream=file.equals("air.png") ? getResources().openRawResource(R.drawable.air_icon) : getAssets().open(file);
                return new WebResourceResponse(mime,file.equals("air.png")?null:"UTF-8",200,"OK",
                        Collections.singletonMap("Cache-Control","no-store"),stream);
            } catch (Exception ignored) { return blocked(); }
        }
        private WebResourceResponse blocked() {
            return new WebResourceResponse("text/plain","UTF-8",403,"Blocked",Collections.emptyMap(),
                    new ByteArrayInputStream(new byte[0]));
        }
        @Override public void onPageFinished(WebView v,String url) {
            if (v!=web || !START.equals(url) || !START.equals(v.getUrl()) || port!=null) return;
            WebMessagePort[] ports=v.createWebMessageChannel();
            port=ports[0];
            api=new NativeCalls(getApplicationContext(),AirActivity.this::reply);
            port.setWebMessageCallback(new WebMessagePort.WebMessageCallback() {
                @Override public void onMessage(WebMessagePort ch,WebMessage message) {
                    if (ch!=port || message.getData()==null || message.getData().length()>32000) return;
                    try {
                        JSONObject request=new JSONObject(message.getData());
                        String op=request.optString("op");
                        if ("ready".equals(op)) { ready=true; appearance(); }
                        else if ("close".equals(op)) finish();
                        else if ("monitor".equals(op)) PollJob.foreground(visible && request.optBoolean("active"));
                        else api.call(request,visible);
                    } catch (Exception ignored) { /* Invalid port messages have no effect. */ }
                }
            });
            v.postWebMessage(new WebMessage("skylight-air",new WebMessagePort[]{ports[1]}),Uri.parse(ORIGIN));
        }
        @Override public boolean onRenderProcessGone(WebView v,RenderProcessGoneDetail event) {
            if (v==web) unavailable();
            return true;
        }
    }

    private void reply(JSONObject message) {
        runOnUiThread(()->{
            if (port==null || isDestroyed()) return;
            try { port.postMessage(new WebMessage(message.toString())); }
            catch (IllegalStateException ignored) { /* Page has been torn down. */ }
        });
    }

    private void appearance() {
        Configuration config=getResources().getConfiguration();
        boolean dark=(config.uiMode & Configuration.UI_MODE_NIGHT_MASK)==Configuration.UI_MODE_NIGHT_YES;
        int color=getColor(R.color.page);
        frame.setBackgroundColor(color);
        Window w=getWindow();
        if (Build.VERSION.SDK_INT>=29) {
            w.setNavigationBarContrastEnforced(false);
            w.setStatusBarContrastEnforced(false);
        }
        if (Build.VERSION.SDK_INT>=30) {
            w.setStatusBarColor(Color.TRANSPARENT);
            w.setNavigationBarColor(Color.TRANSPARENT);
            int flags=WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS|WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS;
            WindowInsetsController control=w.getInsetsController();
            if (control!=null) control.setSystemBarsAppearance(dark?0:flags,flags);
        } else {
            w.setStatusBarColor(color);
            w.setNavigationBarColor(color);
            w.getDecorView().setSystemUiVisibility(dark?0:View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR|View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR);
        }
        if (web!=null) {
            web.setBackgroundColor(color);
            web.getSettings().setTextZoom(100);
        }
        if (!ready) return;
        try {
            Locale locale=config.getLocales().get(0);
            reply(new JSONObject().put("event","environment").put("visible",visible).put("dark",dark)
                    .put("radius",physical).put("en",!"zh".equals(locale.getLanguage())).put("font",config.fontScale));
        } catch (Exception ignored) {}
    }

    private void back() {
        if (!ready) { finish(); return; }
        try { reply(new JSONObject().put("event","back")); }
        catch (Exception ignored) { finish(); }
    }
    @Override public void onBackPressed() { back(); }
    @Override public void onConfigurationChanged(Configuration c) {
        super.onConfigurationChanged(c);
        frame.requestApplyInsets();
        appearance();
    }
    @Override protected void onResume() {
        super.onResume();
        visible=true;
        if (web!=null) web.onResume();
        appearance();
    }
    @Override protected void onPause() {
        visible=false;
        PollJob.foreground(false);
        appearance();
        if (api!=null) api.cancel();
        super.onPause();
    }
    @Override protected void onStop() {
        if (web!=null) web.onPause();
        super.onStop();
    }
    private void release() {
        PollJob.foreground(false);
        ready=false;
        if (api!=null) { api.dispose(); api=null; }
        if (port!=null) { port.close(); port=null; }
        if (web!=null) {
            frame.removeView(web);
            web.destroy();
            web=null;
        }
    }
    private void unavailable() {
        release();
        frame.removeAllViews();
        LinearLayout box=new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL); box.setGravity(Gravity.CENTER);
        TextView message=new TextView(this);
        message.setText(R.string.failed); message.setTextColor(getColor(R.color.ink)); message.setPadding(32,32,32,32);
        Button retry=new Button(this);
        retry.setText(R.string.retry);
        retry.setOnClickListener(v->{frame.removeAllViews();load();});
        box.addView(message); box.addView(retry);
        frame.addView(box,new FrameLayout.LayoutParams(-1,-1));
    }
    @Override protected void onDestroy() { release(); super.onDestroy(); }
}
