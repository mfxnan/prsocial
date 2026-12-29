package com.mfxnan.misiku;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Intent;
import android.os.Build;
import android.os.IBinder;
import android.content.pm.ServiceInfo;
import android.os.PowerManager;

import com.chaquo.python.PyObject;
import com.chaquo.python.Python;
import com.chaquo.python.android.AndroidPlatform;

import java.util.ArrayDeque;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Queue;
import java.util.Set;

/** Menjalankan banyak bot MISI·KU sekaligus (maks 3 bersamaan). */
public class RunService extends Service {

    public interface LogListener {
        void onLog(String botId, String line);
        void onState(String botId, String state);
    }

    public static volatile LogListener listener;
    public static final int MAX_CONCURRENT = 3;
    private static final Set<String> runningBots = new HashSet<>();
    private static final Queue<Intent> pending = new ArrayDeque<>();

    public static boolean isRunning(String botId) {
        synchronized (runningBots) {
            return runningBots.contains(botId);
        }
    }

    public static int runningCount() {
        synchronized (runningBots) {
            return runningBots.size();
        }
    }

    public static class Callback {
        public void onLog(String botId, String line) {
            try {
                LogListener l = listener;
                if (l != null) l.onLog(botId, line);
            } catch (Throwable ignored) {
            }
        }
    }

    private PowerManager.WakeLock wakeLock;

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null) return START_NOT_STICKY;
        String action = intent.getAction();
        if ("STOP".equals(action)) {
            stopBot(intent.getStringExtra("bot_id"));
            return START_NOT_STICKY;
        }
        if ("STOP_ALL".equals(action)) {
            synchronized (pending) {
                pending.clear();
            }
            new Thread(() -> {
                try {
                    if (Python.isStarted()) {
                        Python.getInstance().getModule("bridge")
                                .callAttr("stop_all");
                    }
                } catch (Throwable ignored) {
                }
            }).start();
            return START_NOT_STICKY;
        }
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(1, buildNotification(),
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC);
            } else {
                startForeground(1, buildNotification());
            }
        } catch (Throwable e) {
            // Jangan force close: laporkan ke log UI lalu berhenti rapi.
            String botId0 = intent.getStringExtra("bot_id");
            LogListener l = listener;
            if (l != null) {
                l.onLog(botId0, "[fail] gagal start service: " + e);
                l.onState(botId0, "berhenti");
            }
            stopSelf();
            return START_NOT_STICKY;
        }
        ensureWakeLock();
        String botId = intent.getStringExtra("bot_id");
        synchronized (runningBots) {
            if (runningBots.contains(botId)) return START_STICKY;
            if (runningBots.size() >= MAX_CONCURRENT) {
                synchronized (pending) {
                    pending.add(new Intent(intent));
                }
                notifyState(botId, "antre (maks " + MAX_CONCURRENT + " bot)");
                return START_STICKY;
            }
            runningBots.add(botId);
        }
        launch(intent);
        return START_STICKY;
    }

    private void launch(Intent intent) {
        final String botId = intent.getStringExtra("bot_id");
        final String pr = intent.getStringExtra("pr_cookie");
        final String ig = intent.getStringExtra("ig_cookie");
        final int target = intent.getIntExtra("daily_target", 0);
        final double delay = intent.getDoubleExtra("task_delay", 0);
        final int restEvery = intent.getIntExtra("rest_every", 5);
        final double restMinutes = intent.getDoubleExtra("rest_minutes", 10);
        final String mode = intent.getStringExtra("task_mode");
        final String proxies = intent.getStringExtra("proxies");
        final String singleProxy = intent.getStringExtra("single_proxy");
        final String workdir = getFilesDir().getAbsolutePath();
        notifyState(botId, "berjalan");
        new Thread(() -> {
            try {
                if (!Python.isStarted()) {
                    Python.start(new AndroidPlatform(this));
                }
                PyObject bridge = Python.getInstance().getModule("bridge");
                bridge.callAttr("run_bot", botId, workdir, pr, ig, target,
                        delay, restEvery, restMinutes, mode, proxies,
                        singleProxy, new Callback());
            } catch (Throwable e) {
                LogListener l = listener;
                if (l != null) {
                    String msg = e.getMessage();
                    l.onLog(botId, "[fail] " + e.getClass().getSimpleName()
                            + (msg == null ? "" : ": " + msg));
                    for (StackTraceElement el : e.getStackTrace()) {
                        l.onLog(botId, "    at " + el);
                        break;
                    }
                }
            } finally {
                synchronized (runningBots) {
                    runningBots.remove(botId);
                }
                notifyState(botId, "berhenti");
                startNextPending();
                if (runningCount() == 0) {
                    synchronized (pending) {
                        if (pending.isEmpty()) {
                            if (wakeLock != null && wakeLock.isHeld()) {
                                wakeLock.release();
                            }
                            stopForeground(true);
                            stopSelf();
                        }
                    }
                }
            }
        }, "misiku-bot-" + botId).start();
    }

    private void startNextPending() {
        Intent next;
        synchronized (pending) {
            next = pending.poll();
        }
        if (next == null) return;
        String botId = next.getStringExtra("bot_id");
        synchronized (runningBots) {
            if (runningBots.contains(botId)
                    || runningBots.size() >= MAX_CONCURRENT) {
                synchronized (pending) {
                    pending.add(next);
                }
                return;
            }
            runningBots.add(botId);
        }
        launch(next);
    }

    private void stopBot(String botId) {
        synchronized (pending) {
            pending.removeIf(i -> botId != null
                    && botId.equals(i.getStringExtra("bot_id")));
        }
        new Thread(() -> {
            try {
                if (Python.isStarted()) {
                    Python.getInstance().getModule("bridge")
                            .callAttr("stop", botId);
                }
            } catch (Throwable ignored) {
            }
        }).start();
    }

    private void notifyState(String botId, String state) {
        LogListener l = listener;
        if (l != null) l.onState(botId, state);
    }

    private void ensureWakeLock() {
        if (wakeLock == null) {
            PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK,
                    "misiku:run");
        }
        if (!wakeLock.isHeld()) {
            wakeLock.acquire(6 * 60 * 60 * 1000L);
        }
    }

    private Notification buildNotification() {
        String channelId = "misiku_run";
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel channel = new NotificationChannel(channelId,
                    "MISI·KU berjalan", NotificationManager.IMPORTANCE_LOW);
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm != null) nm.createNotificationChannel(channel);
        }
        Notification.Builder builder = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? new Notification.Builder(this, channelId)
                : new Notification.Builder(this);
        return builder.setContentTitle("MISI·KU")
                .setContentText("Bot misi sedang berjalan")
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setOngoing(true)
                .build();
    }
}
