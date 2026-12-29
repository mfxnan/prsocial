package com.mfxnan.misiku;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Intent;
import android.net.Uri;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.InputType;
import android.view.Gravity;
import android.view.MotionEvent;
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

    // Palet modern minimalis: charcoal gelap + aksen oranye tunggal.
    private static final int ORANGE = Color.parseColor("#FF7A1A");
    private static final int PURPLE = Color.parseColor("#2A3441");
    private static final int BG = Color.parseColor("#0E1319");
    private static final int CARD = Color.parseColor("#171E27");
    private static final int SURFACE = Color.parseColor("#1E2733");
    private static final int LINE = Color.parseColor("#2A3441");
    private static final int INK = Color.parseColor("#F3F6FA");
    private static final int DIM = Color.parseColor("#93A1B3");
    private static final int OK = Color.parseColor("#2FBF71");
    private static final int BAD = Color.parseColor("#E5484D");
    private static final int SEL = Color.parseColor("#2A2118");
    private static final String APP_VERSION = "1.7";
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
    private boolean settingsOpen = false;
    private LinearLayout settingsCard;

    private LinearLayout sidebar;
    private View scrim;
    private float touchStartX;
    private LinearLayout botList;
    private LinearLayout page;
    private TextView pageTitle;
    private TextView pageStatus;
    private TextView statsView;
    private TextView logView;
    private ScrollView logScroll;
    private Button runStopBtn;
    private EditText pageNameIn, pagePrIn, pageIgIn, pageProxyIn;
    private EditText targetIn, delayIn, restEveryIn, restMinutesIn;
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
        setSidebar(true);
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
    public void onBackPressed() {
        if (sidebarOpen) {
            setSidebar(false);
        } else {
            super.onBackPressed();
        }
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
        topbar.setPadding(dp(8), dp(10), dp(12), dp(10));
        topbar.setBackgroundColor(BG);
        Button burger = new Button(this);
        burger.setText("☰");
        burger.setTextSize(20);
        burger.setTextColor(INK);
        burger.setBackgroundColor(Color.TRANSPARENT);
        burger.setOnClickListener(v -> toggleSidebar());
        topbar.addView(burger);
        LinearLayout titles = new LinearLayout(this);
        titles.setOrientation(LinearLayout.VERTICAL);
        pageTitle = text("MISI·KU", 19, INK, true);
        pageStatus = text("pilih bot di sidebar", 12, DIM, false);
        titles.addView(pageTitle);
        titles.addView(pageStatus);
        topbar.addView(titles, new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        Button gear = new Button(this);
        gear.setText("⚙");
        gear.setTextSize(20);
        gear.setTextColor(settingsOpen ? ORANGE : DIM);
        gear.setBackgroundColor(Color.TRANSPARENT);
        gear.setContentDescription("Pengaturan bot");
        gear.setOnClickListener(v -> {
            settingsOpen = !settingsOpen;
            if (settingsCard != null) {
                settingsCard.setVisibility(
                        settingsOpen ? View.VISIBLE : View.GONE);
            }
            gear.setTextColor(settingsOpen ? ORANGE : DIM);
        });
        topbar.addView(gear, new LinearLayout.LayoutParams(dp(48), dp(48)));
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

        // ---- area gelap: tap / swipe kiri untuk menutup sidebar ----
        scrim = new View(this);
        scrim.setBackgroundColor(Color.argb(120, 0, 0, 0));
        scrim.setOnClickListener(v -> setSidebar(false));
        scrim.setOnTouchListener((v, e) -> {
            if (e.getAction() == MotionEvent.ACTION_DOWN) {
                touchStartX = e.getX();
            } else if (e.getAction() == MotionEvent.ACTION_UP
                    && touchStartX - e.getX() > dp(48)) {
                setSidebar(false);
                return true;
            }
            return false;
        });
        frame.addView(scrim, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT));

        // ---- sidebar profil bot (bisa disembunyikan) ----
        sidebar = new LinearLayout(this);
        sidebar.setOrientation(LinearLayout.VERTICAL);
        sidebar.setBackgroundColor(Color.parseColor("#121922"));
        sidebar.setElevation(dp(8));
        ScrollView sideScroll = new ScrollView(this);
        LinearLayout side = new LinearLayout(this);
        side.setOrientation(LinearLayout.VERTICAL);
        side.setPadding(dp(12), dp(14), dp(12), dp(20));
        sideScroll.addView(side);
        sidebar.addView(sideScroll, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f));

        LinearLayout sideHead = new LinearLayout(this);
        sideHead.setOrientation(LinearLayout.HORIZONTAL);
        sideHead.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout sideTitles = new LinearLayout(this);
        sideTitles.setOrientation(LinearLayout.VERTICAL);
        sideTitles.addView(text("MISI·KU", 21, INK, true));
        sideTitles.addView(text("Profil bot", 12, DIM, false));
        sideHead.addView(sideTitles, new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        Button closeBtn = new Button(this);
        closeBtn.setText("✕");
        closeBtn.setTextSize(20);
        closeBtn.setTextColor(INK);
        closeBtn.setBackgroundColor(Color.TRANSPARENT);
        closeBtn.setOnClickListener(v -> setSidebar(false));
        sideHead.addView(closeBtn, new LinearLayout.LayoutParams(
                dp(52), dp(52)));
        side.addView(sideHead);
        botList = new LinearLayout(this);
        botList.setOrientation(LinearLayout.VERTICAL);
        side.addView(botList);
        side.addView(button("+ Tambah bot", ORANGE, v -> addBot()));
        side.addView(text("Maks " + RunService.MAX_CONCURRENT
                + " bot jalan bersamaan, sisanya antre.", 11, DIM, false));
        // Pojok bawah sidebar: info / tentang + cek update.
        LinearLayout aboutBar = new LinearLayout(this);
        aboutBar.setOrientation(LinearLayout.HORIZONTAL);
        aboutBar.setGravity(Gravity.CENTER_VERTICAL);
        aboutBar.setPadding(dp(14), dp(10), dp(14), dp(14));
        Button aboutBtn = new Button(this);
        aboutBtn.setText("ⓘ");
        aboutBtn.setTextSize(20);
        aboutBtn.setTextColor(DIM);
        aboutBtn.setBackgroundColor(Color.TRANSPARENT);
        aboutBtn.setContentDescription("Tentang dan cek update");
        aboutBtn.setOnClickListener(v -> showAbout());
        aboutBar.addView(aboutBtn, new LinearLayout.LayoutParams(dp(44), dp(44)));
        TextView aboutLabel = text("Tentang · v" + APP_VERSION, 12, DIM, false);
        aboutLabel.setOnClickListener(v -> showAbout());
        aboutBar.addView(aboutLabel);
        sidebar.addView(aboutBar);

        sidebar.setOnTouchListener((v, e) -> {
            if (e.getAction() == MotionEvent.ACTION_DOWN) {
                touchStartX = e.getX();
            } else if (e.getAction() == MotionEvent.ACTION_UP
                    && touchStartX - e.getX() > dp(64)) {
                setSidebar(false);
                return true;
            }
            return false;
        });
        FrameLayout.LayoutParams sideLp = new FrameLayout.LayoutParams(
                dp(264), FrameLayout.LayoutParams.MATCH_PARENT);
        sideLp.gravity = Gravity.START;
        frame.addView(sidebar, sideLp);
        return frame;
    }

    private void toggleSidebar() {
        setSidebar(!sidebarOpen);
    }

    private void setSidebar(boolean open) {
        sidebarOpen = open;
        if (sidebar != null) {
            sidebar.setVisibility(open ? View.VISIBLE : View.GONE);
        }
        if (scrim != null) {
            scrim.setVisibility(open ? View.VISIBLE : View.GONE);
        }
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
            bg.setStroke(dp(1), id.equals(selectedId) ? ORANGE : LINE);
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
                settingsOpen = false;
                if (getResources().getDisplayMetrics().widthPixels < dp(600)) {
                    setSidebar(false);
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
                    + "+ Tambah bot, cukup isi nama bot. Pengaturan "
                    + "lainnya ada di halaman bot itu sendiri.",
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
                        ? " · tanpa proxy" : " · proxy sendiri"));

        int[] s = stats.getOrDefault(id, new int[4]);
        statsView = text("Selesai " + s[0] + " · Feedback " + s[1]
                + " · Gagal " + s[2] + " · Skip " + s[3], 15, INK, true);
        LinearLayout statCard = card();
        statCard.addView(statsView);
        page.addView(statCard);

        // Semua pengaturan bot ini ada di halamannya sendiri.
        LinearLayout setCard = card();
        settingsCard = setCard;
        setCard.setVisibility(settingsOpen ? View.VISIBLE : View.GONE);
        setCard.addView(text("⚙ Pengaturan bot", 16, INK, true));
        setCard.addView(text("Semua setting bot ini di sini. Tambah bot "
                + "cukup nama; cookie diisi di Pengaturan ini.", 11, DIM, false));
        pageNameIn = dialogField(setCard, "Nama bot", name, 1);
        setCard.addView(section("Cookie akun bot ini"));
        pagePrIn = dialogField(setCard,
                "Cookie platform (token=...; door=...)",
                bot.optString("pr"), 2);
        pageIgIn = dialogField(setCard,
                "Cookie Instagram (sessionid=...; ds_user_id=...)",
                bot.optString("ig"), 2);
        setCard.addView(section("Proxy bot ini"));
        pageProxyIn = dialogField(setCard,
                "Proxy khusus bot ini (kosong = tanpa proxy)",
                bot.optString("proxy"), 1);
        setCard.addView(section("Ritme bot ini"));
        targetIn = field(setCard, "Target harian (0 = tanpa batas)",
                bot.optString("target", prefs.getString("target", "0")));
        delayIn = field(setCard, "Jeda antar tugas detik (0 = acak 12-18)",
                bot.optString("delay", prefs.getString("delay", "0")));
        restEveryIn = field(setCard, "Istirahat tiap berapa task",
                bot.optString("rest_every",
                        prefs.getString("rest_every", "5")));
        restMinutesIn = field(setCard, "Lama istirahat (menit)",
                bot.optString("rest_minutes",
                        prefs.getString("rest_minutes", "10")));
        setCard.addView(section("Tugas bot ini"));
        setCard.addView(text("Jenis tugas", 12, DIM, false));
        modeSpinner = new Spinner(this);
        modeSpinner.setAdapter(new ArrayAdapter<>(this,
                android.R.layout.simple_spinner_dropdown_item, MODE_LABELS));
        modeSpinner.setSelection(modeIndexOf(bot));
        setCard.addView(modeSpinner);
        setCard.addView(button("Simpan pengaturan bot ini", ORANGE, v -> {
            saveBotSettings(bot);
            settingsOpen = false;
            Toast.makeText(this, "Pengaturan " + name + " tersimpan",
                    Toast.LENGTH_SHORT).show();
            refreshAll();
        }));
        page.addView(setCard);

        LinearLayout row = new LinearLayout(this);
        runStopBtn = button(running ? "■ Stop bot ini" : "▶ Jalankan bot ini",
                running ? BAD : OK, v -> {
                    if (running) stopBot(id);
                    else {
                        saveBotSettings(bot);
                        if (bot.optString("pr").isEmpty()
                                || bot.optString("ig").isEmpty()) {
                            settingsOpen = true;
                            refreshAll();
                            Toast.makeText(this, "Isi cookie dulu di "
                                    + "⚙ Pengaturan bot",
                                    Toast.LENGTH_LONG).show();
                            onLog(id, "[info] cookie belum diisi — "
                                    + "isi di Pengaturan bot ini");
                        } else {
                            startBot(bot);
                        }
                    }
                });
        row.addView(runStopBtn, weight());
        row.addView(button("🗑 Hapus", DIM, v -> confirmDelete(bot)),
                weight());
        page.addView(row);

        page.addView(section("Log " + name));
        logView = text("", 11, Color.parseColor("#C9D6E3"), false);
        logView.setTypeface(Typeface.MONOSPACE);
        logView.setTextIsSelectable(true);
        logScroll = new ScrollView(this);
        logScroll.setBackground(cardBg());
        logScroll.setPadding(dp(10), dp(10), dp(10), dp(10));
        logScroll.addView(logView);
        page.addView(logScroll, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(420)));
        LinearLayout logRow = new LinearLayout(this);
        logRow.addView(button("📋 Copy log bot ini", SURFACE, v -> {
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

    /** Tambah bot cukup input nama; sisanya di halaman bot itu. */
    private void addBot() {
        LinearLayout form = new LinearLayout(this);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setPadding(dp(20), dp(8), dp(20), dp(8));
        EditText name = dialogField(form, "Nama bot", "", 1);
        new AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
                .setTitle("Tambah bot")
                .setView(form)
                .setPositiveButton("Tambah", (d, w) -> {
                    try {
                        JSONObject bot = new JSONObject();
                        bot.put("id", String.valueOf(
                                System.currentTimeMillis() % 100000000));
                        String n = name.getText().toString().trim();
                        bot.put("name", n.isEmpty()
                                ? "Bot " + bot.optString("id") : n);
                        bot.put("pr", "");
                        bot.put("ig", "");
                        bot.put("proxy", "");
                        bot.put("mode", 0);
                        bot.put("target", "0");
                        bot.put("delay", "0");
                        bot.put("rest_every", "5");
                        bot.put("rest_minutes", "10");
                        bots.add(bot);
                        selectedId = bot.optString("id");
                        saveBots();
                        if (getResources().getDisplayMetrics().widthPixels
                                < dp(600)) {
                            setSidebar(false);
                        }
                        refreshAll();
                    } catch (Exception ignored) {
                    }
                })
                .setNegativeButton("Batal", null)
                .show();
    }

    private void saveBotSettings(JSONObject bot) {
        try {
            if (pageNameIn != null) {
                String n = pageNameIn.getText().toString().trim();
                if (!n.isEmpty()) bot.put("name", n);
            }
            if (pagePrIn != null) {
                bot.put("pr", pagePrIn.getText().toString().trim());
            }
            if (pageIgIn != null) {
                bot.put("ig", pageIgIn.getText().toString().trim());
            }
            if (pageProxyIn != null) {
                bot.put("proxy", pageProxyIn.getText().toString().trim());
            }
            if (targetIn != null) {
                bot.put("target", targetIn.getText().toString().trim());
            }
            if (delayIn != null) {
                bot.put("delay", delayIn.getText().toString().trim());
            }
            if (restEveryIn != null) {
                bot.put("rest_every",
                        restEveryIn.getText().toString().trim());
            }
            if (restMinutesIn != null) {
                bot.put("rest_minutes",
                        restMinutesIn.getText().toString().trim());
            }
            if (modeSpinner != null) {
                bot.put("mode", modeSpinner.getSelectedItemPosition());
            }
            saveBots();
        } catch (Exception ignored) {
        }
    }

    private void confirmDelete(JSONObject bot) {
        new AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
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
        i.putExtra("daily_target", parseInt(bot.optString("target", "0"), 0));
        i.putExtra("task_delay", parseDouble(bot.optString("delay", "0"), 0));
        i.putExtra("rest_every", parseInt(bot.optString("rest_every", "5"), 5));
        i.putExtra("rest_minutes", parseDouble(bot.optString("rest_minutes", "10"), 10));
        i.putExtra("task_mode", MODES[modeIndexOf(bot)]);
        i.putExtra("proxies", "");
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
        g.setStroke(dp(1), LINE);
        return g;
    }

    private LinearLayout card() {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(dp(16), dp(14), dp(16), dp(14));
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
        b.setAllCaps(false);
        b.setTextSize(14);
        b.setTypeface(Typeface.DEFAULT_BOLD);
        b.setPadding(dp(14), dp(10), dp(14), dp(10));
        b.setTextColor(Color.WHITE);
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp(14));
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
        EditText e = styledInput(value);
        e.setInputType(InputType.TYPE_CLASS_NUMBER
                | InputType.TYPE_NUMBER_FLAG_DECIMAL);
        parent.addView(e);
        return e;
    }

    private EditText dialogField(LinearLayout parent, String label,
                                 String value, int lines) {
        parent.addView(text(label, 12, DIM, false));
        EditText e = styledInput(value);
        e.setMinLines(lines);
        parent.addView(e);
        return e;
    }

    private EditText styledInput(String value) {
        EditText e = new EditText(this);
        e.setText(value);
        e.setTextSize(14);
        e.setTextColor(INK);
        e.setHintTextColor(DIM);
        e.setPadding(dp(12), dp(10), dp(12), dp(10));
        GradientDrawable g = new GradientDrawable();
        g.setColor(SURFACE);
        g.setCornerRadius(dp(12));
        g.setStroke(dp(1), LINE);
        e.setBackground(g);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.topMargin = dp(4);
        lp.bottomMargin = dp(10);
        e.setLayoutParams(lp);
        return e;
    }

    /** Tentang + cek update dari GitHub Release mfxnan/prsocial. */
    private void showAbout() {
        LinearLayout form = new LinearLayout(this);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setPadding(dp(20), dp(8), dp(20), dp(8));
        form.addView(text("MISI·KU v" + APP_VERSION, 17, INK, true));
        form.addView(text("Panel misi Instagram multi-bot. "
                + "Tiap bot halaman, log, dan proxy sendiri.", 13, DIM, false));
        TextView status = text("Versi sekarang: v" + APP_VERSION, 13, DIM, false);
        status.setPadding(0, dp(14), 0, dp(6));
        form.addView(status);
        final String[] downloadUrl = {null};
        Button download = button("Unduh update", OK, v -> {
            if (downloadUrl[0] != null) {
                startActivity(new Intent(Intent.ACTION_VIEW,
                        Uri.parse(downloadUrl[0])));
            }
        });
        download.setVisibility(View.GONE);
        Button check = button("Cek update", ORANGE, v -> {
            status.setText("Mengecek release terbaru…");
            new Thread(() -> {
                try {
                    java.net.HttpURLConnection c = (java.net.HttpURLConnection)
                            new java.net.URL("https://api.github.com/repos/"
                                    + "mfxnan/prsocial/releases/latest")
                                    .openConnection();
                    c.setRequestProperty("Accept", "application/vnd.github+json");
                    c.setConnectTimeout(10000);
                    c.setReadTimeout(10000);
                    java.io.BufferedReader r = new java.io.BufferedReader(
                            new java.io.InputStreamReader(c.getInputStream()));
                    StringBuilder sb = new StringBuilder();
                    String line;
                    while ((line = r.readLine()) != null) sb.append(line);
                    JSONObject rel = new JSONObject(sb.toString());
                    String tag = rel.optString("tag_name", "");
                    String latest = tag.replaceFirst("^v", "");
                    JSONArray assets = rel.optJSONArray("assets");
                    String apk = null;
                    if (assets != null) {
                        for (int i = 0; i < assets.length(); i++) {
                            JSONObject a = assets.getJSONObject(i);
                            if (a.optString("name").endsWith(".apk")) {
                                apk = a.optString("browser_download_url");
                            }
                        }
                    }
                    final String fLatest = latest;
                    final String fApk = apk;
                    handler.post(() -> {
                        boolean newer = !fLatest.isEmpty()
                                && !fLatest.equals(APP_VERSION);
                        status.setText("Versi sekarang: v" + APP_VERSION
                                + "\nVersi terbaru: v" + fLatest
                                + (newer ? " — update tersedia"
                                        : " — sudah terbaru"));
                        downloadUrl[0] = fApk;
                        download.setVisibility(newer && fApk != null
                                ? View.VISIBLE : View.GONE);
                    });
                } catch (Exception e) {
                    handler.post(() -> status.setText(
                            "Gagal cek update: " + e.getMessage()));
                }
            }).start();
        });
        form.addView(check);
        form.addView(download);
        new AlertDialog.Builder(this,
                android.R.style.Theme_Material_Dialog_Alert)
                .setTitle("ⓘ Tentang")
                .setView(form)
                .setPositiveButton("Tutup", null)
                .show();
    }

    private int parseInt(String v, int fallback) {
        try {
            return Integer.parseInt(v.trim());
        } catch (Exception ex) {
            return fallback;
        }
    }

    private double parseDouble(String v, double fallback) {
        try {
            return Double.parseDouble(v.trim());
        } catch (Exception ex) {
            return fallback;
        }
    }
}
