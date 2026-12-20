#!/system/bin/sh
T=/sys/kernel/debug/tracing
echo "tracing_on=$(cat $T/tracing_on 2>/dev/null)"
echo 1 > $T/events/scm/scm_call_start/enable 2>&1 && echo "enabled start" || echo "enable start failed"
echo 1 > $T/events/scm/scm_call_end/enable 2>&1 && echo "enabled end" || echo "enable end failed"
echo > $T/trace
echo 1 > $T/tracing_on
/data/local/tmp/qsee_test keymaster64
echo "rc=$?"
echo 0 > $T/tracing_on
echo 0 > $T/events/scm/scm_call_start/enable
echo 0 > $T/events/scm/scm_call_end/enable
echo "=== trace tail ==="
tail -60 $T/trace
