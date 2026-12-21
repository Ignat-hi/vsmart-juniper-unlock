package com.juniper.autoreroot;

import android.app.job.JobParameters;
import android.app.job.JobService;
import android.util.Log;

/**
 * Persisted periodic JobScheduler job (30 min): checks that the root daemon
 * is still alive and escalates to a re-exploit when it is gone.
 * The real work is done in the foreground service via ACTION_PING.
 */
public class LivenessJobService extends JobService {
    @Override
    public boolean onStartJob(JobParameters params) {
        Log.i(State.TAG, "liveness job fired, jobId=" + params.getJobId());
        RootBootService.start(this, RootBootService.ACTION_PING, "liveness-job");
        return false; // work handed off to RootBootService; job considered done
    }

    @Override
    public boolean onStopJob(JobParameters params) {
        return false;
    }
}
