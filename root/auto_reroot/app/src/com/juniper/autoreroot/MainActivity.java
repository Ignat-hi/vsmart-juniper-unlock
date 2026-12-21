package com.juniper.autoreroot;

import android.app.Activity;
import android.graphics.Typeface;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.util.Map;

/**
 * One-screen status UI: last attempt result, sentinel, boot_id, attempts log
 * and the tail of the last exploit run.  No XML layout, no AndroidX.
 */
public class MainActivity extends Activity {
    private TextView statusView;
    private TextView logView;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable refresher = new Runnable() {
        @Override
        public void run() {
            refresh();
            handler.postDelayed(this, 1000);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        int pad = dp(12);
        root.setPadding(pad, pad, pad, pad);

        TextView title = new TextView(this);
        title.setText("Juniper AutoRoot — semi-permanent root prototype");
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        root.addView(title);

        statusView = new TextView(this);
        statusView.setTypeface(Typeface.MONOSPACE);
        statusView.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12);
        statusView.setTextIsSelectable(true);
        root.addView(statusView);

        LinearLayout buttons = new LinearLayout(this);
        buttons.setOrientation(LinearLayout.HORIZONTAL);
        buttons.setGravity(Gravity.CENTER_VERTICAL);

        Button runNow = new Button(this);
        runNow.setText("Run now");
        runNow.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                RootBootService.start(MainActivity.this, RootBootService.ACTION_BOOT, "ui-run-now");
            }
        });
        buttons.addView(runNow);

        Button ping = new Button(this);
        ping.setText("Ping");
        ping.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                RootBootService.start(MainActivity.this, RootBootService.ACTION_PING, "ui-ping");
            }
        });
        buttons.addView(ping);

        Button refresh = new Button(this);
        refresh.setText("Refresh");
        refresh.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                refresh();
            }
        });
        buttons.addView(refresh);
        root.addView(buttons);

        ScrollView scroll = new ScrollView(this);
        scroll.setLayoutParams(new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 0, 1.0f));
        logView = new TextView(this);
        logView.setTypeface(Typeface.MONOSPACE);
        logView.setTextSize(TypedValue.COMPLEX_UNIT_SP, 10);
        logView.setTextIsSelectable(true);
        scroll.addView(logView);
        root.addView(scroll);

        setContentView(root);
        RootBootService.scheduleLiveness(getApplicationContext());
    }

    private int dp(int v) {
        return (int) (v * getResources().getDisplayMetrics().density + 0.5f);
    }

    @Override
    protected void onResume() {
        super.onResume();
        handler.post(refresher);
    }

    @Override
    protected void onPause() {
        super.onPause();
        handler.removeCallbacks(refresher);
    }

    private void refresh() {
        Map<String, String> st = State.load(this);
        String bootId = State.readBootId();
        String sentinel = State.readSentinel();
        boolean sentinelOk = State.sentinelMatchesBoot(sentinel, bootId);
        boolean binPresent = ExploitRunner.binaryPresent(this);
        String bin = ExploitRunner.binaryPath(this);

        StringBuilder sb = new StringBuilder();
        sb.append("boot_id      : ").append(bootId).append('\n');
        sb.append("state boot   : ").append(nullToDash(st.get("boot_id"))).append('\n');
        sb.append("last result  : ").append(nullToDash(st.get("last_result"))).append('\n');
        sb.append("last time    : ").append(nullToDash(st.get("last_time"))).append('\n');
        sb.append("last exit    : ").append(nullToDash(st.get("last_exit"))).append('\n');
        sb.append("duration ms  : ").append(nullToDash(st.get("last_duration_ms"))).append('\n');
        sb.append("last marker  : ").append(nullToDash(st.get("last_marker"))).append('\n');
        sb.append("summary      : ").append(nullToDash(st.get("last_summary"))).append('\n');
        sb.append("attempts boot: ").append(nullToDash(st.get("attempts_boot")))
                .append("  total: ").append(nullToDash(st.get("attempts_total")))
                .append("  retry: ").append(nullToDash(st.get("retry_index"))).append('\n');
        sb.append("last check   : ").append(nullToDash(st.get("last_check")))
                .append(" ").append(nullToDash(st.get("last_check_result"))).append('\n');
        sb.append("binary       : ").append(bin).append(binPresent ? "  [present]" : "  [MISSING]").append('\n');
        sb.append("sentinel     : ").append(sentinel == null ? "(missing)" : sentinel).append('\n');
        sb.append("sentinel boot: ").append(sentinelOk ? "MATCH" : "no-match").append('\n');
        sb.append("sentinel mtime: ").append(State.fileMtimeMs(State.SENTINEL_PATH)).append('\n');
        statusView.setText(sb.toString());

        String attempts = State.readAttemptsLog(this);
        String lastRun = State.readLastRun(this);
        StringBuilder log = new StringBuilder();
        log.append("== attempts.log (tail) ==\n");
        log.append(tail(attempts, 6000));
        log.append("\n== last_run.log (tail) ==\n");
        log.append(tail(lastRun, 12000));
        logView.setText(log.toString());
    }

    private static String tail(String s, int max) {
        if (s == null) {
            return "";
        }
        if (s.length() <= max) {
            return s;
        }
        return "…" + s.substring(s.length() - max);
    }

    private static String nullToDash(String s) {
        return s == null ? "—" : s;
    }
}
