package com.skyline.daikinair;

import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import org.json.JSONArray;

final class Sqlite extends SQLiteOpenHelper implements AirStore.Sql {
    private SQLiteDatabase creating;
    Sqlite(Context context) { super(context.getApplicationContext(),"skyline-air.db",null,1); }
    @Override public void onCreate(SQLiteDatabase db) {
        creating=db;
        try { AirStore.schema(this); }
        catch (Exception e) { throw new IllegalStateException("storage"); }
        finally { creating=null; }
    }
    @Override public void onUpgrade(SQLiteDatabase db,int before,int after) {
        throw new IllegalStateException("Unsupported storage version");
    }
    private SQLiteDatabase writer() { return creating==null ? getWritableDatabase() : creating; }
    @Override public void begin() { writer().beginTransaction(); }
    @Override public void end(boolean commit) {
        SQLiteDatabase db=writer();
        try { if (commit) db.setTransactionSuccessful(); }
        finally { db.endTransaction(); }
    }
    @Override public void run(String statement,Object... args) { writer().execSQL(statement,args); }
    @Override public JSONArray rows(String query,Object... args) throws Exception {
        String[] params=new String[args.length];
        for (int i=0;i<args.length;i++) params[i]=String.valueOf(args[i]);
        JSONArray result=new JSONArray();
        try (Cursor cursor=writer().rawQuery(query,params)) {
            while (cursor.moveToNext()) {
                JSONArray row=new JSONArray();
                for (int i=0;i<cursor.getColumnCount();i++) {
                    switch (cursor.getType(i)) {
                        case Cursor.FIELD_TYPE_INTEGER: row.put(cursor.getLong(i)); break;
                        case Cursor.FIELD_TYPE_FLOAT: row.put(cursor.getDouble(i)); break;
                        case Cursor.FIELD_TYPE_STRING: row.put(cursor.getString(i)); break;
                        default: throw AirError.invalid();
                    }
                }
                result.put(row);
            }
        }
        return result;
    }
}
