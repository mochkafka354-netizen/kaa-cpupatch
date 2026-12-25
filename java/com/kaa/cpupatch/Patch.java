package com.kaa.cpupatch;

import android.app.Activity;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.lang.reflect.Field;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

// Dijalankan di dalam proses Pengaturan. Setiap 700ms mencari baris "CPU"
// lalu mengganti nilainya dengan nama dari debug.kaaspoofer.chipset.
public final class Patch {
    private static Handler handler;
    private static String cachedName = "";
    private static long cachedAt = 0;

    public static void start() {
        Thread t = new Thread(new Runnable() {
            public void run() {
                try {
                    Thread.sleep(3000); // tunggu main looper siap
                } catch (InterruptedException e) {
                    return;
                }
                handler = new Handler(Looper.getMainLooper());
                handler.post(tick);
            }
        });
        t.setDaemon(true);
        t.start();
    }

    private static final Runnable tick = new Runnable() {
        public void run() {
            try {
                apply();
            } catch (Throwable ignored) {
            }
            if (handler != null) handler.postDelayed(this, 700);
        }
    };

    private static void apply() throws Exception {
        String name = chipName();
        if (name.isEmpty()) return;
        for (View root : rootViews()) patchTree(root, name);
    }

    private static String chipName() {
        long now = System.currentTimeMillis();
        if (now - cachedAt < 3000) return cachedName;
        cachedAt = now;
        String out = "";
        try {
            Process p = Runtime.getRuntime().exec(new String[]{"getprop", "debug.kaaspoofer.chipset"});
            BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()));
            String line = r.readLine();
            if (line != null) out = line.trim();
            r.close();
        } catch (Throwable ignored) {
        }
        cachedName = out;
        return out;
    }

    // Ambil decor view dari semua Activity yang sedang hidup.
    // Memakai reflection ke ActivityThread (API tidak publik), jadi bisa gagal di ROM tertentu.
    private static List<View> rootViews() throws Exception {
        List<View> out = new ArrayList<View>();
        Class<?> at = Class.forName("android.app.ActivityThread");
        Object thread = at.getMethod("currentActivityThread").invoke(null);
        Field f = at.getDeclaredField("mActivities");
        f.setAccessible(true);
        Map<?, ?> map = (Map<?, ?>) f.get(thread);
        if (map == null) return out;
        for (Object rec : map.values()) {
            Field af = rec.getClass().getDeclaredField("activity");
            af.setAccessible(true);
            Object act = af.get(rec);
            if (act instanceof Activity) {
                View d = ((Activity) act).getWindow().getDecorView();
                if (d != null) out.add(d);
            }
        }
        return out;
    }

    private static void patchTree(View v, String name) {
        if (!(v instanceof ViewGroup)) return;
        ViewGroup g = (ViewGroup) v;
        for (int i = 0; i < g.getChildCount(); i++) {
            View c = g.getChildAt(i);
            if (c instanceof TextView && "CPU".equals(text((TextView) c))) {
                ViewGroup scope = g;
                if (g.getParent() instanceof ViewGroup) scope = (ViewGroup) g.getParent();
                replaceValues(scope, (TextView) c, name);
            }
            patchTree(c, name);
        }
    }

    private static void replaceValues(View v, TextView label, String name) {
        if (v instanceof TextView) {
            TextView tv = (TextView) v;
            if (tv == label) return;
            String t = text(tv);
            if (looksLikeChip(t) && !t.equals(name)) tv.setText(name);
            return;
        }
        if (v instanceof ViewGroup) {
            ViewGroup g = (ViewGroup) v;
            for (int i = 0; i < g.getChildCount(); i++) replaceValues(g.getChildAt(i), label, name);
        }
    }

    private static boolean looksLikeChip(String t) {
        return t.startsWith("Helio") || t.startsWith("Dimensity") || t.startsWith("Snapdragon")
                || t.startsWith("MediaTek") || t.startsWith("Kirin") || t.startsWith("Exynos");
    }

    private static String text(TextView tv) {
        CharSequence cs = tv.getText();
        return cs == null ? "" : cs.toString().trim();
    }
}
