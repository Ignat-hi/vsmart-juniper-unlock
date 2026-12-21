package com.juniper.autoreroot;

import android.content.Context;
import android.util.Log;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.TimeZone;

/**
 * Shared state, sentinel readers and file logging.  Everything lives in the
 * device-protected (DE) storage so the service works while the user has not
 * unlocked yet (LOCKED_BOOT_COMPLETED path).
 */
final class State {
    static final String TAG = "JuniperAutoRoot";

    /** World-readable; SELinux label proc_random is readable by untrusted_app. */
    static final String BOOT_ID_PATH = "/proc/sys/kernel/random/boot_id";
    /**
     * Written by the uid-0 daemon (v4 exploit) with the boot_id it started on.
     * shell_data_file is readable by untrusted_app (0644, dir 0771 world-x).
     */
    static final String SENTINEL_PATH = "/data/local/tmp/juniper_root.creds";
    static final String DIAG_PATH = "/data/local/tmp/juniper_root_diag.log";

    static final String STATE_FILE = "state.txt";
    static final String ATTEMPTS_LOG = "attempts.log";
    static final String LAST_RUN_LOG = "last_run.log";
    private static final int MAX_LAST_RUN_BYTES = 128 * 1024;
    private static final int MAX_ATTEMPTS_LOG_BYTES = 64 * 1024;

    private State() {
    }

    static File dir(Context ctx) {
        return ctx.createDeviceProtectedStorageContext().getFilesDir();
    }

    static String nowUtc() {
        SimpleDateFormat f = new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US);
        f.setTimeZone(TimeZone.getTimeZone("UTC"));
        return f.format(new Date());
    }

    /** Read a small text file (proc/sentinel); returns null on any error. */
    static String readFileString(String path, int maxBytes) {
        FileInputStream in = null;
        try {
            in = new FileInputStream(path);
            byte[] buf = new byte[maxBytes];
            int n = in.read(buf);
            if (n <= 0) {
                return null;
            }
            return new String(buf, 0, n, StandardCharsets.UTF_8).trim();
        } catch (IOException | SecurityException e) {
            return null;
        } finally {
            if (in != null) {
                try {
                    in.close();
                } catch (IOException ignored) {
                }
            }
        }
    }

    static String readBootId() {
        String id = readFileString(BOOT_ID_PATH, 128);
        return id == null ? "unknown" : id;
    }

    static String readSentinel() {
        return readFileString(SENTINEL_PATH, 512);
    }

    /** The daemon sentinel is for the *current* boot iff it names our boot_id. */
    static boolean sentinelMatchesBoot(String sentinel, String bootId) {
        return sentinel != null && bootId != null && !"unknown".equals(bootId)
                && sentinel.contains("phase=daemon")
                && sentinel.contains("boot_id=" + bootId);
    }

    /** Fallback sentinel via the file mtime: was the sentinel written after this boot? */
    static long fileMtimeMs(String path) {
        try {
            return new File(path).lastModified();
        } catch (SecurityException e) {
            return 0L;
        }
    }

    static Map<String, String> load(Context ctx) {
        Map<String, String> map = new LinkedHashMap<>();
        File f = new File(dir(ctx), STATE_FILE);
        if (!f.isFile()) {
            return map;
        }
        String text = readSmallFile(f, 64 * 1024);
        if (text == null) {
            return map;
        }
        for (String line : text.split("\n")) {
            int eq = line.indexOf('=');
            if (eq > 0) {
                map.put(line.substring(0, eq).trim(), line.substring(eq + 1).trim());
            }
        }
        return map;
    }

    static void save(Context ctx, Map<String, String> map) {
        StringBuilder sb = new StringBuilder();
        for (Map.Entry<String, String> e : map.entrySet()) {
            sb.append(e.getKey()).append('=').append(e.getValue() == null ? "" : e.getValue()).append('\n');
        }
        writeFileAtomic(new File(dir(ctx), STATE_FILE), sb.toString().getBytes(StandardCharsets.UTF_8));
    }

    static void appendAttemptLog(Context ctx, String line) {
        File f = new File(dir(ctx), ATTEMPTS_LOG);
        String entry = nowUtc() + " " + line.replace('\n', ' ') + "\n";
        try {
            FileOutputStream out = new FileOutputStream(f, true);
            try {
                out.write(entry.getBytes(StandardCharsets.UTF_8));
            } finally {
                out.close();
            }
            trimIfLarge(f, MAX_ATTEMPTS_LOG_BYTES);
        } catch (IOException e) {
            Log.w(TAG, "appendAttemptLog failed: " + e);
        }
    }

    static void writeLastRun(Context ctx, String output) {
        byte[] bytes = output == null ? new byte[0] : output.getBytes(StandardCharsets.UTF_8);
        if (bytes.length > MAX_LAST_RUN_BYTES) {
            byte[] cut = new byte[MAX_LAST_RUN_BYTES];
            System.arraycopy(bytes, bytes.length - MAX_LAST_RUN_BYTES, cut, 0, MAX_LAST_RUN_BYTES);
            bytes = cut;
        }
        writeFileAtomic(new File(dir(ctx), LAST_RUN_LOG), bytes);
    }

    static String readLastRun(Context ctx) {
        String text = readSmallFile(new File(dir(ctx), LAST_RUN_LOG), MAX_LAST_RUN_BYTES);
        return text == null ? "" : text;
    }

    static String readAttemptsLog(Context ctx) {
        String text = readSmallFile(new File(dir(ctx), ATTEMPTS_LOG), MAX_ATTEMPTS_LOG_BYTES);
        return text == null ? "" : text;
    }

    static String readSmallFile(File f, int maxBytes) {
        FileInputStream in = null;
        try {
            in = new FileInputStream(f);
            ByteArrayOutputStream bos = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            int n;
            while (bos.size() < maxBytes && (n = in.read(buf)) > 0) {
                bos.write(buf, 0, n);
            }
            return new String(bos.toByteArray(), StandardCharsets.UTF_8);
        } catch (IOException | SecurityException e) {
            return null;
        } finally {
            if (in != null) {
                try {
                    in.close();
                } catch (IOException ignored) {
                }
            }
        }
    }

    private static void writeFileAtomic(File f, byte[] data) {
        File tmp = new File(f.getParentFile(), f.getName() + ".tmp");
        FileOutputStream out = null;
        try {
            out = new FileOutputStream(tmp);
            out.write(data);
            out.getFD().sync();
            out.close();
            out = null;
            if (!tmp.renameTo(f)) {
                // rename over an existing file works on Linux; fall back to direct write
                out = new FileOutputStream(f);
                out.write(data);
                out.close();
                out = null;
                tmp.delete();
            }
        } catch (IOException e) {
            Log.w(TAG, "writeFileAtomic " + f + " failed: " + e);
            if (out != null) {
                try {
                    out.close();
                } catch (IOException ignored) {
                }
            }
        }
    }

    private static void trimIfLarge(File f, int maxBytes) {
        if (f.length() <= maxBytes) {
            return;
        }
        try {
            FileInputStream in = new FileInputStream(f);
            byte[] buf = new byte[maxBytes];
            int off = 0;
            int n;
            while (off < maxBytes && (n = in.read(buf, off, maxBytes - off)) > 0) {
                off += n;
            }
            in.close();
            int keep = off - maxBytes / 2;
            if (keep < 0) {
                keep = 0;
            }
            FileOutputStream out = new FileOutputStream(f, false);
            out.write(buf, keep, off - keep);
            out.close();
        } catch (IOException ignored) {
        }
    }
}
