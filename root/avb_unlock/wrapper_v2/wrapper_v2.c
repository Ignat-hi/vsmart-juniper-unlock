/*
 * wrapper_v2.c — v2 first-stage /init wrapper ("head controller") for
 * Vsmart Joy 4 (juniper), SM6125, stock Android 10 (API 29).
 *
 * Same skeleton as v1 (root/avb_unlock/boot_init_wrapper.c):
 *
 *   /init (this wrapper) --fork--> watcher    (v1: BLKROSET on recovery)
 *                         --fork--> controller (v2: root re-launch)
 *                         --exec--> /init.real (stock first-stage init, PID 1)
 *
 * Both children are forked BEFORE the SELinux policy is loaded, so they run
 * in the kernel domain (u:r:kernel:s0).  The watcher is the v1 code,
 * unchanged.  The controller is the v2 addition:
 *
 *   1. Wait (kernel domain) until /system is mounted and the SELinux policy
 *      is live.  Policy load creates the class directories in selinuxfs
 *      (sel_make_classes); /sys/fs/selinux/class/file is a stat-able probe
 *      the kernel domain is allowed to look at, whereas reading the binary
 *      policy is not allowed.
 *   2. socketpair(AF_UNIX, SOCK_SEQPACKET) + fork.  The child dup2()s one
 *      end to fd 9 (no FD_CLOEXEC) and execs
 *          /system/bin/init subcontext u:r:init:s0 9
 *      i.e. the stock init "subcontext" mode: a tiny init-domain process
 *      that speaks the SubcontextCommand/SubcontextReply protobuf protocol
 *      on fd 9 and has the normal builtin function map.  kernel -> init is
 *      a stock type transition:
 *          type_transition kernel init_exec:process init;
 *          allow kernel init:process { rlimitinh share siginh transition };
 *          allow kernel init_exec:file { execute getattr map open read ... };
 *          allow init init_exec:file { entrypoint execute ... };
 *      The kernel-created socketpair is usable from the init domain because
 *      SELinux sock_has_perm() returns 0 when the socket's SID is
 *      SECINITSID_KERNEL (the socketpair is owned by the kernel SID).
 *   3. The controller (still kernel domain) sends one hand-encoded
 *      SubcontextCommand{ execute_command { args = [...] } }:
 *        exec u:r:shell:s0 2000 2000 <11 supp gids> -- /system/bin/sh -c <script>
 *      The subcontext init runs the "exec" builtin -> Service::ExecStart(),
 *      which forks a one-shot service with uid/gid 2000 (shell), the
 *      adb-shell supplementary gids and setexeccon("u:r:shell:s0"), then
 *      execs /system/bin/sh -c <script>.  The service inherits the caller's
 *      mount namespace (the bootstrap namespace the controller lives in),
 *      so it sees /system and, once mounted, /data.
 *   4. The script (shell domain, uid 2000) closes the inherited fd 9, waits
 *      up to 30 min for /data/local/tmp/juniper_root, then runs the KGSL
 *      exploit once, logging to /data/local/tmp/juniper_head_v2.log.
 *   5. The controller reads the SubcontextReply (poll timeout 15 s), closes
 *      its end (the subcontext process then exits) and _exit(0).
 *
 * IMPORTANT: init's ExpandArgsAndExecv() runs expand_props() over every
 * argument after argv[0] before execv().  expand_props treats a single '$'
 * as a property reference ("$x.y" or "${x.y}") and LOG(FATAL)s on an empty
 * property.  Therefore every literal '$' of the shell script is written as
 * "$$" in kV2Script; expand_props turns "$$" back into "$".  Do not add a
 * bare '$' or "${" to kV2Script.
 *
 * The wrapper never creates /dev nodes: stock FirstStageMain() CHECKCALLs
 * mknod() and calls LOG(FATAL) on EEXIST.
 *
 * Build (from the repo root):
 *   root/tools/zig-x86_64-windows-0.14.1/zig.exe cc -target aarch64-linux-musl \
 *       -static -Os -s -Wall -Wextra -o wrapper_v2 wrapper_v2.c
 */
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/fs.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <sys/types.h>
#include <unistd.h>

/* ====================================================================== */
/* v1 — unchanged watcher: BLKROSET(1) on recovery + bind-mount fallback   */
/* ====================================================================== */

/* Write one "juniper_boot: <msg>" line to the kernel log.  /dev/kmsg is
 * created by the stock first-stage init a little after us, so retry briefly. */
static void kmsg(const char *msg) {
    char buf[256];
    int n = snprintf(buf, sizeof(buf), "juniper_boot: %s\n", msg);
    if (n <= 0) return;
    for (int i = 0; i < 2000; i++) {
        int fd = open("/dev/kmsg", O_WRONLY | O_CLOEXEC);
        if (fd >= 0) {
            ssize_t r = write(fd, buf, (size_t)n);
            (void)r;
            close(fd);
            return;
        }
        usleep(1000);
    }
}

static int read_small(const char *path, char *buf, size_t len) {
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    ssize_t n = read(fd, buf, len - 1);
    close(fd);
    if (n < 0) return -1;
    buf[n] = 0;
    return (int)n;
}

/* Set BLKROSET(1) on devpath; returns 1 if the device reports read-only. */
static int set_ro(const char *devpath) {
    int fd = open(devpath, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    int one = 1, rb = -1;
    int r1 = ioctl(fd, BLKROSET, &one);
    int r2 = ioctl(fd, BLKROGET, &rb);
    int e = errno;
    close(fd);
    if (r1 != 0 || r2 != 0) {
        errno = e;
        return -1;
    }
    return rb;
}

/* Returns 1 when recovery is read-only, else 0.  *saw_sysfs is set when the
 * PARTNAME=recovery uevent was found (even if the node could not be made). */
static int try_recovery_ro(int *saw_sysfs) {
    static const char *names[] = {
        "/dev/block/by-name/recovery",
        "/dev/block/bootdevice/by-name/recovery",
    };
    for (int i = 0; i < 2; i++) {
        if (access(names[i], F_OK) == 0 && set_ro(names[i]) == 1) return 1;
    }
    DIR *d = opendir("/sys/class/block");
    if (!d) return 0;
    struct dirent *de;
    while ((de = readdir(d)) != NULL) {
        if (de->d_name[0] == '.') continue;
        char p[256], buf[512];
        snprintf(p, sizeof(p), "/sys/class/block/%s/uevent", de->d_name);
        if (read_small(p, buf, sizeof(buf)) <= 0) continue;
        char *pn = strstr(buf, "PARTNAME=recovery");
        if (!pn) continue;
        if (pn != buf && pn[-1] != '\n') continue;
        char *e = strchr(pn, '\n');
        if (e) *e = 0;
        if (strcmp(pn, "PARTNAME=recovery") != 0) continue;
        *saw_sysfs = 1;
        unsigned maj = 0, min = 0;
        char *m = strstr(buf, "MAJOR=");
        if (m) maj = (unsigned)strtoul(m + 6, NULL, 10);
        char *n = strstr(buf, "MINOR=");
        if (n) min = (unsigned)strtoul(n + 6, NULL, 10);
        closedir(d);
        if (maj == 0) return 0;
        const char *node = "/dev/juniper_recblk";
        unlink(node);
        if (mknod(node, S_IFBLK | 0600, makedev(maj, min)) != 0) return 0;
        return set_ro(node) == 1 ? 1 : 0;
    }
    closedir(d);
    return 0;
}

static void watcher(void) {
    int saw = 0, ok = 0;
    for (int i = 0; i < 30000 && !ok; i++) {
        ok = try_recovery_ro(&saw);
        if (!ok) usleep(1000);
    }
    kmsg(ok ? "BLKROSET recovery=1 ok"
            : (saw ? "BLKROSET recovery FAILED" : "recovery partition not found"));

    /* Fallback: neutralise install-recovery.sh once /system is mounted. */
    for (int i = 0; i < 30000; i++) {
        if (access("/system/bin/install-recovery.sh", F_OK) == 0) {
            const char *noop = "/debug_ramdisk/.juniper_noop.sh";
            int fd = open(noop, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0755);
            if (fd >= 0) {
                const char *body = "#!/system/bin/sh\nexit 0\n";
                ssize_t r = write(fd, body, strlen(body));
                (void)r;
                close(fd);
                chmod(noop, 0755);
                if (mount(noop, "/system/bin/install-recovery.sh", NULL, MS_BIND, NULL) == 0) {
                    kmsg("bind-mount install-recovery.sh noop ok");
                } else {
                    char b[96];
                    snprintf(b, sizeof(b), "bind-mount install-recovery.sh failed errno=%d", errno);
                    kmsg(b);
                }
            }
            break;
        }
        usleep(1000);
    }
    _exit(0);
}

/* ====================================================================== */
/* v2 — controller: become init domain via "init subcontext", ask it to    */
/*      exec a shell script as uid 2000 u:r:shell:s0                       */
/* ====================================================================== */

/* Best-effort one-shot kmsg write.  Before the policy is loaded this works
 * (we are kernel domain, no checks yet); after the policy is loaded the
 * kernel domain has no kmsg_device permission, so it silently fails (one
 * avc denial at most).  Never retries, never blocks. */
static void kmsg_once(const char *msg) {
    char buf[320];
    int n = snprintf(buf, sizeof(buf), "juniper_boot: %s\n", msg);
    if (n <= 0) return;
    int fd = open("/dev/kmsg", O_WRONLY | O_CLOEXEC);
    if (fd < 0) return;
    ssize_t r = write(fd, buf, (size_t)n);
    (void)r;
    close(fd);
}

#define V2_FD 9          /* fd number the subcontext init talks on (single digit for mksh) */
#define V2_MSG_MAX 4096  /* init's ReadMessage/SendMessage buffer size (subcontext.cpp) */
#define V2_REPLY_TIMEOUT_MS 15000
#define V2_READY_TIMEOUT_MS 120000

/* --- minimal protobuf wire encoding (SubcontextCommand) --------------- */

static size_t v2_varint_len(uint64_t v) {
    size_t n = 1;
    while (v >= 0x80) {
        v >>= 7;
        n++;
    }
    return n;
}

static size_t v2_put_varint(uint8_t *p, uint64_t v) {
    size_t n = 0;
    do {
        uint8_t b = (uint8_t)(v & 0x7f);
        v >>= 7;
        if (v) b |= 0x80;
        p[n++] = b;
    } while (v);
    return n;
}

/* SubcontextCommand { oneof command { ExecuteCommand execute_command = 1; } }
 * ExecuteCommand    { repeated string args = 1; }
 * -> 0x0A <len> [ 0x0A <len> <bytes> ] * nargs
 * Returns the message length, or -1 if it does not fit in cap. */
static ssize_t v2_build_exec(char *const *args, int nargs, uint8_t *out, size_t cap) {
    size_t inner = 0;
    for (int i = 0; i < nargs; i++) {
        size_t l = strlen(args[i]);
        inner += 1 + v2_varint_len(l) + l;
    }
    size_t head = 1 + v2_varint_len(inner);
    if (head + inner > cap) return -1;
    size_t pos = 0;
    out[pos++] = 0x0A; /* field 1, wire type 2: execute_command */
    pos += v2_put_varint(out + pos, inner);
    for (int i = 0; i < nargs; i++) {
        size_t l = strlen(args[i]);
        out[pos++] = 0x0A; /* field 1, wire type 2: args[i] */
        pos += v2_put_varint(out + pos, l);
        memcpy(out + pos, args[i], l);
        pos += l;
    }
    return (ssize_t)pos;
}

/* --- minimal protobuf wire decoding (SubcontextReply) ------------------ */

struct v2_reply {
    int parsed;     /* saw a success bool or a failure message */
    int success;    /* reply.success == true */
    int failure;    /* reply.failure present */
    int err_errno;  /* failure.error_errno */
    char err[160];  /* failure.error_string (truncated) */
};

static int v2_pb_varint(const uint8_t *b, size_t len, size_t *pos, uint64_t *val) {
    uint64_t v = 0;
    int shift = 0;
    while (*pos < len && shift < 64) {
        uint8_t c = b[(*pos)++];
        v |= (uint64_t)(c & 0x7f) << shift;
        if (!(c & 0x80)) {
            *val = v;
            return 0;
        }
        shift += 7;
    }
    return -1;
}

static int v2_pb_skip(const uint8_t *b, size_t len, size_t *pos, int wt) {
    uint64_t v;
    switch (wt) {
    case 0:
        return v2_pb_varint(b, len, pos, &v);
    case 1:
        if (len - *pos < 8) return -1;
        *pos += 8;
        return 0;
    case 2:
        if (v2_pb_varint(b, len, pos, &v) != 0) return -1;
        if (v > len - *pos) return -1;
        *pos += (size_t)v;
        return 0;
    case 5:
        if (len - *pos < 4) return -1;
        *pos += 4;
        return 0;
    default:
        return -1;
    }
}

/* SubcontextReply.Failure { optional string error_string = 1; optional int32 error_errno = 2; } */
static void v2_parse_failure(const uint8_t *b, size_t len, struct v2_reply *r) {
    size_t p = 0;
    r->failure = 1;
    while (p < len) {
        uint64_t key, v;
        if (v2_pb_varint(b, len, &p, &key) != 0) return;
        int field = (int)(key >> 3), wt = (int)(key & 7);
        if (field == 1 && wt == 2) {
            if (v2_pb_varint(b, len, &p, &v) != 0) return;
            if (v > len - p) return;
            size_t cl = (size_t)v < sizeof(r->err) - 1 ? (size_t)v : sizeof(r->err) - 1;
            memcpy(r->err, b + p, cl);
            r->err[cl] = '\0';
            p += (size_t)v;
        } else if (field == 2 && wt == 0) {
            if (v2_pb_varint(b, len, &p, &v) != 0) return;
            r->err_errno = (int)v;
        } else if (v2_pb_skip(b, len, &p, wt) != 0) {
            return;
        }
    }
}

/* SubcontextReply { oneof reply { bool success = 1; Failure failure = 2; ... }
 *                   repeated PropertyToSet properties_to_set = 4; } */
static void v2_parse_reply(const uint8_t *b, size_t len, struct v2_reply *r) {
    size_t p = 0;
    memset(r, 0, sizeof(*r));
    while (p < len) {
        uint64_t key, v;
        if (v2_pb_varint(b, len, &p, &key) != 0) return;
        int field = (int)(key >> 3), wt = (int)(key & 7);
        if (field == 1 && wt == 0) {
            if (v2_pb_varint(b, len, &p, &v) != 0) return;
            r->parsed = 1;
            r->success = (v != 0);
        } else if (field == 2 && wt == 2) {
            if (v2_pb_varint(b, len, &p, &v) != 0) return;
            if (v > len - p) return;
            v2_parse_failure(b + p, (size_t)v, r);
            r->parsed = 1;
            p += (size_t)v;
        } else if (v2_pb_skip(b, len, &p, wt) != 0) {
            return;
        }
    }
}

/* --- readiness: /system mounted and SELinux policy loaded -------------- */

/* stat() is checked against the live policy:
 *   kernel -> system_file:dir  search/getattr  (allow domain system_file:dir ...)
 *   kernel -> init_exec:file   getattr         (allow kernel init_exec:file ...)
 *   kernel -> selinuxfs:dir    search/getattr  (allow kernel selinuxfs:dir ...)
 * The class directory entries (class/file, ...) are created by
 * sel_make_classes() when the policy is loaded; before that the directory is
 * empty.  Reading /sys/fs/selinux/policy would need a permission the kernel
 * domain does not have. */
static int v2_ready(void) {
    struct stat st;
    if (stat("/system/bin/init", &st) != 0) return 0;
    if ((st.st_mode & (S_IXUSR | S_IXGRP | S_IXOTH)) == 0) return 0;
    if (stat("/sys/fs/selinux/class/file", &st) != 0) return 0;
    return 1;
}

static int v2_wait_ready(int timeout_ms) {
    for (int waited = 0; waited <= timeout_ms; waited += 20) {
        if (v2_ready()) return 0;
        usleep(20000);
    }
    return -1;
}

/* --- the script handed to /system/bin/sh -c ---------------------------- */
/* Every literal '$' is doubled: init's expand_props() collapses "$$" -> "$"
 * before execv() and would treat a single '$' as a property reference.    */
static const char kV2Script[] =
    "exec 2>/dev/null; exec 9>&-; "
    "PATH=/system/bin:/system/xbin:/vendor/bin; export PATH; "
    "L=/data/local/tmp/juniper_head_v2.log; "
    "i=0; while [ ! -d /data/local/tmp ] && [ $$i -lt 1800 ]; do sleep 1; i=$$((i+1)); done; "
    "echo \"head_v2 start uid=$$(id -u) g=$$(id -G) ctx=$$(cat /proc/self/attr/current 2>/dev/null) t=$$(date)\" >> $$L; "
    "B=; i=0; while [ $$i -lt 1800 ]; do "
    "for b in /data/local/tmp/juniper_root /data/local/tmp/juniper_root_v4 /data/local/tmp/juniper_root_v3; do "
    "if [ -x \"$$b\" ]; then B=$$b; break; fi; done; "
    "[ -n \"$$B\" ] && break; sleep 1; i=$$((i+1)); done; "
    "if [ -z \"$$B\" ]; then echo \"head_v2: exploit binary not found t=$$(date)\" >> $$L; exit 1; fi; "
    "echo \"head_v2: running $$B t=$$(date)\" >> $$L; "
    "\"$$B\" >> $$L 2>&1; "
    "echo \"head_v2: rc=$$? bin=$$B t=$$(date)\" >> $$L";

/* Supplementary gids of an adb shell (uid 2000): input, log, adb, sdcard_rw,
 * sdcard_r, net_bt_admin, net_bt, inet, net_bw_stats, readproc, uhid. */
static const char *const kV2Gids[] = {
    "1004", "1007", "1011", "1015", "1028",
    "3001", "3002", "3003", "3006", "3009", "3011",
};

/* One round of the subcontext exchange.
 * Returns 1 if init accepted the exec (reply.success == true),
 *         0 if init refused it (reply.failure),
 *        -1 if no usable reply. */
static int v2_subcontext_once(void) {
    int sv[2];
    if (socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0, sv) != 0) return -1;

    pid_t pid = fork();
    if (pid < 0) {
        close(sv[0]);
        close(sv[1]);
        return -1;
    }
    if (pid == 0) {
        /* Child: become the stock init subcontext process (init domain). */
        close(sv[0]);
        if (sv[1] != V2_FD) {
            if (dup2(sv[1], V2_FD) < 0) _exit(127);
            close(sv[1]);
        }
        fcntl(V2_FD, F_SETFD, 0); /* keep fd 9 across exec */
        char fdstr[8];
        snprintf(fdstr, sizeof(fdstr), "%d", V2_FD);
        char *av[] = {"/system/bin/init", "subcontext", "u:r:init:s0", fdstr, NULL};
        execv(av[0], av);
        _exit(127);
    }
    close(sv[1]);

    char *av[24];
    int n = 0;
    av[n++] = (char *)"exec";
    av[n++] = (char *)"u:r:shell:s0";
    av[n++] = (char *)"2000";
    av[n++] = (char *)"2000";
    for (size_t i = 0; i < sizeof(kV2Gids) / sizeof(kV2Gids[0]); i++) av[n++] = (char *)kV2Gids[i];
    av[n++] = (char *)"--";
    av[n++] = (char *)"/system/bin/sh";
    av[n++] = (char *)"-c";
    av[n++] = (char *)kV2Script;

    uint8_t msg[V2_MSG_MAX];
    ssize_t mlen = v2_build_exec(av, n, msg, sizeof(msg));
    if (mlen <= 0) {
        close(sv[0]);
        return -1;
    }
    if (send(sv[0], msg, (size_t)mlen, MSG_NOSIGNAL) != mlen) {
        close(sv[0]);
        return -1;
    }

    int rc = -1;
    struct pollfd pfd;
    pfd.fd = sv[0];
    pfd.events = POLLIN;
    pfd.revents = 0;
    if (poll(&pfd, 1, V2_REPLY_TIMEOUT_MS) > 0) {
        uint8_t rbuf[V2_MSG_MAX];
        ssize_t r = recv(sv[0], rbuf, sizeof(rbuf), 0);
        if (r > 0) {
            struct v2_reply rep;
            v2_parse_reply(rbuf, (size_t)r, &rep);
            if (rep.parsed && rep.success && !rep.failure) {
                kmsg_once("v2: subcontext reply success=true");
                rc = 1;
            } else if (rep.parsed) {
                char b[256];
                snprintf(b, sizeof(b), "v2: subcontext reply failure errno=%d: %.180s",
                         rep.err_errno, rep.err);
                kmsg_once(b);
                rc = 0;
            }
        }
    }
    close(sv[0]);
    return rc;
}

static void controller(void) {
    kmsg("v2 controller start");
    if (v2_wait_ready(V2_READY_TIMEOUT_MS) != 0) {
        kmsg_once("v2: system+policy not ready after 120s, giving up");
        _exit(0);
    }
    kmsg_once("v2: system+policy ready, sending subcontext exec");
    int rc = -1;
    for (int attempt = 1; attempt <= 2; attempt++) {
        rc = v2_subcontext_once();
        if (rc != -1) break; /* success or an explicit refusal: retrying is pointless */
        usleep(500000);
    }
    if (rc != 1) kmsg_once("v2: subcontext exec not accepted");
    _exit(0);
}

int main(int argc, char **argv) {
    (void)argc;
    pid_t p = fork();
    if (p == 0) watcher();
    p = fork();
    if (p == 0) controller();
    execv("/init.real", argv);
    execl("/init.real", "/init", (char *)NULL);
    kmsg("exec /init.real FAILED");
    for (;;) pause();
    return 0;
}
