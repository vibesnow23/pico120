#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>

/* libpxrcompositor.so code offsets */
#define OFF_A 0x9ccd0ULL   /* applyRate: fcmp s9, s0  -> fcmp s9, s9  (accept 120) */
#define OFF_B 0x9cb28ULL   /* ramp:      fadd s8, s0, s1 -> ldr s8, [x0, #0x10] (jump to target) */
#define OFF_C 0x248b8ULL   /* setRecordRate unknown-rate: fadd s0,s0,s8 -> ldr s0,[x19,#0x10] */
#define OFF_D 0x9c900ULL   /* pxrSetDisplayFrequencyInternal: tbnz(force) -> b (always apply) */
#define OFF_E 0x2b154ULL   /* pxr_set_config case 8: bl 0x9cd78 (Engine call setDisplayFrequency) -> nop */
#define OFF_E2 0x2b170ULL  /* pxr_set_config case 8: fcmp s8, s0 -> fcmp s0, s0 (always "same" => success) */
#define GRAD_OFF 0x218e80ULL

static const uint32_t A_ORIG  = 0x1e202120u, A_PATCH = 0x1e292120u;
static const uint32_t B_ORIG  = 0x1e212808u, B_PATCH = 0xbd401008u;
static const uint32_t C_ORIG  = 0x1e282800u, C_PATCH = 0xbd401260u;
static const uint32_t D_ORIG  = 0x370005b3u, D_PATCH = 0x1400002du;
static const uint32_t E_ORIG  = 0x9401c709u, E_PATCH = 0xd503201fu;
static const uint32_t E2_ORIG = 0x1e202100u, E2_PATCH = 0x1e202000u;

enum { ACT_FIND, ACT_PATCH, ACT_RESTORE, ACT_STATE, ACT_GRAD, ACT_SETGRAD, ACT_FULL, ACT_UNFULL, ACT_NOP8, ACT_UN8, ACT_NOP8OK, ACT_UN8OK };
static const char *acts[] = {"find","patch","restore","state","grad","setgrad","full","unfull","nop8","un8","nop8ok","un8ok"};

static int open_mem(int pid) {
    char mm[64];
    snprintf(mm, sizeof mm, "/proc/%d/mem", pid);
    return open(mm, O_RDWR);
}

static unsigned long long find_bias(int pid) {
    char mp[64];
    snprintf(mp, sizeof mp, "/proc/%d/maps", pid);
    FILE *f = fopen(mp, "r");
    if (!f) { perror("maps"); return 0; }
    char line[1024];
    while (fgets(line, sizeof line, f)) {
        unsigned long long s = 0, e = 0, off = 0;
        char perms[8] = {0};
        char rest[900] = {0};
        int n = sscanf(line, "%llx-%llx %7s %llx %*s %*s %899[^\n]", &s, &e, perms, &off, rest);
        if (n < 5) continue;
        (void)off; (void)e;
        if (!strstr(rest, "XRRuntime.apk")) continue;
        if (!strstr(perms, "xp")) continue;
        uint32_t probe = 0;
        int pfd = open_mem(pid);
        if (pfd >= 0) {
            if (pread(pfd, &probe, 4, (off_t)(s + OFF_A)) != 4) probe = 0;
            close(pfd);
        }
        if (probe != A_ORIG && probe != A_PATCH) continue;
        fclose(f);
        return s;
    }
    fclose(f);
    return 0;
}

static int rdw(int fd, unsigned long long va, uint32_t *v) {
    return pread(fd, v, 4, (off_t)va) == 4 ? 0 : -1;
}
static int wrw(int fd, unsigned long long va, uint32_t v) {
    uint32_t rb = 0;
    if (pwrite(fd, &v, 4, (off_t)va) != 4) return -1;
    if (rdw(fd, va, &rb) != 0) return -1;
    return rb == v ? 0 : -2;
}

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: %s <pid> find|patch|restore|state|grad|setgrad|full|unfull [val]\n", argv[0]); return 2; }
    int pid = atoi(argv[1]);
    const char *act = argv[2];
    int a = -1;
    for (int i = 0; i < 12; i++) if (!strcmp(act, acts[i])) a = i;
    if (a < 0) { fprintf(stderr, "bad action\n"); return 2; }

    unsigned long long bias = find_bias(pid);
    if (!bias) { printf("no pxrcompositor mapping in pid %d\n", pid); return 1; }
    int fd = open_mem(pid);
    if (fd < 0) { perror("mem"); return 1; }
    printf("bias=%llx\n", bias);

    if (a == ACT_NOP8 || a == ACT_UN8 || a == ACT_NOP8OK || a == ACT_UN8OK) {
        int on = (a == ACT_NOP8 || a == ACT_NOP8OK);
        int both = (a == ACT_NOP8OK || a == ACT_UN8OK);
        unsigned long long vae = bias + OFF_E;
        uint32_t cur = 0;
        if (rdw(fd, vae, &cur) != 0) { printf("E read fail errno=%d\n", errno); close(fd); return 1; }
        uint32_t want = on ? E_PATCH : E_ORIG;
        printf("E(setConfig8) vaddr=%llx value=0x%08x want=0x%08x\n", vae, cur, want);
        if (cur != want) {
            int rc = wrw(fd, vae, want);
            printf("E write rc=%d %s\n", rc, rc == 0 ? "OK" : (rc == -2 ? "MISMATCH" : "FAIL"));
            if (rc) { close(fd); return 1; }
        }
        if (both) {
            unsigned long long vae2 = bias + OFF_E2;
            uint32_t cur2 = 0;
            if (rdw(fd, vae2, &cur2) != 0) { printf("E2 read fail errno=%d\n", errno); close(fd); return 1; }
            uint32_t want2 = on ? E2_PATCH : E2_ORIG;
            printf("E2(cmp) vaddr=%llx value=0x%08x want=0x%08x\n", vae2, cur2, want2);
            if (cur2 != want2) {
                int rc = wrw(fd, vae2, want2);
                printf("E2 write rc=%d %s\n", rc, rc == 0 ? "OK" : (rc == -2 ? "MISMATCH" : "FAIL"));
                if (rc) { close(fd); return 1; }
            }
        }
        close(fd);
        return 0;
    }

    if (a == ACT_GRAD || a == ACT_SETGRAD) {
        unsigned long long va = bias + GRAD_OFF;
        float v = 0;
        if (rdw(fd, va, (uint32_t *)&v) != 0) { printf("read grad fail errno=%d\n", errno); close(fd); return 1; }
        printf("grad=%.6f\n", v);
        if (a == ACT_SETGRAD && argc >= 4) {
            float nv = strtof(argv[3], NULL);
            int rc = wrw(fd, va, *(uint32_t *)&nv);
            printf("setgrad %.6f rc=%d\n", nv, rc);
        }
        close(fd);
        return 0;
    }

    if (a == ACT_FULL || a == ACT_UNFULL) {
        int all = (a == ACT_FULL);
        unsigned long long va[4] = {bias + OFF_A, bias + OFF_B, bias + OFF_C, bias + OFF_D};
        uint32_t orig[4] = {A_ORIG, B_ORIG, C_ORIG, D_ORIG};
        uint32_t pat[4]  = {A_PATCH, B_PATCH, C_PATCH, D_PATCH};
        const char *nm[4] = {"A(applyRate)", "B(ramp)", "C(recordRate)", "D(forceApply)"};
        int bad = 0;
        for (int i = 0; i < 4; i++) {
            uint32_t cur = 0;
            if (rdw(fd, va[i], &cur) != 0) { printf("%s read fail errno=%d\n", nm[i], errno); bad = 1; continue; }
            uint32_t want = all ? pat[i] : orig[i];
            if (cur == want) { printf("%s already 0x%08x\n", nm[i], cur); continue; }
            int rc = wrw(fd, va[i], want);
            printf("%s 0x%08x -> 0x%08x rc=%d %s\n", nm[i], cur, want, rc,
                   rc == 0 ? "OK" : (rc == -2 ? "MISMATCH" : "FAIL"));
            if (rc) bad = 1;
        }
        close(fd);
        return bad;
    }

    /* A-only actions (legacy) */
    unsigned long long va = bias + OFF_A;
    uint32_t v = 0;
    if (rdw(fd, va, &v) != 0) { printf("read fail errno=%d\n", errno); close(fd); return 1; }
    printf("A vaddr=%llx value=0x%08x state=%s\n", va, v, v == A_PATCH ? "PATCHED" : (v == A_ORIG ? "ORIG" : "FOREIGN"));
    if (a == ACT_PATCH && v == A_ORIG) printf("write A rc=%d\n", wrw(fd, va, A_PATCH));
    if (a == ACT_RESTORE && v == A_PATCH) printf("write A rc=%d\n", wrw(fd, va, A_ORIG));
    close(fd);
    return 0;
}

