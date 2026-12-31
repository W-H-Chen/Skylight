package com.skyline.daikinair;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.Proxy;
import java.net.SocketTimeoutException;
import java.net.URL;
import java.util.UUID;
import org.json.JSONObject;

/** A single cancelable status.get, with a single MessagePack retry on explicit format errors. */
final class Lan {
    interface Connections { HttpURLConnection open(URL url) throws Exception; }
    static final Connections DIRECT = url -> (HttpURLConnection)url.openConnection(Proxy.NO_PROXY);
    private final Connections connections;
    private volatile HttpURLConnection running;
    private volatile boolean stopped;
    Lan(Connections connections) { this.connections=connections; }
    void cancel() {
        stopped=true;
        HttpURLConnection current=running;
        if (current!=null) current.disconnect();
    }
    private void check() throws AirError {
        if (stopped || Thread.currentThread().isInterrupted()) throw new AirError("cancelled");
    }
    JSONObject read(String raw) throws AirError {
        String endpoint=Sensor.endpoint(raw);
        long started=System.nanoTime();
        for (int pass=0;pass<2;pass++) {
            check();
            String id=UUID.randomUUID().toString().substring(0,13);
            boolean packed=pass==1;
            HttpURLConnection connection=null;
            try {
                connection=connections.open(new URL(endpoint+"/api/v1/command"));
                running=connection;
                check();
                connection.setInstanceFollowRedirects(false);
                connection.setUseCaches(false);
                connection.setConnectTimeout(2800);
                connection.setReadTimeout(4500);
                connection.setRequestMethod("POST");
                connection.setDoOutput(true);
                connection.setRequestProperty("Content-Type",packed ? "application/msgpack":"application/json");
                connection.setRequestProperty("Accept-Encoding","identity");
                byte[] request=Sensor.request(id,packed);
                connection.setFixedLengthStreamingMode(request.length);
                try (OutputStream stream=connection.getOutputStream()) { stream.write(request); }
                int status=connection.getResponseCode();
                check();
                if (status==401 || status==403) throw new AirError("auth");
                if (status>=300 && status<400) throw new AirError("redirect");
                if (!packed && (status==400 || status==406 || status==415 || status==422)) continue;
                if (status<200 || status>=300) throw new AirError("offline");
                if (connection.getContentLengthLong()>Sensor.LIMIT) throw AirError.invalid();
                ByteArrayOutputStream body=new ByteArrayOutputStream();
                try (InputStream stream=connection.getInputStream()) {
                    byte[] buffer=new byte[8192];
                    for (int n;(n=stream.read(buffer))!=-1;) {
                        check();
                        if (System.nanoTime()-started>13500000000L) throw new AirError("timeout");
                        if (n+body.size()>Sensor.LIMIT) throw AirError.invalid();
                        body.write(buffer,0,n);
                    }
                }
                check();
                JSONObject response=Sensor.decode(body.toByteArray());
                if (!packed && Sensor.retryPacked(response)) continue;
                return Sensor.sample(response,id,System.currentTimeMillis());
            } catch (AirError e) { throw e; }
            catch (SocketTimeoutException e) { check(); throw new AirError("timeout"); }
            catch (Exception e) { check(); throw new AirError("offline"); }
            finally {
                running=null;
                if (connection!=null) connection.disconnect();
            }
        }
        throw AirError.invalid();
    }
}
