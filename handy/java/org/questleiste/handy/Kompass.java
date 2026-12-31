package org.questleiste.handy;

import android.app.Activity;
import android.content.Context;
import android.hardware.GeomagneticField;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.view.Surface;

/** Meldet, in welche Himmelsrichtung das Handy zeigt, solange die Minimap zu sehen ist. Braucht keine Erlaubnis und keinen Standort. */
final class Kompass implements SensorEventListener {
    interface Ziel { void richtung(int grad); }
    private final Activity fenster;
    private final Ziel ziel, genau;
    private final SensorManager sensoren;
    private boolean gewuenscht, vorn, laeuft;
    private float abweichung;
    private double ost, nord;   // gleitender Mittelwert, sonst zittert die Karte
    private int stufe = SensorManager.SENSOR_STATUS_ACCURACY_HIGH, sicher = -1, zweifel;
    private int gemeldet = -999;
    private long zuletzt;

    /** genau bekommt 1, wenn die Richtung stimmt, und 0, wenn der Sensor sich nicht sicher ist. */
    Kompass(Activity fenster, Ziel ziel, Ziel genau) { this.fenster = fenster; this.ziel = ziel; this.genau = genau; sensoren = (SensorManager) fenster.getSystemService(Context.SENSOR_SERVICE); }

    /** Magnetisch und geografisch Nord liegen je nach Gegend auseinander, dafür reicht der Startort. */
    void wunsch(boolean an, double lat, double lon) {
        gewuenscht = an;
        abweichung = lat == 0 && lon == 0 ? 0 : new GeomagneticField((float) lat, (float) lon, 0, System.currentTimeMillis()).getDeclination();
        gemeldet = -999; stelle();
    }
    void vorn(boolean ja) { vorn = ja; stelle(); }
    private void stelle() {
        boolean soll = gewuenscht && vorn;
        if (soll == laeuft || sensoren == null) return;
        if (!soll) { sensoren.unregisterListener(this); laeuft = false; return; }
        Sensor s = sensoren.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR);
        if (s == null) s = sensoren.getDefaultSensor(Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR);
        ost = nord = 0; sicher = -1; zweifel = 0;
        laeuft = s != null && sensoren.registerListener(this, s, SensorManager.SENSOR_DELAY_UI);
    }
    /** Himmelsrichtung in Grad. r dreht vom Gerät zur Welt (Ost, Nord, oben), lage ist die Drehung des Bildschirms. */
    static double grad(float[] r, int lage) {
        // Oben am Bildschirm und die Rückseite zeigen beide nach vorn. Flach gehalten zählt die Oberkante, aufrecht die Rückseite.
        int achse = lage == Surface.ROTATION_90 || lage == Surface.ROTATION_270 ? 0 : 1, um = lage == Surface.ROTATION_270 || lage == Surface.ROTATION_180 ? -1 : 1;
        double ost = um * r[achse] - r[2], nord = um * r[3 + achse] - r[5];
        return (Math.toDegrees(Math.atan2(ost, nord)) + 360) % 360;
    }
    @Override public void onSensorChanged(SensorEvent e) {
        if (System.currentTimeMillis() - zuletzt < 50) return;
        float[] r = new float[9]; SensorManager.getRotationMatrixFromVector(r, e.values);
        double roh = Math.toRadians(grad(r, fenster.getWindowManager().getDefaultDisplay().getRotation()) + abweichung);
        double alt = ost == 0 && nord == 0 ? 0 : .6; ost = ost * alt + Math.sin(roh) * (1 - alt); nord = nord * alt + Math.cos(roh) * (1 - alt);
        // Der fünfte Wert ist die geschätzte Abweichung im Bogenmaß. Fehlt er, zählt die Stufe, die Android meldet.
        boolean gut = e.values.length > 4 && e.values[4] >= 0 ? e.values[4] < .6 : stufe != SensorManager.SENSOR_STATUS_UNRELIABLE && stufe != SensorManager.SENSOR_STATUS_ACCURACY_LOW;
        zweifel = gut ? 0 : zweifel + 1; int jetzt = gut ? 1 : zweifel > 20 ? 0 : sicher; if (jetzt != sicher) { sicher = jetzt; genau.richtung(jetzt); }
        int g = (int) Math.round(Math.toDegrees(Math.atan2(ost, nord)) + 720) % 360;
        int weg = Math.abs(g - gemeldet) % 360;
        if (Math.min(weg, 360 - weg) < 2 && gemeldet >= 0) return;
        gemeldet = g; zuletzt = System.currentTimeMillis(); ziel.richtung(g);
    }
    @Override public void onAccuracyChanged(Sensor s, int neu) { stufe = neu; }
}
