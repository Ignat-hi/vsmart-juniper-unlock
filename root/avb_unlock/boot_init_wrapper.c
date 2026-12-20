/*
 * boot_init_wrapper.c — first-stage init wrapper for Vsmart Joy 4 (juniper).
 *
 * Installed in the boot ramdisk as /init; the stock first-stage init is kept
 * at /init.real and exec'd by the parent immediately (PID 1 stays the real
 * init).  The forked child is a tiny watcher that still runs before the
 * SELinux policy is loaded (kernel domain), so it can:
 *
 *   1. find the "recovery" block device via /sys/class/block/<dev>/uevent
 *      (PARTNAME=recovery), mknod it at /dev/juniper_recblk and set
 *      BLKROSET(1) on it.  Android's install-recovery.sh (applypatch) then
 *      fails with EPERM when it tries to overwrite the recovery partition
 *      with the stock image, so a testkey-signed TWRP stays in place.
 *   2. as a second line of defence, bind-mount a no-op script over
 *      /system/bin/install-recovery.sh as soon as /system is mounted.
 *
 * Both actions are logged to /dev/kmsg with the "juniper_boot:" prefix.
 *
 * Build: zig cc -target aarch64-linux-musl -static -O2 -Wall -Wextra \
 *            -o init_wrapper boot_init_wrapper.c
 */
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/fs.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <sys/types.h>
#include <unistd.h>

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

int main(int argc, char **argv) {
    (void)argc;
    pid_t p = fork();
    if (p == 0) watcher();
    execv("/init.real", argv);
    execl("/init.real", "/init", (char *)NULL);
    kmsg("exec /init.real FAILED");
    for (;;) pause();
    return 0;
}
