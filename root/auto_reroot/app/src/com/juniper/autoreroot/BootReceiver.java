package com.juniper.autoreroot;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

/**
 * Boot trigger + AlarmManager retry target.
 *
 * Manifest receiver (priority 1000, directBootAware):
 *   LOCKED_BOOT_COMPLETED  - earliest point after a reboot (before first unlock)
 *   BOOT_COMPLETED         - after the first unlock (confirmation / catch-up)
 * Internal (explicit) actions scheduled by RootBootService:
 *   ACTION_RETRY           - AlarmManager backoff ladder for the same boot
 *   ACTION_PING            - periodic liveness check (JobScheduler / manual)
 *   ACTION_RUN_NOW         - user pressed the button in MainActivity
 *
 * BOOT_COMPLETED is only delivered if the app was launched at least once and
 * is not in the stopped state (Android 8+ rule; opening MainActivity clears it).
 */
public class BootReceiver extends BroadcastReceiver {
    static final String ACTION_RETRY = "com.juniper.autoreroot.action.RETRY";
    static final String ACTION_PING = "com.juniper.autoreroot.action.PING";
    static final String ACTION_RUN_NOW = "com.juniper.autoreroot.action.RUN_NOW";

    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent != null ? intent.getAction() : null;
        Log.i(State.TAG, "BootReceiver action=" + action);
        if (action == null) {
            return;
        }
        switch (action) {
            case Intent.ACTION_LOCKED_BOOT_COMPLETED:
                RootBootService.start(context, RootBootService.ACTION_BOOT, action);
                break;
            case Intent.ACTION_BOOT_COMPLETED:
                RootBootService.start(context, RootBootService.ACTION_BOOT, action);
                break;
            case ACTION_RETRY:
                RootBootService.start(context, RootBootService.ACTION_RETRY, action);
                break;
            case ACTION_PING:
                RootBootService.start(context, RootBootService.ACTION_PING, action);
                break;
            case ACTION_RUN_NOW:
                RootBootService.start(context, RootBootService.ACTION_BOOT, action);
                break;
            default:
                Log.i(State.TAG, "BootReceiver ignored action=" + action);
                break;
        }
    }
}
