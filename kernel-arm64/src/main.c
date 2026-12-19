/* SXOS1 for ARM64 —— 同一套界面跑在 ARM 上（QEMU virt + ramfb）
 * 目标：证明内核可移植到 aarch64，这正是骁龙/天玑（都是 ARM64）的地基
 */
#include "glyphs.h"
typedef unsigned char  u8;
typedef unsigned short u16;
typedef unsigned int   u32;
typedef unsigned long long u64;

#define UART0   0x09000000UL        /* PL011 */
#define RTC0    0x09010000UL        /* PL031  */
#define FWCFG   0x09020000UL        /* fw_cfg (QEMU virt) */

/* ------------------------- 串口 ------------------------- */
static volatile u32 *const U = (volatile u32 *)UART0;
static void uart_init(void) {
    U[0x30 / 4] = 0;        /* CR   */
    U[0x24 / 4] = 13;       /* IBRD */
    U[0x28 / 4] = 1;        /* FBRD */
    U[0x2C / 4] = 0x70;     /* LCRH: 8N1, FIFO */
    U[0x30 / 4] = 0x301;    /* CR: UARTEN|TXE|RXE */
}
static void uputc(char c) {
    while (U[0x18 / 4] & (1 << 5)) {}   /* TXFF */
    U[0] = (u8)c;
}
static void uputs(const char *s) { while (*s) uputc(*s++); }
static void uputhex(u32 v) {
    uputs("0x");
    for (int i = 28; i >= 0; i -= 4) uputc("0123456789abcdef"[(v >> i) & 15]);
}
static void uputu(u32 v) {
    char b[12]; int i = 0;
    if (!v) { uputc('0'); return; }
    while (v) { b[i++] = '0' + v % 10; v /= 10; }
    while (i) uputc(b[--i]);
}

/* ------------------------- fw_cfg / ramfb ------------------------- */
static inline u16 bswap16(u16 v) { return (u16)((v >> 8) | (v << 8)); }
static inline u32 bswap32(u32 v) { return __builtin_bswap32(v); }
static inline u64 bswap64(u64 v) { return __builtin_bswap64(v); }

struct dma_acc { u32 control; u32 length; u64 address; } __attribute__((aligned(16)));

/* control 位：ERROR 1, READ 2, SKIP 4, SELECT 8, WRITE 0x10 */
static int fw_dma(u16 sel, void *buf, u32 len, int write) {
    struct dma_acc d;
    d.control = bswap32(((u32)sel << 16) | (write ? 0x10 : 0x02) | 0x08);
    d.length  = bswap32(len);
    d.address = bswap64((u64)buf);
    *(volatile u64 *)(FWCFG + 0x10) = (u64)&d;
    for (volatile int i = 0; i < 10000000; i++) {
        u32 c = bswap32(d.control);
        if (!(c & 0x03)) return 0;          /* READ/WRITE 结束且无错误 */
        if (c & 0x01) return -1;
    }
    return -2;
}

/* 老式端口读（不依赖 DMA），用来验证 fw_cfg 是否通 */
static void fw_read_legacy(u16 sel, void *buf, u32 len) {
    *(volatile u16 *)(FWCFG + 0x08) = bswap16(sel);
    u8 *b = (u8 *)buf;
    for (u32 i = 0; i < len; i++) b[i] = *(volatile u8 *)(FWCFG + 0x00);
}

static int fw_find(const char *name) {
    static u8 dir[8192];
    int rc = fw_dma(0x19, dir, sizeof(dir), 0);
    uputs("[fw] dma rc="); uputu((u32)(rc < 0 ? -rc : rc));
    uputs(" count="); uputu(bswap32(*(u32 *)dir));
    fw_read_legacy(0x19, dir, 64);
    uputs(" legacy_count="); uputu(bswap32(*(u32 *)dir));
    uputs("\n");
    if (rc) return -1;
    u32 n = bswap32(*(u32 *)dir);
    for (u32 i = 0; i < n && i < 200; i++) {
        u8 *e = dir + 4 + i * 64;
        const char *nm = (const char *)(e + 8);
        int k = 0;
        while (name[k] && nm[k] == name[k]) k++;
        if (!name[k] && !nm[k]) return bswap16(*(u16 *)(e + 4));
    }
    return -1;
}

static u32 *FB;              /* 帧缓冲 */
static int SW, SH, PITCHP;   /* 宽、高、每行像素 */

static int ramfb_init(int w, int h) {
    struct { u64 addr; u32 fourcc, flags, width, height, stride; } cfg;
    int sel = fw_find("etc/ramfb");
    if (sel < 0) return -1;
    cfg.addr   = 0;
    cfg.fourcc = bswap32(0x34325258);  /* DRM_FORMAT_XRGB8888 */
    cfg.flags  = 0;
    cfg.width  = bswap32(w);
    cfg.height = bswap32(h);
    cfg.stride = bswap32(w * 4);
    if (fw_dma((u16)sel, &cfg, sizeof(cfg), 1)) return -2;
    /* 配置结构会被 QEMU 回填真实地址 */
    FB = (u32 *)(u64)bswap64(cfg.addr);
    SW = w; SH = h; PITCHP = w;
    return FB ? 0 : -3;
}

/* ------------------------- RTC (PL031) ------------------------- */
static u32 rtc_secs(void) { return *(volatile u32 *)(RTC0 + 0x00); }

static void civil(u32 days, int *y, int *m, int *d) {
    int yy = 1970; u32 dd = days;
    for (;;) {
        int leap = (yy % 4 == 0 && yy % 100 != 0) || yy % 400 == 0;
        u32 n = leap ? 366 : 365;
        if (dd < n) break;
        dd -= n; yy++;
    }
    int leap = (yy % 4 == 0 && yy % 100 != 0) || yy % 400 == 0;
    const int mo[12] = {31, 28 + leap, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    int mm = 0;
    while (dd >= (u32)mo[mm]) { dd -= mo[mm]; mm++; }
    *y = yy; *m = mm + 1; *d = (int)dd + 1;
}

/* ------------------------- 绘图 ------------------------- */
static inline u32 rgb(int r, int g, int b) { return ((u32)(r & 255) << 16) | ((u32)(g & 255) << 8) | (u32)(b & 255); }
static inline u32 mix(u32 b, u32 f, int a) {
    int br = b >> 16 & 255, bg = b >> 8 & 255, bb = b & 255;
    int fr = f >> 16 & 255, fg = f >> 8 & 255, fb = f & 255;
    return rgb((br * (255 - a) + fr * a) / 255, (bg * (255 - a) + fg * a) / 255, (bb * (255 - a) + fb * a) / 255);
}
static void fill(int x, int y, int w, int h, u32 c) {
    for (int j = y; j < y + h; j++) {
        if (j < 0 || j >= SH) continue;
        for (int i = x; i < x + w; i++) {
            if (i < 0 || i >= SW) continue;
            FB[j * PITCHP + i] = c;
        }
    }
}
static void vgrad(int x, int y, int w, int h, u32 top, u32 bot) {
    for (int j = 0; j < h; j++) {
        int a = j * 255 / (h > 1 ? h - 1 : 1);
        int r = ((top >> 16 & 255) * (255 - a) + (bot >> 16 & 255) * a) / 255;
        int g = ((top >> 8 & 255) * (255 - a) + (bot >> 8 & 255) * a) / 255;
        int b = ((top & 255) * (255 - a) + (bot & 255) * a) / 255;
        fill(x, y + j, w, 1, rgb(r, g, b));
    }
}
static void rrect(int x, int y, int w, int h, int r, u32 c) {
    for (int j = 0; j < h; j++) {
        int dy = j < r ? r - j : (j >= h - r ? j - (h - r) + 1 : 0);
        if (dy <= 0) { fill(x, y + j, w, 1, c); continue; }
        int dx = 0;
        while (dx < r && dx * dx + dy * dy > r * r) dx++;
        fill(x + dx, y + j, w - 2 * dx, 1, c);
    }
}

/* ------------------------- 文字 ------------------------- */
static const Glyph *find_glyph(const Glyph *t, int n, unsigned cp) {
    for (int i = 0; i < n; i++) if (t[i].cp == cp) return &t[i];
    return 0;
}
static int text_w(int size, const char *s) {
    const Glyph *t = (size >= 88) ? F88 : (size >= 34 ? F34 : F20);
    int n = (size >= 88) ? F88_n : (size >= 34 ? F34_n : F20_n);
    int w = 0;
    while (*s) {
        unsigned cp = (unsigned char)*s++;
        if (cp >= 0xE0) { cp = ((cp & 0x0F) << 12) | (((unsigned char)*s++ & 0x3F) << 6) | ((unsigned char)*s++ & 0x3F); }
        else if (cp >= 0xC0) { cp = ((cp & 0x1F) << 6) | ((unsigned char)*s++ & 0x3F); }
        const Glyph *g = find_glyph(t, n, cp);
        w += g ? g->adv : size / 2;
    }
    return w;
}
static void draw_text(int size, int x, int y, const char *s, u32 color) {
    const Glyph *t = (size >= 88) ? F88 : (size >= 34 ? F34 : F20);
    int n = (size >= 88) ? F88_n : (size >= 34 ? F34_n : F20_n);
    int cx = x;
    while (*s) {
        unsigned cp = (unsigned char)*s++;
        if (cp >= 0xE0) { cp = ((cp & 0x0F) << 12) | (((unsigned char)*s++ & 0x3F) << 6) | ((unsigned char)*s++ & 0x3F); }
        else if (cp >= 0xC0) { cp = ((cp & 0x1F) << 6) | ((unsigned char)*s++ & 0x3F); }
        const Glyph *g = find_glyph(t, n, cp);
        if (!g) continue;
        for (int j = 0; j < g->h; j++)
            for (int i = 0; i < g->w; i++) {
                u8 a = g->data[j * g->w + i];
                if (!a) continue;
                int X = cx + i, Y = y + j;
                if (X < 0 || Y < 0 || X >= SW || Y >= SH) continue;
                FB[Y * PITCHP + X] = mix(FB[Y * PITCHP + X], color, a);
            }
        cx += g->adv;
    }
}
static void text_c(int size, int cx, int y, const char *s, u32 c) {
    draw_text(size, cx - text_w(size, s) / 2, y, s, c);
}

/* 神龙贴图 */
extern const unsigned char _binary_assets_dragon_rgba_start[];
#define DW 368
#define DH 400
static void draw_dragon(int x0, int y0, int ga) {
    const unsigned char *p = _binary_assets_dragon_rgba_start;
    for (int y = 0; y < DH; y++)
        for (int x = 0; x < DW; x++) {
            int i = (y * DW + x) * 4;
            int a = p[i + 3] * ga / 255;
            if (!a) continue;
            int X = x0 + x, Y = y0 + y;
            if (X < 0 || Y < 0 || X >= SW || Y >= SH) continue;
            u32 fg = rgb(p[i], p[i + 1], p[i + 2]);
            FB[Y * PITCHP + X] = mix(FB[Y * PITCHP + X], fg, a);
        }
}

/* ------------------------- 半主机（把画面落盘成 PPM） ------------------------- */
static long semihost(long op, void *arg) {
    register long x0 asm("x0") = op;
    register void *x1 asm("x1") = arg;
    asm volatile("hlt #0xf000" : "+r"(x0) : "r"(x1) : "memory");
    return x0;
}
typedef struct { const char *path; long mode; long len; } sh_open_t;
typedef struct { long h; const void *buf; long len; } sh_wr_t;

static void dump_ppm(const char *path) {
    sh_open_t o = {path, 4, 0};
    { const char *q = path; while (*q++) o.len++; }
    long h = semihost(0x01, &o);
    uputs("[dump] h="); uputhex((u32)h); uputs("\n");
    if (h < 0) { uputs("[dump] open failed\n"); return; }
    static char hdr[64];
    int n = 0;
    const char *H = "P6\n1024 768\n255\n";
    while (H[n]) { hdr[n] = H[n]; n++; }
    sh_wr_t w = {h, hdr, n};
    long r = semihost(0x05, &w); uputs("[dump] hdr r="); uputs(r == n ? "ok" : "bad"); uputs("\n");

    static u8 line[1024 * 3];
    for (int y = 0; y < SH; y++) {
        for (int x = 0; x < SW; x++) {
            u32 v = FB[y * PITCHP + x];
            line[x * 3 + 0] = (u8)(v >> 16);
            line[x * 3 + 1] = (u8)(v >> 8);
            line[x * 3 + 2] = (u8)v;
        }
        sh_wr_t wl = {h, line, SW * 3};
        semihost(0x05, &wl);
        if (y == 0) { uputs("[dump] line0 done\n"); }
    }
    long a[1] = {h};
    semihost(0x02, a);   /* SYS_CLOSE */
    uputs("[dump] wrote ");
    uputs(path);
    uputs("\n");
}

/* ------------------------- 界面 ------------------------- */
static const char *APPS[12] = {"电话", "短信", "浏览器", "相机", "相册", "音乐",
                               "地图", "设置", "备忘录", "时钟", "计算器", "文件"};
static const u32 APP_COLOR[12] = {0x2FBF4F, 0x2F9CF7, 0x4FA8FF, 0x8C8C99, 0xF2A33C, 0xE8546E,
                                  0x39C08A, 0x5C7CFA, 0xF7C948, 0x2E3440, 0x5B6BE0, 0x3C9BD6};

static void delay(int n) { for (volatile int i = 0; i < n; i++) {} }

static void boot_splash(void) {
    fill(0, 0, SW, SH, 0x000000);
    int dx = (SW - DW) / 2, dy = 70;
    for (int a = 0; a <= 255; a += 15) {
        fill(dx - 40, dy - 30, DW + 80, DH + 60, 0x000000);
        draw_dragon(dx, dy, a);
    }
    draw_dragon(dx, dy, 255);
    text_c(34, SW / 2, dy + DH + 24, "SXOS1", 0xE8C46A);
    text_c(20, SW / 2, dy + DH + 70, "正在启动", 0x8FA0B4);
    int bw = 420, bx = (SW - bw) / 2, by = dy + DH + 110;
    rrect(bx, by, bw, 6, 3, 0x2A3240);
    for (int p = 0; p <= 100; p += 5) {
        rrect(bx, by, bw * p / 100 + 1, 6, 3, 0xE8C46A);
        delay(400000);
    }
    delay(2000000);
}

static void home_screen(void) {
    const int PX = 302, PY = 8, PW = 420, PH = 752;
    fill(0, 0, SW, SH, 0x0A0C10);
    rrect(PX - 6, PY - 6, PW + 12, PH + 12, 48, 0x1C2028);
    rrect(PX, PY, PW, PH, 42, 0x000000);
    vgrad(PX + 3, PY + 3, PW - 6, PH - 6, 0x1B4A6B, 0x0C1B2A);

    /* 状态栏 */
    u32 t = rtc_secs() + 8 * 3600;            /* 北京时间 */
    char hh[6]; hh[0] = '0' + (t / 3600) % 24 / 10; hh[1] = '0' + (t / 3600) % 24 % 10;
    hh[2] = ':'; hh[3] = '0' + (t / 60) % 60 / 10; hh[4] = '0' + (t / 60) % 60 % 10; hh[5] = 0;
    draw_text(20, PX + 22, PY + 14, hh, 0xE6EEF8);
    fill(PX + PW - 60, PY + 20, 16, 8, 0xDCE6F2);
    fill(PX + PW - 42, PY + 18, 20, 10, 0x5BE38B);

    /* 标题 */
    text_c(34, PX + PW / 2, PY + 66, "SXOS1", 0xE8C46A);
    text_c(20, PX + PW / 2, PY + 112, "ARM64 内核", 0x9FB4C9);

    /* 12 个应用 */
    int cols = 4, cellw = PW / cols, cellh = 118;
    for (int i = 0; i < 12; i++) {
        int cx = PX + (i % cols) * cellw + cellw / 2;
        int cy = PY + 168 + (i / cols) * cellh;
        rrect(cx - 27, cy, 54, 54, 15, APP_COLOR[i]);
        rrect(cx - 27, cy, 54, 27, 15, mix(APP_COLOR[i], 0xFFFFFF, 40));
        rrect(cx - 27, cy + 27, 54, 2, 0, APP_COLOR[i]);
        text_c(20, cx, cy + 64, APPS[i], 0xDCE6F2);
    }
    /* 底部说明 */
    text_c(20, PX + PW / 2, PY + PH - 56, "骁龙 / 天玑 就绪", 0x7FA0B8);
}

static void info_screen(void) {
    const int PX = 302, PY = 8, PW = 420, PH = 752;
    fill(0, 0, SW, SH, 0x0A0C10);
    rrect(PX - 6, PY - 6, PW + 12, PH + 12, 48, 0x1C2028);
    rrect(PX, PY, PW, PH, 42, 0x000000);
    vgrad(PX + 3, PY + 3, PW - 6, PH - 6, 0x123046, 0x0A1622);

    text_c(34, PX + PW / 2, PY + 50, "关于本机", 0xE6EEF8);
    const char *L[8] = {"芯片平台", "高通骁龙 / 联发科天玑", "架构", "aarch64 · ARM64",
                        "显示", "1024 x 768 · 32 位色", "系统版本", "SXOS1 ARM64 0.1"};
    int y = PY + 150;
    for (int i = 0; i < 8; i += 2) {
        draw_text(20, PX + 34, y, L[i], 0x7E93AB);
        draw_text(20, PX + 34, y + 30, L[i + 1], 0xE6EEF8);
        fill(PX + 34, y + 68, PW - 68, 1, 0x233245);
        y += 86;
    }
    text_c(20, PX + PW / 2, PY + PH - 60, "ARM64 内核 · 已运行", 0x5BE38B);
}

void kmain(void) {
    uart_init();
    uputs("\n[SXOS1] ARM64 kernel booting...\n");

    static u32 fb_ram[1024 * 768];
    if (ramfb_init(1024, 768)) {
        uputs("[SXOS1] ramfb unavailable -> RAM framebuffer (semihost dump)\n");
        FB = fb_ram; SW = 1024; SH = 768; PITCHP = 1024;
    }
    uputs("[SXOS1] framebuffer ok at ");
    uputu((u32)((u64)FB >> 16)); uputs("xxxx\n");

    boot_splash();
    dump_ppm("shot_boot.ppm");
    home_screen();
    dump_ppm("shot_home.ppm");
    info_screen();
    dump_ppm("shot_info.ppm");

    uputs("[SXOS1] UI rendered, halting.\n");
    for (;;) { asm volatile("wfe"); }
}
