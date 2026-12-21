package com.juniper.autoreroot;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.app.job.JobInfo;
import android.app.job.JobScheduler;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.os.IBinder;
import android.os.PowerManager;
import android.util.Log;

import java.util.Map;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Foreground service that performs (or verifies) the boot-time re-root.
 *
 * Pipeline (see README.md):
 *   action=ping   -> `libjuniper_root_v4.so ping`; on failure escalates to boot
 *   action=boot   -> sentinel/ping check; if dead: `libjuniper_root_v4.so 20 10`
 *                    -> verify with ping -> success: schedule liveness job
 *                    -> failure: AlarmManager retry ladder 2/5/9 min (per boot)
 *   action=retry  -> same as boot (fired by the AlarmManager ladder)
 */
public class RootBootService extends Service {
    static final String ACTION_BOOT = "com.juniper.autoreroot.action.BOOT";
    static final String ACTION_RETRY = "com.juniper.autoreroot.action.RETRY_SERVICE";
    static final String ACTION_PING = "com.juniper.autoreroot.action.PING_SERVICE";
    static final String EXTRA_SOURCE = "source";

    static final String CHANNEL_ID = "autoreroot";
    static final int NOTIF_ID = 0x4a52;          // "JR"
    static final int REQ_RETRY = 3001;
    static final int REQ_CONTENT = 3002;

    static final int MAX_RETRIES = 3;
    /** 2 / 5 / 9 min, same ladder as Root-My-Galaxy. */
    static final long[] RETRY_DELAYS_MS = {2 * 60_000L, 5 * 60_000L, 9 * 60_000L};
    static final long LIVENESS_PERIOD_MS = 30 * 60_000L;
    static final int JOB_LIVENESS = 2001;
    static final long WAKELOCK_TIMEOUT_MS = 10 * 60_000L;
    /** Set false to skip the pre-unlock LOCKED_BOOT_COMPLETED attempt. */
    static final boolean RUN_ON_LOCKED_BOOT = true;

    private static final AtomicBoolean RUNNING = new AtomicBoolean(false);

    // ------------------------------------------------------------------ static helpers

    static void start(Context context, String action, String source) {
        Context app = context.getApplicationContext();
        Intent i = new Intent(app, RootBootService.class);
        i.setAction(action);
        i.putExtra(EXTRA_SOURCE, source);
        try {
            app.startForegroundService(i);
        } catch (RuntimeException e) {
            Log.e(State.TAG, "startForegroundService failed: " + e);
        }
    }

    static PendingIntent retryPendingIntent(Context ctx) {
        Intent i = new Intent(ctx, BootReceiver.class).setAction(BootReceiver.ACTION_RETRY);
        return PendingIntent.getBroadcast(ctx, REQ_RETRY, i,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    static void scheduleRetry(Context ctx, int attempt, long delayMs) {
        AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
        if (am == null) {
            return;
        }
        long when = System.currentTimeMillis() + delayMs;
        PendingIntent pi = retryPendingIntent(ctx);
        try {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, when, pi);
        } catch (SecurityException e) {
            Log.w(State.TAG, "setExactAndAllowWhileIdle denied, using setAndAllowWhileIdle: " + e);
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, when, pi);
        }
        Log.i(State.TAG, "retry #" + attempt + " scheduled in " + (delayMs / 1000) + " s");
    }

    static void cancelRetry(Context ctx) {
        AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
        if (am != null) {
            am.cancel(retryPendingIntent(ctx));
        }
    }

    /** Persisted periodic JobScheduler job -> BootReceiver ACTION_PING -> service. */
    static void scheduleLiveness(Context ctx) {
        JobScheduler js = (JobScheduler) ctx.getSystemService(Context.JOB_SCHEDULER_SERVICE);
        if (js == null) {
            return;
        }
        JobInfo job = new JobInfo.Builder(JOB_LIVENESS,
                new ComponentName(ctx, LivenessJobService.class))
                .setPeriodic(LIVENESS_PERIOD_MS)
                .setPersisted(true)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_NONE)
                .build();
        js.schedule(job);
    }

    private static int parseInt(String s, int fallback) {
        try {
            return Integer.parseInt(s);
        } catch (Exception e) {
            return fallback;
        }
    }

    // ------------------------------------------------------------------ lifecycle

    @Override
    public void onCreate() {
        super.onCreate();
        NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
        if (nm != null) {
            NotificationChannel ch = new NotificationChannel(CHANNEL_ID, "AutoRoot",
                    NotificationManager.IMPORTANCE_LOW);
            ch.setDescription("Boot-time re-root status");
            nm.createNotificationChannel(ch);
        }
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    private Notification buildNotification(String text) {
        Intent ui = new Intent(this, MainActivity.class);
        PendingIntent content = PendingIntent.getActivity(this, REQ_CONTENT, ui,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Notification.Builder b = new Notification.Builder(this, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.stat_sys_warning)
                .setContentTitle("Juniper AutoRoot")
                .setContentText(text)
                .setContentIntent(content)
                .setOngoing(true)
                .setOnlyAlertOnce(true);
        return b.build();
    }

    private void notify(String text) {
        NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
        if (nm != null) {
            nm.notify(NOTIF_ID, buildNotification(text));
        }
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        String action = intent != null && intent.getAction() != null ? intent.getAction() : ACTION_BOOT;
        String source = intent != null ? intent.getStringExtra(EXTRA_SOURCE) : null;
        if (source == null) {
            source = "direct";
        }
        if (Intent.ACTION_LOCKED_BOOT_COMPLETED.equals(source) && !RUN_ON_LOCKED_BOOT) {
            Log.i(State.TAG, "skipping LOCKED_BOOT_COMPLETED (RUN_ON_LOCKED_BOOT=false)");
            stopSelf(startId);
            return START_NOT_STICKY;
        }
        // Must call startForeground within 5 s of startForegroundService().
        startForeground(NOTIF_ID, buildNotification("working (" + source + ")"));
        if (!RUNNING.compareAndSet(false, true)) {
            Log.i(State.TAG, "service already running; action=" + action + " source=" + source + " dropped");
            return START_NOT_STICKY;
        }
        final String fAction = action;
        final String fSource = source;
        Thread t = new Thread(new Runnable() {
            @Override
            public void run() {
                PowerManager.WakeLock wl = null;
                try {
                    PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
                    if (pm != null) {
                        wl = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "juniper:rootboot");
                        wl.setReferenceCounted(false);
                        wl.acquire(WAKELOCK_TIMEOUT_MS);
                    }
                    work(fAction, fSource);
                } catch (Throwable t2) {
                    Log.e(State.TAG, "work crashed", t2);
                    State.appendAttemptLog(RootBootService.this,
                            "action=" + fAction + " result=CRASH " + t2);
                } finally {
                    try {
                        scheduleLiveness(RootBootService.this);
                    } catch (RuntimeException ignored) {
                    }
                    if (wl != null && wl.isHeld()) {
                        wl.release();
                    }
                    RUNNING.set(false);
                    stopForeground(true);
                    stopSelf();
                }
            }
        }, "juniper-rootboot");
        t.start();
        return START_NOT_STICKY;
    }

    // ------------------------------------------------------------------ pipeline

    private void work(String action, String source) {
        Context ctx = getApplicationContext();
        String bootId = State.readBootId();
        Map<String, String> st = State.load(ctx);
        String storedBoot = st.get("boot_id");
        if (!bootId.equals(storedBoot)) {
            Log.i(State.TAG, "new boot detected: " + storedBoot + " -> " + bootId);
            st.put("boot_id", bootId);
            st.put("retry_index", "0");
            st.put("attempts_boot", "0");
            State.save(ctx, st);
        }
        int retryIndex = parseInt(st.get("retry_index"), 0);

        boolean pingOnly = ACTION_PING.equals(action);
        if (pingOnly) {
            notify("ping: checking root daemon");
            ExploitRunner.Result ping = ExploitRunner.ping(ctx);
            if (ExploitRunner.pingOk(ping)) {
                String sentinel = State.readSentinel();
                boolean sentinelOk = State.sentinelMatchesBoot(sentinel, bootId);
                st.put("last_check", State.nowUtc());
                st.put("last_check_result", "PING_OK");
                st.put("last_summary", "daemon alive; sentinel=" + (sentinelOk ? "boot match" : (sentinel == null ? "missing" : "boot mismatch")));
                st.put("retry_index", "0");
                State.save(ctx, st);
                State.appendAttemptLog(ctx, "action=ping source=" + source + " result=PING_OK boot=" + bootId);
                notify("root active (ping ok)");
                return;
            }
            // daemon dead on an already-rooted boot: re-run the exploit once (rate-limited
            // by the 30 min liveness period).
            State.appendAttemptLog(ctx, "action=ping source=" + source + " result=PING_FAIL exit="
                    + ping.exit + " timedOut=" + ping.timedOut + " -> re-exploit");
            Log.i(State.TAG, "ping failed; escalating to exploit");
        }

        // Fast path: daemon already alive (started by an earlier event this boot or by adb shell).
        ExploitRunner.Result pre = ExploitRunner.ping(ctx);
        if (ExploitRunner.pingOk(pre)) {
            String sentinel = State.readSentinel();
            boolean sentinelOk = State.sentinelMatchesBoot(sentinel, bootId);
            st.put("last_result", "OK");
            st.put("last_time", State.nowUtc());
            st.put("last_exit", "0");
            st.put("last_marker", "daemon already alive");
            st.put("last_summary", "daemon alive; sentinel=" + (sentinelOk ? "boot match" : (sentinel == null ? "missing" : "boot mismatch")));
            st.put("last_binary", ExploitRunner.binaryPath(ctx));
            st.put("retry_index", "0");
            st.put("attempts_boot", String.valueOf(parseInt(st.get("attempts_boot"), 0) + 1));
            State.save(ctx, st);
            cancelRetry(ctx);
            State.appendAttemptLog(ctx, "action=" + action + " source=" + source
                    + " result=ALREADY_ALIVE sentinel=" + (sentinelOk ? "match" : "no-match") + " boot=" + bootId);
            notify("root already active");
            return;
        }

        if (!ExploitRunner.binaryPresent(ctx)) {
            String bin = ExploitRunner.binaryPath(ctx);
            st.put("last_result", "NO_BINARY");
            st.put("last_time", State.nowUtc());
            st.put("last_summary", "missing or non-executable: " + bin);
            st.put("last_binary", bin);
            State.save(ctx, st);
            State.appendAttemptLog(ctx, "action=" + action + " result=NO_BINARY path=" + bin);
            notify("exploit binary missing");
            return;
        }

        notify("running exploit (try " + (retryIndex + 1) + "/" + (MAX_RETRIES + 1) + ")");
        Log.i(State.TAG, "running exploit: " + ExploitRunner.binaryPath(ctx) + " 20 10");
        ExploitRunner.Result r = ExploitRunner.exploit(ctx);
        String marker = ExploitRunner.lastMarker(r.output);
        boolean diskOk = ExploitRunner.exploitOk(r);
        boolean pingOk = false;
        if (diskOk) {
            pingOk = ExploitRunner.pingOk(ExploitRunner.ping(ctx));
        }
        boolean success = diskOk && pingOk;
        String sentinel = State.readSentinel();
        boolean sentinelOk = State.sentinelMatchesBoot(sentinel, bootId);

        st.put("attempts_total", String.valueOf(parseInt(st.get("attempts_total"), 0) + 1));
        st.put("attempts_boot", String.valueOf(parseInt(st.get("attempts_boot"), 0) + 1));
        st.put("last_time", State.nowUtc());
        st.put("last_exit", String.valueOf(r.exit));
        st.put("last_duration_ms", String.valueOf(r.durationMs));
        st.put("last_marker", marker);
        st.put("last_binary", ExploitRunner.binaryPath(ctx));
        st.put("last_boot_id", bootId);

        if (success) {
            st.put("last_result", "OK");
            st.put("last_summary", "root ok; ping ok; sentinel="
                    + (sentinelOk ? "boot match" : (sentinel == null ? "missing" : "boot mismatch")));
            st.put("retry_index", "0");
            State.save(ctx, st);
            State.writeLastRun(ctx, r.output);
            cancelRetry(ctx);
            State.appendAttemptLog(ctx, "action=" + action + " source=" + source
                    + " result=OK exit=" + r.exit + " ms=" + r.durationMs
                    + " marker=" + marker + " sentinel=" + (sentinelOk ? "match" : "no-match")
                    + " boot=" + bootId);
            notify("root ok (daemon active)");
            return;
        }

        String reason;
        if (r.timedOut) {
            reason = "TIMEOUT";
        } else if (r.exit == 3) {
            reason = "RACE_NOT_WON";
        } else if (r.output.contains("cred layout sanity failed")) {
            reason = "CRED_SANITY_UNPATCHED_BINARY";
        } else {
            reason = "FAIL";
        }
        st.put("last_result", reason);
        st.put("last_summary", marker.isEmpty() ? ("exit=" + r.exit + (r.timedOut ? " timeout" : "")) : marker);
        State.save(ctx, st);
        State.writeLastRun(ctx, r.output);

        int next = retryIndex + 1;
        if (retryIndex < MAX_RETRIES) {
            long delay = RETRY_DELAYS_MS[Math.min(retryIndex, RETRY_DELAYS_MS.length - 1)];
            st.put("retry_index", String.valueOf(next));
            State.save(ctx, st);
            scheduleRetry(ctx, next, delay);
            State.appendAttemptLog(ctx, "action=" + action + " source=" + source
                    + " result=" + reason + " exit=" + r.exit + " ms=" + r.durationMs
                    + " retry=" + next + "/" + MAX_RETRIES + " delay_s=" + (delay / 1000)
                    + " marker=" + marker);
            notify("failed (" + reason + "); retry " + next + "/" + MAX_RETRIES
                    + " in " + (delay / 60_000) + " min");
        } else {
            // ladder exhausted for this boot: keep retry_index at MAX so only the
            // 30 min liveness job (PING -> escalate) re-runs the exploit.
            st.put("retry_index", String.valueOf(MAX_RETRIES));
            State.save(ctx, st);
            State.appendAttemptLog(ctx, "action=" + action + " source=" + source
                    + " result=" + reason + " exit=" + r.exit + " ms=" + r.durationMs
                    + " ladder=exhausted marker=" + marker + " boot=" + bootId);
            notify("failed (" + reason + "); retry ladder exhausted for this boot");
        }
    }
}
