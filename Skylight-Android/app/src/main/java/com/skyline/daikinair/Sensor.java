package com.skyline.daikinair;

import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.json.JSONArray;
import org.json.JSONObject;
import org.json.JSONTokener;

/** One decoder and one local-address policy for the interactive and scheduled readers. */
final class Sensor {
    static final int LIMIT = 512 * 1024;
    private static final Pattern HOST = Pattern.compile(
            "^(?:(https?)://)?([0-9]{1,3})\\.([0-9]{1,3})\\.([0-9]{1,3})\\.([0-9]{1,3})(?::([1-9][0-9]{0,4}))?/?$",
            Pattern.CASE_INSENSITIVE);
    private static final Pattern HARDWARE = Pattern.compile("(?:[a-fA-F0-9]{12}|(?:[a-fA-F0-9]{2}[:-]){5}[a-fA-F0-9]{2})");
    static final String[] IDS = {"pm25", "pm10", "co2", "temperature", "humidity", "tvoc"};
    static final String[] UNITS = {"µg/m³", "µg/m³", "ppm", "°C", "%", "ppb"};

    static String endpoint(String raw) throws AirError {
        Matcher m = HOST.matcher(raw.trim());
        if (raw.length() > 96 || !m.matches()) throw new AirError("address");
        int[] octet = new int[4];
        for (int i=0; i<4; i++) {
            String part = m.group(2+i);
            int n = Integer.parseInt(part);
            if (n > 255 || !Integer.toString(n).equals(part)) throw new AirError("address");
            octet[i] = n;
        }
        int a=octet[0], b=octet[1];
        if (!(a==10 || (a==172 && b>=16 && b<=31) || (a==192 && b==168))) throw new AirError("address");
        String port=m.group(6);
        if (port!=null && Integer.parseInt(port)>65535) throw new AirError("address");
        return ("https".equalsIgnoreCase(m.group(1)) ? "https://" : "http://")
                + a+"."+b+"."+octet[2]+"."+octet[3]+(port==null ? "" : ":"+port);
    }

    static String device(Object id) {
        if (!(id instanceof String) || !HARDWARE.matcher((String)id).matches()) return "";
        return ((String)id).replace("-","").replace(":","").toLowerCase(Locale.ROOT);
    }

    static String name(Object raw) {
        if (!(raw instanceof String)) return "";
        String text=((String)raw).replaceAll("[\\x00-\\x1f\\x7f\\u202a-\\u202e\\u2066-\\u2069]","").trim();
        return text.substring(0, text.offsetByCodePoints(0,Math.min(32,text.codePointCount(0,text.length()))));
    }

    static byte[] request(String id, boolean packed) throws Exception {
        if (!id.matches("[A-Za-z0-9_-]{1,31}")) throw AirError.invalid();
        if (!packed) return new JSONObject().put("request_id",id).put("action","status.get")
                .put("params",new JSONObject()).toString().getBytes(StandardCharsets.UTF_8);
        ByteArrayOutputStream out=new ByteArrayOutputStream();
        out.write(0x83);
        for (String field : new String[]{"request_id",id,"action","status.get","params"}) {
            out.write(0xa0 | field.length());
            out.write(field.getBytes(StandardCharsets.US_ASCII));
        }
        out.write(0x80);
        return out.toByteArray();
    }

    static JSONObject decode(byte[] bytes) throws AirError {
        if (bytes.length==0 || bytes.length>LIMIT) throw AirError.invalid();
        try {
            int tag=bytes[0]&255;
            if ((tag>=128 && tag<144) || tag==222 || tag==223) return new Pack(bytes).parse();
            String body=StandardCharsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes)).toString();
            if (body.startsWith("\ufeff")) body=body.substring(1);
            // The platform JSON reader is recursive. Bound the nesting before calling it.
            int depth=0, fields=0;
            boolean quoted=false, escape=false;
            for (int i=0; i<body.length(); i++) {
                char c=body.charAt(i);
                if (quoted) {
                    if (escape) escape=false;
                    else if (c=='\\') escape=true;
                    else if (c=='"') quoted=false;
                } else if (c=='"') quoted=true;
                else if (c=='\'' || c=='/' || c=='#') throw AirError.invalid();
                else if (c=='{' || c=='[') { if (++depth>24) throw AirError.invalid(); }
                else if (c=='}' || c==']') { if (--depth<0) throw AirError.invalid(); }
                else if (c==',' && ++fields>32768) throw AirError.invalid();
            }
            if (depth!=0 || quoted) throw AirError.invalid();
            JSONTokener input=new JSONTokener(body);
            Object obj=input.nextValue();
            if (!(obj instanceof JSONObject) || input.nextClean()!=0) throw AirError.invalid();
            return (JSONObject)obj;
        } catch (Exception e) { throw AirError.invalid(); }
    }

    static boolean retryPacked(JSONObject payload) {
        String c=payload.optString("code");
        return "invalid_format".equals(c) || "unsupported_encoding".equals(c) ||
                "invalid_request".equals(c) || "invalid_msgpack".equals(c);
    }

    private static boolean unit(Object raw,int channel) {
        if (raw==null || raw==JSONObject.NULL || "".equals(raw)) return true;
        if (!(raw instanceof String)) return false;
        String value=((String)raw).toLowerCase(Locale.ROOT).replace('µ','u').replace('μ','u')
                .replace("³","3").replace("^3","3").replaceAll("\\s+","");
        if (channel<=1) return value.equals("ug/m3");
        if (channel==3) return value.equals("°c") || value.equals("c") || value.equals("℃");
        if (channel==4) return value.equals("%") || value.equals("%rh") || value.equals("rh%");
        return value.equals(UNITS[channel]);
    }

    static boolean valid(int index, Object value) {
        if (!(value instanceof Number)) return false;
        double n=((Number)value).doubleValue();
        return Double.isFinite(n) && Math.abs(n)<=1e9 && (n>=0 || index==3) && (index!=4 || n<=100);
    }

    private static Object first(Object... candidates) {
        for (Object v:candidates) if (v!=null && v!=JSONObject.NULL && !"".equals(v)) return v;
        return "";
    }

    static JSONObject sample(JSONObject obj,String id,long at) throws Exception {
        Object code=obj.opt("code");
        if ((obj.has("request_id") && !id.equals(obj.opt("request_id"))) ||
                (obj.has("code") && !"ok".equals(code) && !(code instanceof Number && ((Number)code).doubleValue()==0)) ||
                Boolean.FALSE.equals(obj.opt("ok")) || Boolean.FALSE.equals(obj.opt("success"))) throw AirError.invalid();
        JSONObject state=obj.optJSONObject("data");
        if (state==null) state=obj;
        JSONObject identity=state.optJSONObject("identity"), sensors=state.optJSONObject("sensors");
        if (identity==null) identity=state;
        String hardware=device(first(identity.opt("device_id"),identity.opt("mac"),state.opt("device_id"),state.opt("mac")));
        String label=name(first(state.opt("name"),identity.opt("name")));
        JSONArray readings=new JSONArray();
        boolean known=false;
        for (int i=0;i<IDS.length;i++) {
            String field=IDS[i];
            JSONObject item=sensors==null ? null : sensors.optJSONObject(field);
            known |= item!=null || state.has(field);
            Object value=item==null ? state.opt(field) : item.opt("value");
            Object flag=item==null ? state.opt("sensor_valid") : item.opt("valid");
            readings.put(Boolean.TRUE.equals(flag) && valid(i,value) && (item==null || unit(item.opt("unit"),i))
                    ? value : JSONObject.NULL);
        }
        if (!known) throw AirError.invalid();
        return new JSONObject().put("at",at).put("device",hardware).put("name",label)
                .put("source","lan").put("values",readings);
    }

    /** Bounded, big-endian MessagePack subset used by sensor firmware. */
    private static final class Pack {
        private final ByteBuffer in;
        private int remaining=32768;
        Pack(byte[] bytes) { in=ByteBuffer.wrap(bytes); }

        JSONObject parse() throws Exception {
            Object result=read(0);
            if (!(result instanceof JSONObject) || in.hasRemaining()) throw AirError.invalid();
            return (JSONObject)result;
        }
        private int size(int width) throws AirError {
            int n=width==1 ? in.get()&255 : width==2 ? in.getShort()&65535 : in.getInt();
            if (n<0 || n>in.remaining()) throw AirError.invalid();
            return n;
        }
        private String string(int n) throws Exception {
            if (n>in.remaining()) throw AirError.invalid();
            ByteBuffer slice=in.slice();
            slice.limit(n);
            in.position(in.position()+n);
            return StandardCharsets.UTF_8.newDecoder().decode(slice).toString();
        }
        private Object group(int n,boolean map,int depth) throws Exception {
            if (n>remaining || n>in.remaining()) throw AirError.invalid();
            if (map) {
                JSONObject result=new JSONObject();
                for (int i=0;i<n;i++) {
                    Object key=read(depth+1);
                    if (!(key instanceof String) || result.has((String)key)) throw AirError.invalid();
                    result.put((String)key,read(depth+1));
                }
                return result;
            }
            JSONArray values=new JSONArray();
            for (int i=0;i<n;i++) values.put(read(depth+1));
            return values;
        }
        private Object read(int depth) throws Exception {
            if (--remaining<0 || depth>20) throw AirError.invalid();
            int tag=in.get()&255;
            if (tag<128) return tag;
            if (tag>=224) return tag-256;
            if (tag<160) return group(tag&15,tag<144,depth);
            if (tag<192) return string(tag&31);
            switch (tag) {
                case 192: return JSONObject.NULL;
                case 194: return false;
                case 195: return true;
                case 196: case 197: case 198:
                    int length=size(1<<(tag-196)); in.position(in.position()+length); return JSONObject.NULL;
                case 202: float f=in.getFloat(); return Float.isFinite(f)?f:JSONObject.NULL;
                case 203: double d=in.getDouble(); return Double.isFinite(d)?d:JSONObject.NULL;
                case 204: return in.get()&255;
                case 205: return in.getShort()&65535;
                case 206: return in.getInt()&0xffffffffL;
                case 207:
                    long positive=in.getLong();
                    if (positive<0) throw AirError.invalid();
                    return positive;
                case 208: return in.get();
                case 209: return in.getShort();
                case 210: return in.getInt();
                case 211: return in.getLong();
                case 217: case 218: case 219: return string(size(1<<(tag-217)));
                case 220: case 221: case 222: case 223: return group(size(tag%2==0?2:4),tag>=222,depth);
                default: throw AirError.invalid();
            }
        }
    }
}
