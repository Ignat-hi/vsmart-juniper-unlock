/* qsee_test.c - talk to the qseecom "keymaster" TA via /dev/qseecom.
 *
 * Replicates the Android libQSEEComAPI sequence (Android 10, qseeos >= 0x14):
 *   open /dev/qseecom -> GET_QSEOS_VERSION -> APP_LOADED_QUERY("keymaster")
 *   -> ion alloc (heap 27, QSECOM) -> mmap -> DMA_BUF sync
 *   -> SET_MEM_PARAM_REQ -> SEND_CMD_REQ({cmd,n phys,0x1000}).
 *
 * Modes:
 *   read              send keymaster cmd 0x202 (RPMB device-state read)
 *   write <file4096>  send keymaster cmd 0x203 (RPMB device-state write)
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/mman.h>

#define QSEECOM_IOCTL_GET_QSEOS_VERSION_REQ 0xc004970aUL
#define QSEECOM_IOCTL_APP_LOADED_QUERY_REQ  0xc048970fUL
#define QSEECOM_IOCTL_SEND_CMD_REQ          0xc0209703UL
#define QSEECOM_IOCTL_SET_MEM_PARAM_REQ     0xc0189708UL
#define ION_IOC_ALLOC                       0xc0184900UL
#define DMA_BUF_IOCTL_SYNC                  0x40086200UL

struct qseecom_qseos_app_load_query {
    char app_name[64];
    uint32_t app_id;
    uint32_t app_arch;
};

struct qseecom_send_cmd_req {
    void *cmd_req_buf;
    uint32_t cmd_req_len;
    uint32_t pad;
    void *resp_buf;
    uint32_t resp_len;
    uint32_t pad2;
};

struct qseecom_set_sb_mem_param_req {
    int32_t ifd_data_fd;
    uint32_t pad;
    void *virt_sb_base;
    uint32_t sb_len;
    uint32_t pad2;
};

struct ion_allocation_data {
    uint64_t len;
    uint32_t heap_id_mask;
    uint32_t flags;
    uint32_t fd;
    uint32_t unused;
};

static uint64_t virt_to_phys(void *addr)
{
    int pm = open("/proc/self/pagemap", O_RDONLY);
    if (pm < 0) {
        printf("pagemap open failed errno=%d\n", errno);
        return 0;
    }
    uint64_t ent = 0;
    off_t off = (off_t)(((uintptr_t)addr >> 12) * 8);
    ssize_t n = pread(pm, &ent, 8, off);
    close(pm);
    if (n != 8) {
        printf("pagemap pread failed n=%zd errno=%d\n", n, errno);
        return 0;
    }
    printf("pagemap[%p] entry=%016llx\n", addr, (unsigned long long)ent);
    if (!(ent & (1ULL << 63))) {
        printf("pagemap: page not present\n");
        return 0;
    }
    uint64_t pfn = ent & ((1ULL << 55) - 1);
    if (!pfn) {
        printf("pagemap: pfn hidden (0)\n");
        return 0;
    }
    return (pfn << 12) | ((uintptr_t)addr & 0xfff);
}

static void hexdump(const uint8_t *p, size_t n)
{
    for (size_t i = 0; i < n; i++) {
        if (i % 16 == 0)
            printf("%04zx: ", i);
        printf("%02x ", p[i]);
        if (i % 16 == 15)
            printf("\n");
    }
    if (n % 16)
        printf("\n");
}

int main(int argc, char **argv)
{
    int do_write = 0;
    const char *wfile = NULL;
    const char *appname = "keymaster";
    int ai = 1;
    if (argc >= 2 && strcmp(argv[1], "read") && strcmp(argv[1], "write")) {
        appname = argv[1];
        ai = 2;
    }
    if (argc > ai && !strcmp(argv[ai], "write")) {
        do_write = 1;
        if (argc > ai + 1) wfile = argv[ai + 1];
    }

    printf("qsee_test: mode=%s app=%s\n", do_write ? "write" : "read", appname);

    int qfd = open("/dev/qseecom", O_RDWR);
    printf("open /dev/qseecom = %d (errno=%d)\n", qfd, errno);
    if (qfd < 0) return 1;

    uint32_t ver = 0;
    int r = ioctl(qfd, QSEECOM_IOCTL_GET_QSEOS_VERSION_REQ, &ver);
    printf("GET_QSEOS_VERSION r=%d errno=%d ver=0x%x\n", r, errno, ver);

    struct qseecom_qseos_app_load_query q;
    memset(&q, 0, sizeof(q));
    strncpy(q.app_name, appname, sizeof(q.app_name) - 1);
    errno = 0;
    r = ioctl(qfd, QSEECOM_IOCTL_APP_LOADED_QUERY_REQ, &q);
    printf("APP_LOADED_QUERY r=%d errno=%d (%s) app_id=%u app_arch=%u\n",
           r, errno, strerror(errno), q.app_id, q.app_arch);

    int ifd = open("/dev/ion", O_RDWR);
    printf("open /dev/ion = %d (errno=%d)\n", ifd, errno);
    if (ifd < 0) return 1;

    const size_t SBLEN = 0x4000;      /* shared buffer: 16 KB */
    const size_t DATA_OFF = 0x1000;   /* 4K data buffer inside it */
    struct ion_allocation_data ad;
    memset(&ad, 0, sizeof(ad));
    ad.len = SBLEN;
    ad.heap_id_mask = 1u << 27;       /* ION_HEAP(ION_QSECOM_HEAP_ID) */
    ad.flags = 0;
    ad.fd = (uint32_t)-1;
    errno = 0;
    r = ioctl(ifd, ION_IOC_ALLOC, &ad);
    printf("ION_IOC_ALLOC r=%d errno=%d (%s) fd=%d\n", r, errno, strerror(errno), (int)ad.fd);

    int alloc_fd = (int)ad.fd;
    if (r != 0 || alloc_fd < 0) {
        /* try system heap 25 as fallback */
        memset(&ad, 0, sizeof(ad));
        ad.len = SBLEN;
        ad.heap_id_mask = 1u << 25;
        ad.flags = 0;
        ad.fd = (uint32_t)-1;
        errno = 0;
        r = ioctl(ifd, ION_IOC_ALLOC, &ad);
        printf("ION_IOC_ALLOC(heap25) r=%d errno=%d (%s) fd=%d\n", r, errno, strerror(errno), (int)ad.fd);
        alloc_fd = (int)ad.fd;
        if (r != 0 || alloc_fd < 0) return 1;
    }

    void *base = mmap(NULL, SBLEN, PROT_READ | PROT_WRITE, MAP_SHARED, alloc_fd, 0);
    printf("mmap = %p (errno=%d)\n", base, errno);
    if (base == MAP_FAILED) return 1;

    uint64_t sync_flags = 3; /* DMA_BUF_SYNC_START | READ | WRITE */
    errno = 0;
    r = ioctl(alloc_fd, DMA_BUF_IOCTL_SYNC, &sync_flags);
    printf("DMA_BUF_IOCTL_SYNC r=%d errno=%d\n", r, errno);

    struct qseecom_set_sb_mem_param_req mp;
    memset(&mp, 0, sizeof(mp));
    mp.ifd_data_fd = alloc_fd;
    mp.virt_sb_base = base;
    mp.sb_len = (uint32_t)SBLEN;
    errno = 0;
    r = ioctl(qfd, QSEECOM_IOCTL_SET_MEM_PARAM_REQ, &mp);
    printf("SET_MEM_PARAM_REQ r=%d errno=%d (%s)\n", r, errno, strerror(errno));
    if (r != 0) return 1;

    uint8_t *data = (uint8_t *)base + DATA_OFF;
    uint32_t *cmd = (uint32_t *)base;          /* offset 0 */
    uint32_t *rsp = (uint32_t *)((uint8_t *)base + 0x40);

    memset(base, 0, SBLEN);

    int stackvar = 0x1234;
    printf("pagemap of stack %p:\n", (void *)&stackvar);
    virt_to_phys(&stackvar);
    {
        void *anon = mmap(NULL, 0x2000, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        if (anon != MAP_FAILED) {
            *(volatile char *)anon = 1;
            *(volatile char *)((char *)anon + 0x1000) = 2;
            printf("anon mmap %p:\n", anon);
            virt_to_phys(anon);
            virt_to_phys((char *)anon + 0x1000);
        }
        printf("ion base %p before touch:\n", base);
        virt_to_phys(base);
    }
    printf("ion base after memset:\n");
    virt_to_phys(base);
    uint64_t dpa = virt_to_phys(data);
    printf("data virt=%p pfn_phys=%llx\n", data, (unsigned long long)dpa);
    {
        FILE *mf = fopen("/proc/self/maps", "r");
        if (mf) {
            char line[512];
            while (fgets(line, sizeof(line), mf)) {
                if (strstr(line, "ion") || strstr(line, "qsee") || strstr(line, "/dev/") || strstr(line, "-"))
                    printf("MAP: %s", line);
            }
            fclose(mf);
        }
    }

    if (do_write) {
        if (!wfile) { printf("write needs a file\n"); return 1; }
        int f = open(wfile, O_RDONLY);
        if (f < 0) { printf("open %s failed errno=%d\n", wfile, errno); return 1; }
        ssize_t n = read(f, data, 0x1000);
        close(f);
        printf("read %zd bytes from %s\n", n, wfile);
        if (n <= 0) return 1;
        cmd[0] = 0x203;
    } else {
        cmd[0] = 0x202;
    }
    cmd[1] = (uint32_t)dpa;
    cmd[2] = 0x1000;
    rsp[0] = 0xffffffff; rsp[1] = 0; rsp[2] = 0;

    struct qseecom_send_cmd_req scr;
    memset(&scr, 0, sizeof(scr));
    scr.cmd_req_buf = cmd;
    scr.cmd_req_len = 12;
    scr.resp_buf = rsp;
    scr.resp_len = 12;

    errno = 0;
    r = ioctl(qfd, QSEECOM_IOCTL_SEND_CMD_REQ, &scr);
    printf("SEND_CMD_REQ(cmd=0x%x ptr=%08x len=%u) r=%d errno=%d (%s)\n",
           cmd[0], cmd[1], cmd[2], r, errno, strerror(errno));
    printf("resp: %08x %08x %08x\n", rsp[0], rsp[1], rsp[2]);

    if (!do_write) {
        int found = 0;
        for (size_t i = 0; i + 13 <= 0x1000; i++) {
            if (!memcmp(data + i, "ANDROID-BOOT!", 13)) {
                printf("FOUND magic 'ANDROID-BOOT!' at offset 0x%zx\n", i);
                found = 1;
                break;
            }
        }
        if (!found) printf("magic not found in data buffer\n");
        printf("data[0..0x60]:\n");
        hexdump(data, 0x60);
        /* summarize nonzero ranges */
        size_t nz = 0, last = 0;
        for (size_t i = 0; i < 0x1000; i++)
            if (data[i]) { nz++; last = i; }
        printf("nonzero bytes=%zu last_nonzero=0x%zx\n", nz, last);
    }
    return 0;
}
