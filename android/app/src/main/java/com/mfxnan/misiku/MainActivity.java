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
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * MISI·KU Android: sidebar daftar profil bot, tiap bot halaman sendiri
 * dengan statistik dan log khusus bot itu (tidak tercampur).
 */
public class MainActivity extends Activity implements RunService.LogListener {

    private static final int ORANGE = Color.parseColor("#F97316");
    private static final int PURPLE = Color.parseColor("#A855F7");
    private static final int BG = Color.parseColor("#FFF7ED");
    private static final int CARD = Color.WHITE;
    private static final int INK = Color.parseColor("#1F2937");
    private static final int DIM = Color.parseColor("#6B7280");
    private static final int OK = Color.parseColor("#16A34A");
    private static final int BAD = Color.parseColor("#DC2626");
    private static final int SEL = Color.parseColor("#FFEDD5");
    private static final String[] MODE_LABELS =
            {"follow + like", "follow saja", "like saja"};
    private static final String[] MODES = {"both", "follow", "like"};

    private SharedPreferences prefs;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final List<JSONObject> bots = new ArrayList<>();
    /** Log terpisah per bot_id, tidak pernah dicampur. */
    private final Map<String, StringBuilder> logs = new HashMap<>();
    private final Map<String, int[]> stats = new HashMap<>();
    private final Map<String, String> states = new HashMap<>();
    private String selectedId = null;
    private boolean sidebarOpen = true;

    private LinearLayout sidebar;
    private LinearLayout botList;
    private LinearLayout page;
    private TextView pageTitle;
    private TextView pageStatus;
    private TextView statsView;
    private TextView logView;
    private ScrollView logScroll;
    private Button runStopBtn;
    private EditText pageProxyIn;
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
        refreshAll();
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
        FrameLayout frame = new FrameLayout(this);
        frame.setBackgroundColor(BG);

        // ---- halaman bot terpilih (konten utama) ----
        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);

        LinearLayout topbar = new LinearLayout(this);
        topbar.setOrientation(LinearLayout.HORIZONTAL);
        topbar.setGravity(Gravity.CENTER_VERTICAL);
        topbar.setPadding(dp(10), dp(8), dp(14), dp(8));
        GradientDrawable grad = new GradientDrawable(
                GradientDrawable.Orientation.LEFT_RIGHT,
                new int[]{ORANGE, PURPLE});
        topbar.setBackground(grad);
        Button burger = new Button(this);
        burger.setText("☰");
        burger.setTextSize(20);
        burger.setTextColor(Color.WHITE);
        burger.setBackgroundColor(Color.TRANSPARENT);
        burger.setOnClickListener(v -> toggleSidebar());
        topbar.addView(burger);
        LinearLayout titles = new LinearLayout(this);
        titles.setOrientation(LinearLayout.VERTICAL);
        pageTitle = text("MISI·KU", 20, Color.WHITE, true);
        pageStatus = text("pilih bot di sidebar", 12, Color.WHITE, false);
        titles.addView(pageTitle);
        titles.addView(pageStatus);
        topbar.addView(titles);
        content.addView(topbar);

        ScrollView pageScroll = new ScrollView(this);
        page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        page.setPadding(dp(16), dp(14), dp(16), dp(24));
        pageScroll.addView(page);
        content.addView(pageScroll, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f));
        frame.addView(content, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT));

        // ---- sidebar profil bot (bisa disembunyikan) ----
        sidebar = new LinearLayout(this);
        sidebar.setOrientation(LinearLayout.VERTICAL);
        sidebar.setBackgroundColor(Color.WHITE);
        sidebar.setElevation(dp(8));
        ScrollView sideScroll = new ScrollView(this);
        LinearLayout side = new LinearLayout(this);
        side.setOrientation(LinearLayout.VERTICAL);
        side.setPadding(dp(12), dp(14), dp(12), dp(20));
        sideScroll.addView(side);
        sidebar.addView(sideScroll, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f));

        side.addView(text("MISI·KU", 22, ORANGE, true));
        side.addView(text("Profil bot", 12, DIM, false));
        botList = new LinearLayout(this);
        botList.setOrientation(LinearLayout.VERTICAL);
        side.addView(botList);
        side.addView(button("+ Tambah bot", ORANGE, v -> editBot(null)));
        LinearLayout allRow = new LinearLayout(this);
        allRow.addView(button("▶ Semua", OK, v -> {
            saveSettings();
            for (JSONObject bot : bots) startBot(bot);
        }), weight());
        allRow.addView(button("■ Stop semua", BAD, v -> stopAll()),
                weight());
        side.addView(allRow);
        side.addView(text("Maks " + RunService.MAX_CONCURRENT
                + " bot jalan bersamaan, sisanya antre.", 11, DIM, false));

        side.addView(section("Pengaturan (semua bot)"));
        targetIn = field(side, "Target harian (0 = tanpa batas)",
                prefs.getString("target", "0"));
        delayIn = field(side, "Jeda antar tugas detik (0 = acak 12-18)",
                prefs.getString("delay", "0"));
        restEveryIn = field(side, "Istirahat tiap berapa task",
                prefs.getString("rest_every", "5"));
        restMinutesIn = field(side, "Lama istirahat (menit)",
                prefs.getString("rest_minutes", "10"));
        side.addView(text("Jenis tugas bawaan", 12, DIM, false));
        modeSpinner = new Spinner(this);
        modeSpinner.setAdapter(new ArrayAdapter<>(this,
                android.R.layout.simple_spinner_dropdown_item, MODE_LABELS));
        modeSpinner.setSelection(prefs.getInt("mode", 0));
        side.addView(modeSpinner);

        side.addView(section("Proxy pool"));
        proxiesIn = new EditText(this);
        proxiesIn.setHint("ip:port:user:pass\nsocks5://ip:port");
        proxiesIn.setMinLines(3);
        proxiesIn.setText(prefs.getString("proxies", ""));
        side.addView(proxiesIn);
        side.addView(text("Satu proxy hanya untuk satu bot. Proxy gagal "
                + "istirahat 30 menit. Bot juga bisa punya proxy sendiri "
                + "lewat Edit bot.", 11, DIM, false));

        FrameLayout.LayoutParams sideLp = new FrameLayout.LayoutParams(
                dp(264), FrameLayout.LayoutParams.MATCH_PARENT);
        sideLp.gravity = Gravity.START;
        frame.addView(sidebar, sideLp);
        return frame;
    }

    private void toggleSidebar() {
        sidebarOpen = !sidebarOpen;
        sidebar.setVisibility(sidebarOpen ? View.VISIBLE : View.GONE);
    }

    private JSONObject selectedBot() {
        for (JSONObject bot : bots) {
            if (bot.optString("id").equals(selectedId)) return bot;
        }
        return bots.isEmpty() ? null : bots.get(0);
    }

    private void refreshAll() {
        refreshSidebar();
        refreshPage();
    }

    private void refreshSidebar() {
        if (botList == null) return;
        botList.removeAllViews();
        if (bots.isEmpty()) {
            botList.addView(text("Belum ada bot. Tekan + Tambah bot.",
                    13, DIM, false));
        }
        for (JSONObject bot : bots) {
            String id = bot.optString("id");
            String name = bot.optString("name", "Bot " + id);
            String state = stateOf(id);
            boolean running = RunService.isRunning(id)
                    || state.startsWith("antre");
            LinearLayout item = new LinearLayout(this);
            item.setOrientation(LinearLayout.HORIZONTAL);
            item.setGravity(Gravity.CENTER_VERTICAL);
            item.setPadding(dp(10), dp(10), dp(10), dp(10));
            GradientDrawable bg = new GradientDrawable();
            bg.setColor(id.equals(selectedId) ? SEL : CARD);
            bg.setCornerRadius(dp(12));
            bg.setStroke(dp(1), Color.parseColor("#FED7AA"));
            item.setBackground(bg);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.topMargin = dp(8);
            item.setLayoutParams(lp);

            TextView avatar = text(name.isEmpty() ? "?"
                    : name.substring(0, 1).toUpperCase(), 16,
                    Color.WHITE, true);
            avatar.setGravity(Gravity.CENTER);
            GradientDrawable av = new GradientDrawable();
            av.setShape(GradientDrawable.OVAL);
            av.setColor(running ? OK : ORANGE);
            avatar.setBackground(av);
            item.addView(avatar, new LinearLayout.LayoutParams(dp(38), dp(38)));

            LinearLayout col = new LinearLayout(this);
            col.setOrientation(LinearLayout.VERTICAL);
            col.setPadding(dp(10), 0, 0, 0);
            col.addView(text(name, 15, INK, true));
            int[] s = stats.getOrDefault(id, new int[4]);
            col.addView(text((running ? "● " : "○ ") + state
                    + " · selesai " + s[0], 11,
                    running ? OK : DIM, false));
            item.addView(col);
            item.setOnClickListener(v -> {
                selectedId = id;
                if (getResources().getDisplayMetrics().widthPixels < dp(600)) {
                    sidebarOpen = false;
                    sidebar.setVisibility(View.GONE);
                }
                refreshAll();
            });
            botList.addView(item);
        }
    }

    /** Halaman khusus bot terpilih: statistik + log bot itu saja. */
    private void refreshPage() {
        if (page == null) return;
        JSONObject bot = selectedBot();
        page.removeAllViews();
        if (bot == null) {
            pageTitle.setText("MISI·KU");
            pageStatus.setText("belum ada bot");
            page.addView(text("Belum ada profil bot.\n\nTekan ☰ lalu "
                    + "+ Tambah bot, tempel cookie platform + Instagram "
                    + "bot itu. Setiap bot punya halaman dan log sendiri.",
                    14, DIM, false));
            statsView = null;
            logView = null;
            return;
        }
        selectedId = bot.optString("id");
        String id = selectedId;
        String name = bot.optString("name", "Bot " + id);
        String state = stateOf(id);
        boolean running = RunService.isRunning(id) || state.startsWith("antre");
        pageTitle.setText(name);
        pageStatus.setText(state + " · mode "
                + MODE_LABELS[modeIndexOf(bot)]
                + (bot.optString("proxy").isEmpty()
                        ? " · proxy dari pool" : " · proxy sendiri"));

        int[] s = stats.getOrDefault(id, new int[4]);
        statsView = text("Selesai " + s[0] + " · Feedback " + s[1]
                + " · Gagal " + s[2] + " · Skip " + s[3], 15, INK, true);
        LinearLayout statCard = card();
        statCard.addView(statsView);
        page.addView(statCard);

        // Proxy khusus bot ini, di halamannya sendiri (yang utama;
        // pool di sidebar hanya cadangan bila field ini kosong).
        LinearLayout proxyCard = card();
        proxyCard.addView(text("Proxy " + name, 13, INK, true));
        pageProxyIn = new EditText(this);
        pageProxyIn.setHint("ip:port:user:pass / socks5://ip:port");
        pageProxyIn.setText(bot.optString("proxy"));
        pageProxyIn.setSingleLine(true);
        proxyCard.addView(pageProxyIn);
        proxyCard.addView(text("Kosong = ambil dari proxy pool sidebar. "
                + "Berlaku saat bot dijalankan berikutnya.", 11, DIM, false));
        proxyCard.addView(button("Simpan proxy bot ini", ORANGE, v -> {
            try {
                bot.put("proxy", pageProxyIn.getText().toString().trim());
                saveBots();
                Toast.makeText(this, "Proxy " + name + " tersimpan",
                        Toast.LENGTH_SHORT).show();
                refreshAll();
            } catch (Exception ignored) {
            }
        }));
        page.addView(proxyCard);

        LinearLayout row = new LinearLayout(this);
        runStopBtn = button(running ? "■ Stop bot ini" : "▶ Jalankan bot ini",
                running ? BAD : OK, v -> {
                    if (running) stopBot(id);
                    else {
                        saveSettings();
                        startBot(bot);
                    }
                });
        row.addView(runStopBtn, weight());
        row.addView(button("✎ Edit", PURPLE, v -> editBot(bot)), weight());
        row.addView(button("🗑 Hapus", DIM, v -> confirmDelete(bot)),
                weight());
        page.addView(row);

        page.addView(section("Log " + name));
        logView = text("", 11, INK, false);
        logView.setTypeface(Typeface.MONOSPACE);
        logView.setTextIsSelectable(true);
        logScroll = new ScrollView(this);
        logScroll.setBackground(cardBg());
        logScroll.setPadding(dp(10), dp(10), dp(10), dp(10));
        logScroll.addView(logView);
        page.addView(logScroll, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(420)));
        LinearLayout logRow = new LinearLayout(this);
        logRow.addView(button("📋 Copy log bot ini", PURPLE, v -> {
            ClipboardManager cm = (ClipboardManager)
                    getSystemService(CLIPBOARD_SERVICE);
            StringBuilder sb = logs.get(id);
            cm.setPrimaryClip(ClipData.newPlainText("log " + name,
                    sb == null ? "" : sb.toString()));
            Toast.makeText(this, "Log " + name + " tersalin",
                    Toast.LENGTH_SHORT).show();
        }), weight());
        logRow.addView(button("Bersihkan log", DIM, v -> {
            logs.remove(id);
            stats.put(id, new int[4]);
            refreshAll();
        }), weight());
        page.addView(logRow);
        showLog(id);
    }

    private void showLog(String id) {
        if (logView == null || !id.equals(selectedId)) return;
        StringBuilder sb = logs.get(id);
        logView.setText(sb == null || sb.length() == 0
                ? "(belum ada log untuk bot ini)" : sb.toString());
        if (logScroll != null) {
            logScroll.post(() -> logScroll.fullScroll(View.FOCUS_DOWN));
        }
    }

    private String stateOf(String id) {
        return states.getOrDefault(id,
                RunService.isRunning(id) ? "berjalan" : "berhenti");
    }

    private int modeIndexOf(JSONObject bot) {
        int idx = bot.optInt("mode", -1);
        if (idx < 0 || idx > 2) idx = prefs.getInt("mode", 0);
        return Math.max(0, Math.min(2, idx));
    }

    private void editBot(JSONObject existing) {
        ScrollView scroll = new ScrollView(this);
        LinearLayout form = new LinearLayout(this);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setPadding(dp(20), dp(8), dp(20), dp(8));
        scroll.addView(form);
        EditText name = dialogField(form, "Nama bot",
                existing == null ? "" : existing.optString("name"), 1);
        EditText pr = dialogField(form, "Cookie platform (token=...; door=...)",
                existing == null ? "" : existing.optString("pr"), 2);
        EditText ig = dialogField(form,
                "Cookie Instagram (sessionid=...; ds_user_id=...)",
                existing == null ? "" : existing.optString("ig"), 2);
        EditText proxy = dialogField(form,
                "Proxy khusus bot ini (kosong = ambil dari pool)",
                existing == null ? "" : existing.optString("proxy"), 1);
        form.addView(text("Jenis tugas bot ini", 12, DIM, false));
        Spinner mode = new Spinner(this);
        mode.setAdapter(new ArrayAdapter<>(this,
                android.R.layout.simple_spinner_dropdown_item, MODE_LABELS));
        mode.setSelection(existing == null
                ? prefs.getInt("mode", 0) : modeIndexOf(existing));
        form.addView(mode);
        new AlertDialog.Builder(this)
                .setTitle(existing == null ? "Tambah bot" : "Edit bot")
                .setView(scroll)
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
                        bot.put("proxy", proxy.getText().toString().trim());
                        bot.put("mode", mode.getSelectedItemPosition());
                        selectedId = bot.optString("id");
                        saveBots();
                        refreshAll();
                    } catch (Exception ignored) {
                    }
                })
                .setNegativeButton("Batal", null)
                .show();
    }

    private void confirmDelete(JSONObject bot) {
        new AlertDialog.Builder(this)
                .setTitle("Hapus bot?")
                .setMessage(bot.optString("name")
                        + " dan log-nya dihapus dari daftar.")
                .setPositiveButton("Hapus", (d, w) -> {
                    String id = bot.optString("id");
                    if (RunService.isRunning(id)) stopBot(id);
                    bots.remove(bot);
                    logs.remove(id);
                    stats.remove(id);
                    states.remove(id);
                    selectedId = bots.isEmpty() ? null
                            : bots.get(0).optString("id");
                    saveBots();
                    refreshAll();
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
        i.putExtra("task_mode", MODES[modeIndexOf(bot)]);
        i.putExtra("proxies", proxiesIn.getText().toString());
        String ownProxy = bot.optString("proxy");
        if (bot.optString("id").equals(selectedId) && pageProxyIn != null) {
            ownProxy = pageProxyIn.getText().toString().trim();
            try {
                bot.put("proxy", ownProxy);
                saveBots();
            } catch (Exception ignored) {
            }
        }
        i.putExtra("single_proxy", ownProxy);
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
        refreshAll();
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
        refreshAll();
    }

    private void stopAll() {
        Intent i = new Intent(this, RunService.class);
        i.setAction("STOP_ALL");
        try {
            startService(i);
        } catch (Throwable ignored) {
        }
    }

    @Override
    public void onLog(String botId, String line) {
        handler.post(() -> {
            if (botId == null) return;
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
            // Hanya halaman bot itu yang diperbarui; log bot lain utuh
            // di buffer-nya sendiri.
            if (botId.equals(selectedId)) {
                if (statsView != null) {
                    statsView.setText("Selesai " + s[0] + " · Feedback "
                            + s[1] + " · Gagal " + s[2] + " · Skip " + s[3]);
                }
                showLog(botId);
            }
            refreshSidebar();
        });
    }

    @Override
    public void onState(String botId, String state) {
        handler.post(() -> {
            states.put(botId, state);
            refreshAll();
        });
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
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.topMargin = dp(6);
        b.setLayoutParams(lp);
        return b;
    }

    private LinearLayout.LayoutParams weight() {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        lp.setMargins(dp(3), dp(4), dp(3), dp(4));
        return lp;
    }

    private EditText field(LinearLayout parent, String label, String value) {
        parent.addView(text(label, 12, DIM, false));
        EditText e = new EditText(this);
        e.setText(value);
        e.setInputType(InputType.TYPE_CLASS_NUMBER
                | InputType.TYPE_NUMBER_FLAG_DECIMAL);
        parent.addView(e);
        return e;
    }

    private EditText dialogField(LinearLayout parent, String label,
                                 String value, int lines) {
        parent.addView(text(label, 12, DIM, false));
        EditText e = new EditText(this);
        e.setText(value);
        e.setMinLines(lines);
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
