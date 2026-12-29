package com.mfxnan.misiku;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Spinner;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** MISI·KU Android: banyak bot sekaligus, tiap bot cookie+proxy sendiri. */
public class MainActivity extends Activity implements RunService.LogListener {

    private static final int ORANGE = Color.parseColor("#F97316");
    private static final int PURPLE = Color.parseColor("#A855F7");
    private static final int BG = Color.parseColor("#FFF7ED");
    private static final int CARD = Color.WHITE;
    private static final int INK = Color.parseColor("#1F2937");
    private static final int DIM = Color.parseColor("#6B7280");
    private static final int OK = Color.parseColor("#16A34A");
    private static final int BAD = Color.parseColor("#DC2626");

    private SharedPreferences prefs;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final List<JSONObject> bots = new ArrayList<>();
    private final Map<String, StringBuilder> logs = new HashMap<>();
    private final Map<String, int[]> stats = new HashMap<>(); // done,feedback,fail,skip
    private final Map<String, String> states = new HashMap<>();
    private String selectedId = null;

    private LinearLayout botList;
    private TextView logView;
    private TextView statsView;
    private ScrollView logScroll;
    private EditText targetIn, delayIn, restEveryIn, restMinutesIn, proxiesIn;
    private Spinner modeSpinner;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences("misiku", MODE_PRIVATE);
        installCrashHandler();
        if (android.os.Build.VERSION.SDK_INT >= 33
                && checkSelfPermission(
                        android.Manifest.permission.POST_NOTIFICATIONS)
                        != android.content.pm.PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{
                    android.Manifest.permission.POST_NOTIFICATIONS}, 1);
        }
        loadBots();
        RunService.listener = this;
        setContentView(buildUi());
        refreshBotList();
        showSelectedLog();
        String crash = prefs.getString("last_crash", "");
        if (!crash.isEmpty() && selectedId != null) {
            onLog(selectedId, "[crash sebelumnya] " + crash);
            prefs.edit().remove("last_crash").apply();
        }
    }

    private void installCrashHandler() {
        final Thread.UncaughtExceptionHandler prev =
                Thread.getDefaultUncaughtExceptionHandler();
        Thread.setDefaultUncaughtExceptionHandler((t, e) -> {
            try {
                StringBuilder sb = new StringBuilder();
                sb.append(e);
                for (StackTraceElement el : e.getStackTrace()) {
                    sb.append("\n    at ").append(el);
                    if (sb.length() > 1500) break;
                }
                getSharedPreferences("misiku", MODE_PRIVATE).edit()
                        .putString("last_crash", sb.toString()).commit();
            } catch (Throwable ignored) {
            }
            if (prev != null) prev.uncaughtException(t, e);
        });
    }

    @Override
    protected void onDestroy() {
        if (RunService.listener == this) RunService.listener = null;
        super.onDestroy();
    }

    // ---------------------------------------------------------------- UI
    private View buildUi() {
        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(BG);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(16), dp(16), dp(16), dp(24));
        scroll.addView(root);

        TextView title = text("MISI·KU", 28, Color.WHITE, true);
        TextView subtitle = text("Panel misi Instagram · banyak bot sekaligus",
                13, Color.WHITE, false);
        LinearLayout header = new LinearLayout(this);
        header.setOrientation(LinearLayout.VERTICAL);
        header.setPadding(dp(18), dp(16), dp(18), dp(16));
        GradientDrawable grad = new GradientDrawable(
                GradientDrawable.Orientation.LEFT_RIGHT,
                new int[]{ORANGE, PURPLE});
        grad.setCornerRadius(dp(18));
        header.setBackground(grad);
        header.addView(title);
        header.addView(subtitle);
        root.addView(header);

        root.addView(section("Bot / akun"));
        botList = new LinearLayout(this);
        botList.setOrientation(LinearLayout.VERTICAL);
        root.addView(botList);

        LinearLayout row = new LinearLayout(this);
        row.addView(button("+ Tambah bot", ORANGE, v -> editBot(null)),
                weight());
        row.addView(button("▶ Jalankan semua", OK, v -> {
            saveSettings();
            for (JSONObject bot : bots) startBot(bot);
        }), weight());
        row.addView(button("■ Stop semua", BAD, v -> {
            Intent i = new Intent(this, RunService.class);
            i.setAction("STOP_ALL");
            try {
                startService(i);
            } catch (Throwable ignored) {
            }
        }), weight());
        root.addView(row);
        root.addView(text("Maks " + RunService.MAX_CONCURRENT
                + " bot jalan bersamaan, sisanya antre. Tiap bot proxy "
                + "sendiri dari pool.", 12, DIM, false));

        root.addView(section("Pengaturan (semua bot)"));
        LinearLayout settings = card();
        targetIn = field(settings, "Target harian (0 = tanpa batas)",
                prefs.getString("target", "0"), true);
        delayIn = field(settings, "Jeda antar tugas detik (0 = acak 12-18)",
                prefs.getString("delay", "0"), true);
        restEveryIn = field(settings, "Istirahat tiap berapa task",
                prefs.getString("rest_every", "5"), true);
        restMinutesIn = field(settings, "Lama istirahat (menit)",
                prefs.getString("rest_minutes", "10"), true);
        settings.addView(text("Jenis tugas", 12, DIM, false));
        modeSpinner = new Spinner(this);
        modeSpinner.setAdapter(new ArrayAdapter<>(this,
                android.R.layout.simple_spinner_dropdown_item,
                new String[]{"follow + like", "follow saja", "like saja"}));
        modeSpinner.setSelection(prefs.getInt("mode", 0));
        settings.addView(modeSpinner);
        root.addView(settings);

        root.addView(section("Proxy pool (satu baris satu proxy)"));
        LinearLayout proxyCard = card();
        proxiesIn = new EditText(this);
        proxiesIn.setHint("ip:port:user:pass\nsocks5://ip:port\n"
                + "http://user:pass@ip:port");
        proxiesIn.setMinLines(3);
        proxiesIn.setText(prefs.getString("proxies", ""));
        proxyCard.addView(proxiesIn);
        proxyCard.addView(text("Satu proxy hanya untuk satu bot. Proxy gagal "
                + "istirahat 30 menit lalu bot pindah proxy berikutnya. "
                + "Kosongkan untuk jalan langsung.", 12, DIM, false));
        root.addView(proxyCard);

        root.addView(section("Statistik & log bot terpilih"));
        statsView = text("—", 14, INK, true);
        root.addView(statsView);
        logView = text("", 11, INK, false);
        logView.setTypeface(Typeface.MONOSPACE);
        logScroll = new ScrollView(this);
        logScroll.setBackground(cardBg());
        logScroll.setPadding(dp(10), dp(10), dp(10), dp(10));
        logScroll.addView(logView);
        root.addView(logScroll, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(260)));
        root.addView(button("📋 Copy log bot ini", PURPLE, v -> {
            ClipboardManager cm = (ClipboardManager)
                    getSystemService(CLIPBOARD_SERVICE);
            StringBuilder sb = logs.get(selectedId);
            cm.setPrimaryClip(ClipData.newPlainText("log",
                    sb == null ? "" : sb.toString()));
        }));
        return scroll;
    }

    private void refreshBotList() {
        botList.removeAllViews();
        if (bots.isEmpty()) {
            botList.addView(text("Belum ada bot. Tekan + Tambah bot, lalu "
                    + "tempel cookie platform + Instagram bot itu.",
                    13, DIM, false));
        }
        for (JSONObject bot : bots) {
            String id = bot.optString("id");
            String name = bot.optString("name", "Bot " + id);
            String state = states.getOrDefault(id,
                    RunService.isRunning(id) ? "berjalan" : "berhenti");
            int[] s = stats.getOrDefault(id, new int[4]);
            LinearLayout card = card();
            TextView head = text((id.equals(selectedId) ? "● " : "○ ")
                    + name + "  ·  " + state, 16, INK, true);
            card.addView(head);
            card.addView(text("selesai " + s[0] + " · feedback " + s[1]
                    + " · gagal " + s[2] + " · skip " + s[3], 12, DIM, false));
            LinearLayout row = new LinearLayout(this);
            boolean running = RunService.isRunning(id)
                    || "antre (maks 3 bot)".equals(state);
            row.addView(button(running ? "■ Stop" : "▶ Jalankan",
                    running ? BAD : OK, v -> {
                        if (running) stopBot(id);
                        else {
                            saveSettings();
                            startBot(bot);
                        }
                    }), weight());
            row.addView(button("✎ Edit", PURPLE, v -> editBot(bot)), weight());
            row.addView(button("🗑 Hapus", DIM, v -> {
                bots.remove(bot);
                saveBots();
                refreshBotList();
            }), weight());
            card.addView(row);
            card.setOnClickListener(v -> {
                selectedId = id;
                refreshBotList();
                showSelectedLog();
            });
            botList.addView(card);
        }
    }

    private void editBot(JSONObject existing) {
        LinearLayout form = new LinearLayout(this);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setPadding(dp(20), dp(8), dp(20), dp(8));
        EditText name = dialogField(form, "Nama bot",
                existing == null ? "" : existing.optString("name"));
        EditText pr = dialogField(form, "Cookie platform (token=...; door=...)",
                existing == null ? "" : existing.optString("pr"));
        EditText ig = dialogField(form,
                "Cookie Instagram (sessionid=...; ds_user_id=...)",
                existing == null ? "" : existing.optString("ig"));
        new AlertDialog.Builder(this)
                .setTitle(existing == null ? "Tambah bot" : "Edit bot")
                .setView(form)
                .setPositiveButton("Simpan", (d, w) -> {
                    try {
                        JSONObject bot = existing == null
                                ? new JSONObject() : existing;
                        if (existing == null) {
                            bot.put("id", String.valueOf(
                                    System.currentTimeMillis() % 100000000));
                            bots.add(bot);
                        }
                        bot.put("name", name.getText().toString().trim()
                                .isEmpty() ? "Bot " + bot.optString("id")
                                : name.getText().toString().trim());
                        bot.put("pr", pr.getText().toString().trim());
                        bot.put("ig", ig.getText().toString().trim());
                        selectedId = bot.optString("id");
                        saveBots();
                        refreshBotList();
                        showSelectedLog();
                    } catch (Exception ignored) {
                    }
                })
                .setNegativeButton("Batal", null)
                .show();
    }

    // ------------------------------------------------------------ actions
    private void startBot(JSONObject bot) {
        Intent i = new Intent(this, RunService.class);
        i.putExtra("bot_id", bot.optString("id"));
        i.putExtra("pr_cookie", bot.optString("pr"));
        i.putExtra("ig_cookie", bot.optString("ig"));
        i.putExtra("daily_target", parseInt(targetIn, 0));
        i.putExtra("task_delay", parseDouble(delayIn, 0));
        i.putExtra("rest_every", parseInt(restEveryIn, 5));
        i.putExtra("rest_minutes", parseDouble(restMinutesIn, 10));
        String[] modes = {"both", "follow", "like"};
        i.putExtra("task_mode", modes[modeSpinner.getSelectedItemPosition()]);
        i.putExtra("proxies", proxiesIn.getText().toString());
        i.putExtra("single_proxy", "");
        states.put(bot.optString("id"), "menyiapkan…");
        try {
            if (android.os.Build.VERSION.SDK_INT >= 26) {
                startForegroundService(i);
            } else {
                startService(i);
            }
        } catch (Throwable e) {
            states.put(bot.optString("id"), "berhenti");
            onLog(bot.optString("id"),
                    "[fail] gagal menjalankan bot: " + e);
        }
        refreshBotList();
    }

    private void stopBot(String id) {
        Intent i = new Intent(this, RunService.class);
        i.setAction("STOP");
        i.putExtra("bot_id", id);
        try {
            startService(i);
        } catch (Throwable e) {
            onLog(id, "[fail] gagal stop bot: " + e);
        }
        states.put(id, "menghentikan…");
        refreshBotList();
    }

    @Override
    public void onLog(String botId, String line) {
        handler.post(() -> {
            StringBuilder sb = logs.computeIfAbsent(botId,
                    k -> new StringBuilder());
            sb.append(line).append('\n');
            if (sb.length() > 60000) {
                sb.delete(0, sb.length() - 60000);
            }
            int[] s = stats.computeIfAbsent(botId, k -> new int[4]);
            if (line.contains("] selesai (")) s[0]++;
            else if (line.startsWith("[feedback]")) s[1]++;
            else if (line.startsWith("[fail]")) s[2]++;
            else if (line.startsWith("[skip]")) s[3]++;
            if (botId.equals(selectedId)) showSelectedLog();
            refreshBotList();
        });
    }

    @Override
    public void onState(String botId, String state) {
        handler.post(() -> {
            states.put(botId, state);
            refreshBotList();
        });
    }

    private void showSelectedLog() {
        if (selectedId == null && !bots.isEmpty()) {
            selectedId = bots.get(0).optString("id");
        }
        int[] s = stats.getOrDefault(selectedId, new int[4]);
        statsView.setText("Selesai " + s[0] + " · Feedback " + s[1]
                + " · Gagal " + s[2] + " · Skip " + s[3]);
        StringBuilder sb = logs.get(selectedId);
        logView.setText(sb == null ? "(belum ada log)" : sb.toString());
        logScroll.post(() -> logScroll.fullScroll(View.FOCUS_DOWN));
    }

    // ------------------------------------------------------------- storage
    private void loadBots() {
        try {
            JSONArray arr = new JSONArray(prefs.getString("bots", "[]"));
            for (int i = 0; i < arr.length(); i++) {
                bots.add(arr.getJSONObject(i));
            }
        } catch (Exception ignored) {
        }
        if (!bots.isEmpty()) selectedId = bots.get(0).optString("id");
    }

    private void saveBots() {
        JSONArray arr = new JSONArray();
        for (JSONObject bot : bots) arr.put(bot);
        prefs.edit().putString("bots", arr.toString()).apply();
    }

    private void saveSettings() {
        prefs.edit()
                .putString("target", targetIn.getText().toString())
                .putString("delay", delayIn.getText().toString())
                .putString("rest_every", restEveryIn.getText().toString())
                .putString("rest_minutes", restMinutesIn.getText().toString())
                .putString("proxies", proxiesIn.getText().toString())
                .putInt("mode", modeSpinner.getSelectedItemPosition())
                .apply();
    }

    // ------------------------------------------------------------- helpers
    private int dp(int v) {
        return (int) (v * getResources().getDisplayMetrics().density);
    }

    private TextView text(String s, int size, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(size);
        t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.DEFAULT_BOLD);
        return t;
    }

    private TextView section(String s) {
        TextView t = text(s, 15, INK, true);
        t.setPadding(0, dp(18), 0, dp(8));
        return t;
    }

    private GradientDrawable cardBg() {
        GradientDrawable g = new GradientDrawable();
        g.setColor(CARD);
        g.setCornerRadius(dp(14));
        g.setStroke(dp(1), Color.parseColor("#FED7AA"));
        return g;
    }

    private LinearLayout card() {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(dp(14), dp(12), dp(14), dp(12));
        c.setBackground(cardBg());
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.bottomMargin = dp(10);
        c.setLayoutParams(lp);
        return c;
    }

    private Button button(String label, int color, View.OnClickListener cb) {
        Button b = new Button(this);
        b.setText(label);
        b.setTextColor(Color.WHITE);
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp(12));
        b.setBackground(g);
        b.setOnClickListener(cb);
        return b;
    }

    private LinearLayout.LayoutParams weight() {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        lp.setMargins(dp(3), dp(4), dp(3), dp(4));
        return lp;
    }

    private EditText field(LinearLayout parent, String label, String value,
                           boolean numeric) {
        parent.addView(text(label, 12, DIM, false));
        EditText e = new EditText(this);
        e.setText(value);
        if (numeric) {
            e.setInputType(InputType.TYPE_CLASS_NUMBER
                    | InputType.TYPE_NUMBER_FLAG_DECIMAL);
        }
        parent.addView(e);
        return e;
    }

    private EditText dialogField(LinearLayout parent, String label,
                                 String value) {
        parent.addView(text(label, 12, DIM, false));
        EditText e = new EditText(this);
        e.setText(value);
        e.setMinLines(2);
        parent.addView(e);
        return e;
    }

    private int parseInt(EditText e, int fallback) {
        try {
            return Integer.parseInt(e.getText().toString().trim());
        } catch (Exception ex) {
            return fallback;
        }
    }

    private double parseDouble(EditText e, double fallback) {
        try {
            return Double.parseDouble(e.getText().toString().trim());
        } catch (Exception ex) {
            return fallback;
        }
    }
}
