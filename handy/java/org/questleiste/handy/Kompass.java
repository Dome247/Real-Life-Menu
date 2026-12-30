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
    private final Ziel ziel;
    private final SensorManager sensoren;
    private boolean gewuenscht, vorn, laeuft;
    private float abweichung;
    private int gemeldet = -999;
    private long zuletzt;

    Kompass(Activity fenster, Ziel ziel) { this.fenster = fenster; this.ziel = ziel; sensoren = (SensorManager) fenster.getSystemService(Context.SENSOR_SERVICE); }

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
        int g = (int) Math.round(grad(r, fenster.getWindowManager().getDefaultDisplay().getRotation()) + abweichung + 360) % 360;
        int weg = Math.abs(g - gemeldet) % 360;
        if (Math.min(weg, 360 - weg) < 2 && gemeldet >= 0) return;
        gemeldet = g; zuletzt = System.currentTimeMillis(); ziel.richtung(g);
    }
    @Override public void onAccuracyChanged(Sensor s, int genau) { }
}
