package org.questleiste.handy;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import java.io.File;
import java.io.FileNotFoundException;

/** Hier legt die Kamera-App ihr Foto ab. Nur sie bekommt den Zugriff und nur für diese eine Datei, deshalb braucht die App selbst keine Erlaubnis. */
public final class Kamera extends ContentProvider {
    static final Uri ZIEL = Uri.parse("content://org.questleiste.handy.kamera/foto.jpg");
    static File datei(Context c) { return new File(c.getCacheDir(), "kamera.jpg"); }

    @Override public ParcelFileDescriptor openFile(Uri uri, String modus) throws FileNotFoundException {
        if (!ZIEL.equals(uri)) throw new FileNotFoundException();
        return ParcelFileDescriptor.open(datei(getContext()), ParcelFileDescriptor.parseMode(modus));
    }
    @Override public boolean onCreate() { return true; }
    @Override public String getType(Uri uri) { return "image/jpeg"; }
    @Override public Cursor query(Uri u, String[] p, String s, String[] a, String o) { return null; }
    @Override public Uri insert(Uri u, ContentValues v) { return null; }
    @Override public int delete(Uri u, String s, String[] a) { return 0; }
    @Override public int update(Uri u, ContentValues v, String s, String[] a) { return 0; }
}
