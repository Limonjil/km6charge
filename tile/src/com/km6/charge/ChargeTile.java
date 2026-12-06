package com.km6.charge;

import android.content.Context;
import android.graphics.drawable.Icon;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.FileWriter;

/**
 * QS tile for the km6charge module. It never spawns su: the module daemon is
 * already root, so the tile drops "cmd" into its own external files dir and
 * reads back the "state" the daemon publishes there. No prompt, no toast.
 */
public class ChargeTile extends TileService {
    static final String KEY = "tran_charge_mode";
    static final String[] NAMES = {"", "Сверхбыстрая", "Умная", "Низкотемп."};

    private final Handler main = new Handler(Looper.getMainLooper());
    private Thread worker;

    static File chan(Context c) {
        File d = c.getExternalFilesDir(null);
        return d != null ? d : new File(c.getFilesDir(), "chan");
    }

    /** The documented, root-free way in: every app may read this key. */
    static int wish(Context c) {
        int v = Settings.System.getInt(c.getContentResolver(), KEY, 2);
        return v < 1 || v > 3 ? 2 : v;
    }

    /** "level=2 node=2 fast=1 temp=333", or null while the daemon is silent. */
    static String[] state(Context c) {
        File f = new File(chan(c), "state");
        if (!f.isFile()) return null;
        String line = null;
        try (BufferedReader r = new BufferedReader(new FileReader(f))) {
            line = r.readLine();
        } catch (Exception ignored) {
            return null;
        }
        if (line == null) return null;
        int level = -1, node = -1, fast = 0;
        for (String kv : line.trim().split("\\s+")) {
            int eq = kv.indexOf('=');
            if (eq <= 0) continue;
            String k = kv.substring(0, eq), v = kv.substring(eq + 1);
            try {
                if (k.equals("level")) level = Integer.parseInt(v);
                else if (k.equals("node")) node = Integer.parseInt(v);
                else if (k.equals("fast")) fast = Integer.parseInt(v);
            } catch (NumberFormatException ignored) {
            }
        }
        return new String[]{String.valueOf(level), String.valueOf(node), String.valueOf(fast)};
    }

    void show(String[] st, int want) {
        Tile t = getQsTile();
        if (t == null) return;
        int node = st == null ? -1 : Integer.parseInt(st[1]);
        boolean fast = st == null || "1".equals(st[2]);
        String sub;
        if (!fast) {
            sub = "Нужен быстрый адаптер";
            t.setState(Tile.STATE_INACTIVE);
        } else {
            sub = NAMES[want];
            if (st == null) sub += " · служба не отвечает";
            else if (node > 0 && node != want) sub += " · не применено";
            t.setState(want == 2 ? Tile.STATE_INACTIVE : Tile.STATE_ACTIVE);
        }
        t.setLabel("Зарядка");
        t.setSubtitle(sub);
        t.setIcon(Icon.createWithResource(this, R.drawable.ic_charge));
        t.updateTile();
    }

    void refresh() {
        if (worker != null && worker.isAlive()) return;
        worker = new Thread(() -> {
            String[] st = state(this);
            int want = wish(this);
            main.post(() -> show(st, want));
        });
        worker.start();
    }

    void cycle() {
        int next = wish(this) % 3 + 1;
        File f = new File(chan(this), "cmd");
        try (FileWriter w = new FileWriter(f)) {
            w.write(String.valueOf(next));
        } catch (Exception ignored) {
        }
        // показываем «не применено», пока демон не заберёт файл (обычно ≤ 2 с)
        main.post(this::refresh);
        main.postDelayed(this::refresh, 3000);
    }

    @Override
    public void onStartListening() {
        super.onStartListening();
        refresh();
    }

    @Override
    public void onClick() {
        super.onClick();
        Thread t = new Thread(this::cycle);
        t.start();
    }
}
