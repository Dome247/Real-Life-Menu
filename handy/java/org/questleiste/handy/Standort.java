package org.questleiste.handy;

import android.Manifest;
import android.content.Context;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.os.Bundle;
import android.os.Looper;

/** Meldet den eigenen Standort, nur solange die Karte zu sehen ist und der Nutzer es eingeschaltet und erlaubt hat. Gespeichert wird er nirgends. */
final class Standort implements LocationListener {
    interface Ziel { void ort(double lat, double lon, float genau); }
    private final Context c;
    private final Ziel ziel;
    private final Runnable aus;
    private final LocationManager lm;
    private boolean gewuenscht, vorn, laeuft;
    private Location letzter;

    /** aus wird gerufen, wenn der Standort am Handy ganz abgeschaltet ist. */
    Standort(Context c, Ziel ziel, Runnable aus) { this.c = c; this.ziel = ziel; this.aus = aus; lm = (LocationManager) c.getSystemService(Context.LOCATION_SERVICE); }
    void wunsch(boolean an) { gewuenscht = an; stelle(); }
    void vorn(boolean ja) { vorn = ja; stelle(); }
    private void stelle() {
        boolean soll = gewuenscht && vorn && lm != null && Quellen.darf(c, Manifest.permission.ACCESS_COARSE_LOCATION);
        if (soll == laeuft) return;
        if (!soll) { lm.removeUpdates(this); laeuft = false; letzter = null; return; }
        boolean einer = false;
        for (String p : new String[] {LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER}) {
            try {
                if (!lm.getAllProviders().contains(p)) continue;
                lm.requestLocationUpdates(p, 2000, 3, this, Looper.getMainLooper()); laeuft = true;
                if (!lm.isProviderEnabled(p)) continue;
                einer = true; Location l = lm.getLastKnownLocation(p);
                if (l != null && Math.abs(System.currentTimeMillis() - l.getTime()) < 120_000) onLocationChanged(l);
            } catch (SecurityException | IllegalArgumentException e) { /* nur ungefähr erlaubt, dann genügt der andere */ }
        }
        if (!einer) aus.run();
    }
    @Override public void onLocationChanged(Location l) {
        // Eine viel ungenauere Meldung verdrängt keine frische genaue.
        if (letzter != null && l.getTime() - letzter.getTime() < 10_000 && l.getAccuracy() > letzter.getAccuracy() * 1.5f) return;
        letzter = l; ziel.ort(l.getLatitude(), l.getLongitude(), l.getAccuracy());
    }
    @Override public void onStatusChanged(String p, int s, Bundle b) { }
    @Override public void onProviderEnabled(String p) { }
    @Override public void onProviderDisabled(String p) { }
}
