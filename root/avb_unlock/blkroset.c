#include <stdio.h>
#include <fcntl.h>
#include <sys/ioctl.h>
#include <linux/fs.h>
#include <unistd.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: %s dev [0|1]\n", argv[0]); return 2; }
    int ro = argc > 2 ? atoi(argv[2]) : 1;
    int fd = open(argv[1], O_RDONLY | O_CLOEXEC);
    if (fd < 0) { perror("open"); return 1; }
    if (ioctl(fd, BLKROSET, &ro) != 0) { perror("BLKROSET"); return 1; }
    int rb = -1;
    if (ioctl(fd, BLKROGET, &rb) != 0) { perror("BLKROGET"); return 1; }
    printf("BLKROSET(%d) -> BLKROGET=%d\n", ro, rb);
    close(fd);
    return 0;
}
