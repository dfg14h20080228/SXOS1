/* ------------------------------------------------------------------
 * PhoneOS —— 一个自己写的、能在真机/QEMU 上启动的手机界面系统
 * 没有 Linux、没有 Android、没有 libc：
 *   引导由 GRUB 完成，之后全部代码都是这个文件，直接操作帧缓冲。
 *
 * 功能：锁屏 → 桌面 → 各应用；鼠标（PS/2）变成触摸点，可点图标跳转
 * 时间从 CMOS 硬件时钟读，真实走时。
 * ------------------------------------------------------------------ */
#include "glyphs.h"

/* 开机神龙：368x400 RGBA，构建时由 objcopy 塞进来 */
extern const unsigned char _binary_assets_dragon_rgba_start[];
#define DRAGON_W 368
#define DRAGON_H 400

typedef unsigned char  u8;
typedef unsigned short u16;
typedef unsigned int   u32;
typedef unsigned long long u64;

/* ---------------- 基础 IO ---------------- */
static inline void outb(u16 p, u8 v) { __asm__ volatile("outb %0,%1" ::"a"(v), "Nd"(p)); }
static inline u8   inb(u16 p) { u8 r; __asm__ volatile("inb %1,%0" : "=a"(r) : "Nd"(p)); return r; }

/* ---------------- 中断：IDT + PIC + PIT（用于空闲休眠与毫秒计时） ----------------
 * 原来主循环是纯轮询死转，CPU 永远 100%，真机上就是发热掉电。
 * 这里装一个最小 IDT，把 PIC 重映射到 0x20，只开 IRQ0（100Hz 定时器），
 * 主循环没事干就 hlt 睡到下一次时钟中断，鼠标仍然轮询（IRQ1/12 保持屏蔽）。 */
extern void irq0_handler(void);
extern void irq12_handler(void);
extern void default_handler(void);

typedef struct { u16 off_l; u16 sel; u8 zero; u8 type; u16 off_h; } __attribute__((packed)) IdtGate;
static IdtGate IDT[256];
static volatile u32 TICKS = 0;

static void idt_set(int i, void (*fn)(void)) {
    u32 a = (u32)fn;
    IDT[i].off_l = a & 0xFFFF;
    IDT[i].sel = 0x08;
    IDT[i].zero = 0;
    IDT[i].type = 0x8E;          /* 存在 | DPL0 | 32位中断门 */
    IDT[i].off_h = (a >> 16) & 0xFFFF;
}

/* 汇编里调过来 */
void timer_irq(void) {
    TICKS++;
    outb(0x20, 0x20);            /* EOI 主片 */
}

/* --- 鼠标字节环形缓冲：中断里只负责收字节，解析放到主循环，尽量短 --- */
#define MRING 256
static volatile unsigned char MRB[MRING];
static volatile int MRH = 0, MRT = 0;

void mouse_irq(void) {
    unsigned char d = inb(0x60);
    int n = (MRH + 1) & (MRING - 1);
    if (n != MRT) { MRB[MRH] = d; MRH = n; }   /* 满了就丢，不阻塞中断 */
    outb(0xA0, 0x20);                          /* EOI 从片 */
    outb(0x20, 0x20);                          /* EOI 主片 */
}

static void irq_setup(void) {
    for (int i = 0; i < 256; i++) idt_set(i, default_handler);
    idt_set(0x20, irq0_handler);
    idt_set(0x2C, irq12_handler);   /* IRQ12 = 从片 IRQ4 = PS/2 鼠标 */

    /* PIC 重映射：主片 0x20-0x27，从片 0x28-0x2F */
    outb(0x20, 0x11); outb(0xA0, 0x11);
    outb(0x21, 0x20); outb(0xA1, 0x28);
    outb(0x21, 0x04); outb(0xA1, 0x02);
    outb(0x21, 0x01); outb(0xA1, 0x01);
    outb(0x21, 0xFA);            /* 开 IRQ0(定时器) + IRQ2(级联)，键盘仍屏蔽 */
    outb(0xA1, 0xEF);            /* 从片只开 IRQ12(鼠标) */

    /* PIT 通道0：100Hz */
    u32 div = 1193182u / 100u;
    outb(0x43, 0x36);
    outb(0x40, div & 0xFF);
    outb(0x40, (div >> 8) & 0xFF);

    struct { u16 lim; u32 base; } __attribute__((packed)) idtr = { 256 * 8 - 1, (u32)IDT };
    __asm__ volatile("lidt %0" ::"m"(idtr));
    __asm__ volatile("sti");
}

/* 按毫秒睡，和 CPU 快慢无关 */
static void msleep(u32 ms) {
    u32 target = TICKS + ms / 10 + 1;
    while ((int)(TICKS - target) < 0) __asm__ volatile("hlt");
}

void *memset(void *d, int c, u32 n) {
    u8 *p = (u8 *)d;
    while (n--) *p++ = (u8)c;
    return d;
}
void *memcpy(void *d, const void *s, u32 n) {
    u8 *a = (u8 *)d; const u8 *b = (const u8 *)s;
    while (n--) *a++ = *b++;
    return d;
}

/* ---------------- multiboot info ---------------- */
typedef struct {
    u32 flags;
    u32 mem_lower, mem_upper, boot_device, cmdline, mods_count, mods_addr;
    u32 syms[4];
    u32 mmap_length, mmap_addr, drives_length, drives_addr, config_table;
    u32 boot_loader_name, apm_table, vbe_control_info, vbe_mode_info;
    u16 vbe_mode, vbe_interface_seg, vbe_interface_off, vbe_interface_len;
    u64 framebuffer_addr;
    u32 framebuffer_pitch, framebuffer_width, framebuffer_height;
    u8  framebuffer_bpp, framebuffer_type;
} MBInfo;

/* ---------------- 图形 ---------------- */
static u32 *FB;
static int SW, SH, PITCHP;      /* 宽、高、每行像素数 */
static int MX = 512, MY = 400;  /* 指针位置 */
static int CLICK_X = -1, CLICK_Y = -1, CLICKED = 0, MBTN = 0;

static inline void px(int x, int y, u32 c) {
    if (x < 0 || y < 0 || x >= SW || y >= SH) return;
    FB[y * PITCHP + x] = c;
}
static inline u32 rgb(int r, int g, int b) { return ((u32)r << 16) | ((u32)g << 8) | (u32)b; }
static inline u32 mix(u32 bg, u32 fg, u32 a) {
    int br = (bg >> 16) & 255, bgg = (bg >> 8) & 255, bb = bg & 255;
    int fr = (fg >> 16) & 255, fgg = (fg >> 8) & 255, fb = fg & 255;
    int r = (fr * a + br * (255 - a)) / 255;
    int g = (fgg * a + bgg * (255 - a)) / 255;
    int b = (fb * a + bb * (255 - a)) / 255;
    return rgb(r, g, b);
}
static void fill(int x, int y, int w, int h, u32 c) {
    if (x < 0) { w += x; x = 0; }
    if (y < 0) { h += y; y = 0; }
    if (x + w > SW) w = SW - x;
    if (y + h > SH) h = SH - y;
    if (w <= 0 || h <= 0) return;
    for (int j = 0; j < h; j++) {
        u32 *row = FB + (y + j) * PITCHP + x;
        for (int i = 0; i < w; i++) row[i] = c;
    }
}
static int isqrt_i(int v) {
    if (v <= 0) return 0;
    int x = v, y = (x + 1) / 2;
    while (y < x) { x = y; y = (x + v / x) / 2; }
    return x;
}
static void rrect(int x, int y, int w, int h, int r, u32 c) {
    if (r <= 0) { fill(x, y, w, h, c); return; }
    if (r * 2 > w) r = w / 2;
    if (r * 2 > h) r = h / 2;
    fill(x + r, y, w - 2 * r, h, c);
    fill(x, y + r, w, h - 2 * r, c);
    for (int dy = 0; dy < r; dy++) {
        int t = r - 1 - dy;
        int dx = isqrt_i(r * r - t * t);
        int xl = x + r - dx, xr = x + w - r + dx;
        fill(xl, y + dy, (x + r) - xl, 1, c);
        fill(x + w - r, y + dy, xr - (x + w - r), 1, c);
        fill(xl, y + h - 1 - dy, (x + r) - xl, 1, c);
        fill(x + w - r, y + h - 1 - dy, xr - (x + w - r), 1, c);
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

/* ---------------- 字模 ---------------- */
/* 取下一个码点：读指针自己前进，不再在同一个表达式里两次自增 */
static unsigned utf8_next(const char **ps) {
    const unsigned char *s = (const unsigned char *)*ps;
    unsigned cp = *s++;
    if (cp >= 0xE0)      { cp = ((cp & 0x0F) << 12) | ((s[0] & 0x3F) << 6) | (s[1] & 0x3F); s += 2; }
    else if (cp >= 0xC0) { cp = ((cp & 0x1F) << 6) | (s[0] & 0x3F); s += 1; }
    *ps = (const char *)s;
    return cp;
}
static const Glyph *find_glyph(const Glyph *t, int n, unsigned cp) {
    for (int i = 0; i < n; i++) if (t[i].cp == cp) return &t[i];
    return 0;
}
static int text_w(int size, const char *s) {
    const Glyph *t = (size >= 88) ? F88 : (size >= 34 ? F34 : F20);
    int n = (size >= 88) ? F88_n : (size >= 34 ? F34_n : F20_n);
    int w = 0;
    const char *p = s;
    while (*p) {
        unsigned cp = utf8_next(&p);
        const Glyph *g = find_glyph(t, n, cp);
        w += g ? g->adv : size / 2;
    }
    return w;
}
static void draw_text(int size, int x, int y, const char *s, u32 color) {
    const Glyph *t = (size >= 88) ? F88 : (size >= 34 ? F34 : F20);
    int n = (size >= 88) ? F88_n : (size >= 34 ? F34_n : F20_n);
    int cx = x;
    const char *p = s;
    while (*p) {
        unsigned cp = utf8_next(&p);
        const Glyph *g = find_glyph(t, n, cp);
        if (!g) continue;
        for (int j = 0; j < g->h; j++) {
            for (int i = 0; i < g->w; i++) {
                u8 a = g->data[j * g->w + i];
                if (!a) continue;
                int X = cx + i, Y = y + j;
                if (X < 0 || Y < 0 || X >= SW || Y >= SH) continue;
                FB[Y * PITCHP + X] = mix(FB[Y * PITCHP + X], color, a);
            }
        }
        cx += g->adv;
    }
}
/* 带透明度和整体亮度缩放的贴图 */
static void draw_sprite(int x0, int y0, int global_a) {
    const unsigned char *p = _binary_assets_dragon_rgba_start;
    for (int y = 0; y < DRAGON_H; y++) {
        for (int x = 0; x < DRAGON_W; x++) {
            int i = (y * DRAGON_W + x) * 4;
            int a = p[i + 3] * global_a / 255;
            if (!a) continue;
            int X = x0 + x, Y = y0 + y;
            if (X < 0 || Y < 0 || X >= SW || Y >= SH) continue;
            u32 fg = rgb(p[i], p[i + 1], p[i + 2]);
            FB[Y * PITCHP + X] = mix(FB[Y * PITCHP + X], fg, a);
        }
    }
}

static void text_c(int size, int cx, int y, const char *s, u32 c) { draw_text(size, cx - text_w(size, s) / 2, y, s, c); }

/* ---------------- CMOS 实时时钟 ---------------- */
static u8 cmos(u8 reg) { outb(0x70, reg); return inb(0x71); }
static int bcd(u8 v) { return (v & 0x0F) + ((v >> 4) * 10); }
static int weekday_of(int y, int mo, int d) {
    if (mo < 3) { mo += 12; y -= 1; }
    int K = y % 100, J = y / 100;
    int hh = (d + (13 * (mo + 1)) / 5 + K + K / 4 + J / 4 + 5 * J) % 7;  /* 0=周六 */
    return (hh + 6) % 7;   /* 转成 0=周日 */
}
static void read_time(int *h, int *m, int *day, int *mon, int *wd) {
    while (cmos(0x0A) & 0x80) {}
    u8 hh = cmos(0x04), mm = cmos(0x02), dd = cmos(0x07), mo = cmos(0x08), ww = cmos(0x06);
    u8 mode = cmos(0x0B);
    if (mode & 0x04) { *h = hh; *m = mm; *day = dd; *mon = mo; *wd = ww; }
    else { *h = bcd(hh); *m = bcd(mm); *day = bcd(dd); *mon = bcd(mo); *wd = bcd(ww); }
    if (*h > 23) *h %= 24;
    {   /* 星期用年月日重算，别信 RTC 的星期寄存器 */
        u8 yy = cmos(0x09);
        int year = (mode & 0x04) ? yy : bcd(yy);
        *wd = weekday_of(2000 + year, *mon, *day);
    }
}

/* ---------------- PS/2 鼠标 ---------------- */
static void mouse_cmd(u8 c) { outb(0x64, 0xD4); outb(0x60, c); }
static void mouse_init(void) {
    outb(0x64, 0xA8);                    /* 开第二通道 */
    outb(0x64, 0x20); u8 st = inb(0x60);
    st |= 0x02;                          /* 开 IRQ12 */
    st &= (u8)~0x20;                     /* 开时钟 */
    outb(0x64, 0x60); outb(0x60, st);
    while (inb(0x64) & 0x01) { (void)inb(0x60); }   /* 清掉残留字节 */
    MRH = MRT = 0;
    mouse_cmd(0xF6);                     /* 恢复默认 */
    mouse_cmd(0xF4);                     /* 使能上报 */
}
static u8 mpkt[3];
static int mcyc = 0;
static void mouse_poll(void) {
    while (MRT != MRH) {
        u8 d = MRB[MRT];
        MRT = (MRT + 1) & (MRING - 1);
        if (mcyc == 0 && !(d & 0x08)) continue;  /* 不是包首字节，丢掉 */
        /* 注意：包的第 2、3 字节（dx/dy）本身也可能带 0x08 位，
         * 以前拿“遇到 0x08 就重新对齐”当防丢包手段，结果把正常的
         * dx/dy 当成包首，整包被吃掉——鼠标拖到一半就不动了。
         * 现在字节是中断里按顺序收的，不会丢，直接按 3 字节计数即可。 */
        mpkt[mcyc++] = d;
        if (mcyc == 3) {
            mcyc = 0;
            int dx = (int)(signed char)mpkt[1];
            int dy = (int)(signed char)mpkt[2];
            /* PS/2 的 X/Y 溢出位只是“这次移动量大、数值不准”，不是乱码。
             * 原来直接丢弃带溢出位的移动包，快速拖动时指针会“丢帧”走不动，
             * 真机上尤其明显——改成照常累加，再钳位到屏幕范围。 */
            MX += dx;
            MY -= dy;
            if (MX < 0) MX = 0;
            if (MY < 0) MY = 0;
            if (MX >= SW) MX = SW - 1;
            if (MY >= SH) MY = SH - 1;
            /* 只在“抬起->按下”的瞬间算一次点击：
             * 按住不放时每个移动包都带按键位，原来会被当成连点。 */
            {
                int btn = mpkt[0] & 0x01;
                if (btn && !MBTN) { CLICK_X = MX; CLICK_Y = MY; CLICKED = 1; }
                MBTN = btn;
            }
        }
    }
}

/* ---------------- 点击区域 ---------------- */
typedef struct { int x, y, w, h, act; } Hit;
static Hit HITS[80];
static int NHITS = 0;
static void push_hit(int x, int y, int w, int h, int act) {
    if (NHITS >= 80) return;
    HITS[NHITS].x = x; HITS[NHITS].y = y; HITS[NHITS].w = w; HITS[NHITS].h = h; HITS[NHITS].act = act;
    NHITS++;
}

/* ---------------- 布局 ---------------- */
#define PX 302                    /* 手机屏幕左上角 */
#define PY 8
#define PW 420
#define PH 752

static int SCREEN = 0;            /* 0=锁屏 1=桌面 2..=应用 */
static int APP = -1;

static const char *APP_NAME[] = {"电话", "短信", "浏览器", "相机", "相册", "音乐",
                                 "地图", "设置", "备忘录", "时钟", "计算器", "文件"};
static const u32 APP_COLOR[] = {0x2FBF4F, 0x2F9CF7, 0x4FA8FF, 0x8C8C99, 0xF2A33C,
                                0xE8546E, 0x39C08A, 0x5C7CFA, 0xF7C948, 0x2E3440, 0x5B6BE0, 0x3C9BD6};

/* 状态栏右侧的信号/电池 */
static void status_icons(int x, int y) {
    /* wifi */
    for (int i = 0; i < 3; i++) rrect(x + i * 5, y + 8 - i * 3, 3, 3 + i * 3, 1, 0xFFFFFF);
    /* 电池 */
    rrect(x + 26, y + 1, 24, 12, 3, 0xFFFFFF);
    rrect(x + 28, y + 3, 16, 8, 2, 0x2FBF4F);
    fill(x + 51, y + 5, 2, 4, 0xFFFFFF);
}

static void draw_status(int in_phone_y) {
    int y = PY + in_phone_y;
    int h, m, d, mo, wd;
    read_time(&h, &m, &d, &mo, &wd);
    char buf[16];
    buf[0] = '0' + h / 10; buf[1] = '0' + h % 10; buf[2] = ':';
    buf[3] = '0' + m / 10; buf[4] = '0' + m % 10; buf[5] = 0;
    draw_text(20, PX + 22, y + 12, buf, 0xFFFFFF);
    status_icons(PX + PW - 80, y + 12);
}

/* 应用图标：圆角块 + 首字 */
static void app_icon(int x, int y, int size, int idx) {
    int r = size / 3;
    rrect(x, y, size, size, r, APP_COLOR[idx]);
    /* 顶部高光，半径和图标一致，避免出现接缝 */
    rrect(x + 1, y + 1, size - 2, size / 2, r, mix(APP_COLOR[idx], 0xFFFFFF, 38));
    char lb[4];
    lb[0] = APP_NAME[idx][0];
    lb[1] = APP_NAME[idx][1];
    lb[2] = APP_NAME[idx][2];
    lb[3] = 0;
    int fs = (size >= 56) ? 34 : 20;
    text_c(fs, x + size / 2, y + size / 2 - (fs * 7 / 12), lb, 0xFFFFFF);
}

static void draw_lock(void) {
    vgrad(PX, PY, PW, PH, 0x0B1B33, 0x22506F);
    draw_status(0);
    int h, m, d, mo, wd;
    read_time(&h, &m, &d, &mo, &wd);
    char t[8];
    t[0] = '0' + h / 10; t[1] = '0' + h % 10; t[2] = ':';
    t[3] = '0' + m / 10; t[4] = '0' + m % 10; t[5] = 0;
    text_c(88, PX + PW / 2, PY + 150, t, 0xFFFFFF);
    char dt[48];
    int k = 0;
    if (mo >= 10) dt[k++] = '0' + mo / 10;
    dt[k++] = '0' + mo % 10;
    dt[k++] = (char)0xE6; dt[k++] = (char)0x9C; dt[k++] = (char)0x88;   /* 月 */
    if (d >= 10) dt[k++] = '0' + d / 10;
    dt[k++] = '0' + d % 10;
    dt[k++] = (char)0xE6; dt[k++] = (char)0x97; dt[k++] = (char)0xA5;   /* 日 */
    dt[k] = 0;
    text_c(34, PX + PW / 2, PY + 262, dt, 0xDCE6F2);
    const char *WD[] = {"星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"};
    if (wd >= 0) text_c(34, PX + PW / 2, PY + 306, WD[wd % 7], 0xDCE6F2);
    text_c(20, PX + PW / 2, PY + 590, "上滑解锁", 0xBFD2E6);
    text_c(20, PX + PW / 2, PY + 632, "SXOS1", 0x7E93AB);
    rrect(PX + PW / 2 - 60, PY + 660, 120, 5, 3, 0xFFFFFF);
    push_hit(PX, PY, PW, PH, 1);   /* 点一下解锁 */
}

static void draw_home(void) {
    vgrad(PX, PY, PW, PH, 0x0E2038, 0x1E4A6B);
    draw_status(0);
    int cw = PW / 4;
    for (int i = 0; i < 12; i++) {
        int col = i % 4, row = i / 4;
        int ix = PX + col * cw + (cw - 56) / 2;
        int iy = PY + 110 + row * 118;
        app_icon(ix, iy, 56, i);
        text_c(20, ix + 28, iy + 64, APP_NAME[i], 0xE8F0F8);
        push_hit(ix - 8, iy - 8, 72, 92, 100 + i);
    }
    /* dock */
    rrect(PX + 18, PY + 600, PW - 36, 92, 26, 0x27405A);
    for (int i = 0; i < 4; i++) {
        int ix = PX + 18 + 12 + i * 92;
        app_icon(ix, PY + 612, 56, i);
        push_hit(ix - 6, PY + 606, 68, 68, 100 + i);
    }
    rrect(PX + PW / 2 - 60, PY + 718, 120, 5, 3, 0xFFFFFF);
    push_hit(PX + PW / 2 - 70, PY + 706, 140, 30, 3);  /* 底部条 = 回桌面 */
}

static void draw_header(int app, const char *title) {
    vgrad(PX, PY, PW, 96, 0x14263C, 0x14263C);
    /* 返回箭头 */
    for (int i = 0; i < 9; i++) fill(PX + 26 + i, PY + 44 - i, 2, 2 * i + 3, 0xFFFFFF);
    draw_text(34, PX + 84, PY + 28, title, 0xFFFFFF);
    push_hit(PX, PY, 80, 96, 2);       /* 返回 */
    (void)app;
}

static void draw_phone_app(void) {
    draw_header(0, "电话");
    vgrad(PX, PY + 96, PW, PH - 96, 0x101E30, 0x0B1626);
    text_c(34, PX + PW / 2, PY + 140, "13800138000", 0xFFFFFF);
    const char *keys[] = {"1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"};
    for (int i = 0; i < 12; i++) {
        int col = i % 3, row = i / 3;
        int cx = PX + 60 + col * 110, cy = PY + 230 + row * 86;
        rrect(cx, cy, 80, 66, 18, 0x24384F);
        text_c(34, cx + 40, cy + 14, keys[i], 0xFFFFFF);
    }
    rrect(PX + PW / 2 - 40, PY + 640, 80, 80, 40, 0x2FBF4F);
}

static void draw_messages_app(void) {
    draw_header(1, "短信");
    vgrad(PX, PY + 96, PW, PH - 96, 0xF2F4F8, 0xE7EBF2);
    const char *who[] = {"10086", "中国联通"};
    const char *msg[] = {"余额不足提醒", "已连接 5G 网络"};
    for (int i = 0; i < 2; i++) {
        int y = PY + 120 + i * 84;
        rrect(PX + 16, y, PW - 32, 72, 14, 0xFFFFFF);
        draw_text(20, PX + 30, y + 14, who[i], 0x1A2230);
        draw_text(20, PX + 30, y + 40, msg[i], 0x5A6472);
    }
}

static void draw_settings_app(void) {
    draw_header(7, "设置");
    vgrad(PX, PY + 96, PW, PH - 96, 0xF2F4F8, 0xE7EBF2);
    const char *rows[] = {"无线网络", "蓝牙", "显示与亮度", "声音与触感", "电池", "关于本机"};
    for (int i = 0; i < 6; i++) {
        int y = PY + 112 + i * 64;
        rrect(PX + 16, y, PW - 32, 56, 12, 0xFFFFFF);
        draw_text(20, PX + 32, y + 16, rows[i], 0x1A2230);
        for (int k = 0; k < 7; k++) {
            fill(PX + PW - 48 + k, y + 24 - k, 2, 2, 0x9AA3B0);
            fill(PX + PW - 48 + k, y + 30 + k, 2, 2, 0x9AA3B0);
        }
    }
}

/* ---------------- 计算器：真的能算，不是画个界面 ---------------- */
static long CALC_ACC = 0, CALC_CUR = 0;
static int CALC_OP = 0;        /* 0 无 1 + 2 - 3 * 4 / */
static int CALC_FRESH = 1;     /* 下一次按数字是否重新开始 */
static int CALC_ERR = 0;

static void long_str(long v, char *b) {
    char t[24]; int n = 0;
    int neg = v < 0;
    unsigned long u = neg ? (unsigned long)(-v) : (unsigned long)v;
    if (!u) t[n++] = '0';
    while (u) { t[n++] = (char)('0' + (u % 10)); u /= 10; }
    int i = 0;
    if (neg) b[i++] = '-';
    while (n) b[i++] = t[--n];
    b[i] = 0;
}

static void calc_apply(void) {
    switch (CALC_OP) {
        case 1: CALC_ACC += CALC_CUR; break;
        case 2: CALC_ACC -= CALC_CUR; break;
        case 3: CALC_ACC *= CALC_CUR; break;
        case 4: if (CALC_CUR == 0) { CALC_ERR = 1; CALC_ACC = 0; } else CALC_ACC /= CALC_CUR; break;
        default: CALC_ACC = CALC_CUR; break;
    }
    CALC_CUR = CALC_ACC;
    CALC_OP = 0;
}

/* 键值：0-9 数字 / 10 退格 / 11 清零 / 12 等号 / 13 + / 14 - / 15 * / 16 / */
static void calc_key(int k) {
    if (CALC_ERR && k != 11) return;
    if (k >= 0 && k <= 9) {
        if (CALC_FRESH) { CALC_CUR = k; CALC_FRESH = 0; }
        else if (CALC_CUR < 100000000L && CALC_CUR > -100000000L) CALC_CUR = CALC_CUR * 10 + k;
    } else if (k == 10) {
        CALC_CUR /= 10;
        if (CALC_CUR == 0) CALC_FRESH = 1;
    } else if (k == 11) {
        CALC_ACC = CALC_CUR = 0; CALC_OP = 0; CALC_FRESH = 1; CALC_ERR = 0;
    } else if (k == 12) {
        calc_apply(); CALC_FRESH = 1;
    } else {
        if (CALC_OP) calc_apply();
        else CALC_ACC = CALC_CUR;
        CALC_OP = k - 12;          /* 13->1 +  14->2 -  15->3 *  16->4 / */
        CALC_FRESH = 1;
    }
}

static void draw_calc_app(void) {
    draw_header(10, "计算器");
    vgrad(PX, PY + 96, PW, PH - 96, 0x14263C, 0x0B1626);
    /* 显示屏 */
    rrect(PX + 20, PY + 112, PW - 40, 116, 18, 0x0E1C2B);
    char b[24];
    if (CALC_ERR) { const char *e = "错误"; b[0]=e[0]; b[1]=e[1]; b[2]=0; }
    else long_str(CALC_CUR, b);
    int w = text_w(88, b);
    draw_text(88, PX + PW - 36 - w, PY + 132, b, 0xFFFFFF);
    if (CALC_OP) {
        const char *ops[] = {"", "+", "-", "×", "÷"};
        /* 小一号：用 20 号字画个运算符提示，运算符在字库里都有 */
        text_c(20, PX + PW / 2, PY + 244, ops[CALC_OP], 0x8FA8C0);
    }
    /* 键盘 4x5 */
    static const char *KEYS[20] = {
        "C", "←", "÷", "×",
        "7", "8", "9", "-",
        "4", "5", "6", "+",
        "1", "2", "3", "=",
        "0", "0", "0", "="
    };
    static const int ACT[20] = {
        11, 10, 16, 15,
        7, 8, 9, 14,
        4, 5, 6, 13,
        1, 2, 3, 12,
        -1, -1, -1, -1
    };
    int cw = (PW - 40) / 4, ch = 76;
    for (int i = 0; i < 16; i++) {
        int col = i % 4, row = i / 4;
        int x = PX + 20 + col * cw + 6, y = PY + 300 + row * (ch + 12);
        int ww = cw - 12;
        int accent = (col == 3) || (i == 0);
        rrect(x, y, ww, ch, 18, accent ? 0x2C4A6B : 0x1C3350);
        text_c(34, x + ww / 2, y + (ch - 34) / 2 - 4, KEYS[i], 0xFFFFFF);
        push_hit(x, y, ww, ch, 200 + ACT[i]);
    }
    /* 0 占两格 */
    int x0 = PX + 20 + 6, y0 = PY + 300 + 4 * (ch + 12);
    rrect(x0, y0, cw * 2 - 12, ch, 18, 0x1C3350);
    text_c(34, x0 + (cw - 6), y0 + (ch - 34) / 2 - 4, "0", 0xFFFFFF);
    push_hit(x0, y0, cw * 2 - 12, ch, 200 + 0);
}

/* ---------------- 时钟：真的在走 ---------------- */
/* 60 个分钟方向的定点单位向量（×1000），表盘刻度和指针共用 */
static const short DIRX60[60] = {0,105,208,309,407,500,588,669,743,809,866,914,951,978,995,1000,995,978,951,914,866,809,743,669,588,500,407,309,208,105,0,-105,-208,-309,-407,-500,-588,-669,-743,-809,-866,-914,-951,-978,-995,-1000,-995,-978,-951,-914,-866,-809,-743,-669,-588,-500,-407,-309,-208,-105};
static const short DIRY60[60] = {-1000,-995,-978,-951,-914,-866,-809,-743,-669,-588,-500,-407,-309,-208,-105,0,105,208,309,407,500,588,669,743,809,866,914,951,978,995,1000,995,978,951,914,866,809,743,669,588,500,407,309,208,105,0,-105,-208,-309,-407,-500,-588,-669,-743,-809,-866,-914,-951,-978,-995};

static void draw_clock_app(void) {
    draw_header(9, "时钟");
    vgrad(PX, PY + 96, PW, PH - 96, 0x14263C, 0x0B1626);
    int h, m, d, mo, wd;
    read_time(&h, &m, &d, &mo, &wd);
    char t[8];
    t[0] = (char)('0' + h / 10); t[1] = (char)('0' + h % 10); t[2] = ':';
    t[3] = (char)('0' + m / 10); t[4] = (char)('0' + m % 10); t[5] = 0;
    text_c(88, PX + PW / 2, PY + 150, t, 0xFFFFFF);
    char dt[40];
    int k = 0;
    if (mo >= 10) dt[k++] = (char)('0' + mo / 10);
    dt[k++] = (char)('0' + mo % 10);
    dt[k++] = (char)0xE6; dt[k++] = (char)0x9C; dt[k++] = (char)0x88;
    if (d >= 10) dt[k++] = (char)('0' + d / 10);
    dt[k++] = (char)('0' + d % 10);
    dt[k++] = (char)0xE6; dt[k++] = (char)0x97; dt[k++] = (char)0xA5;
    dt[k] = 0;
    text_c(34, PX + PW / 2, PY + 300, dt, 0xDCE6F2);
    const char *WD[] = {"星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"};
    if (wd >= 0) text_c(20, PX + PW / 2, PY + 350, WD[wd % 7], 0x8FA8C0);

    /* 表盘：60 个方向查表，刻度 + 时/分针按真实角度指 */
    int cxc = PX + PW / 2, cyc = PY + 505, r = 118;
    int m_ = m % 60;
    int hi = ((h % 12) * 5 + m / 12) % 60;
    /* 外圈 */
    for (int a = 0; a < 60; a++) {
        int long_tick = (a % 5 == 0);
        int len = long_tick ? 14 : 7;
        int sz = long_tick ? 4 : 2;
        for (int k = 0; k < len; k += 2) {
            int rr = r - k;
            int x_ = cxc + (int)((long)DIRX60[a] * rr / 1000);
            int y_ = cyc + (int)((long)DIRY60[a] * rr / 1000);
            fill(x_ - sz / 2, y_ - sz / 2, sz, sz, long_tick ? 0x9FB6D0 : 0x3D5A7C);
        }
    }
    /* 分针（金色） */
    for (int i = 1; i <= 70; i++) {
        int x_ = cxc + (int)((long)DIRX60[m_] * (r - 26) * i / 70 / 1000);
        int y_ = cyc + (int)((long)DIRY60[m_] * (r - 26) * i / 70 / 1000);
        fill(x_ - 1, y_ - 1, 3, 3, 0xE8C46A);
    }
    /* 时针（白） */
    for (int i = 1; i <= 46; i++) {
        int x_ = cxc + (int)((long)DIRX60[hi] * (r - 56) * i / 46 / 1000);
        int y_ = cyc + (int)((long)DIRY60[hi] * (r - 56) * i / 46 / 1000);
        fill(x_ - 2, y_ - 2, 5, 5, 0xFFFFFF);
    }
    fill(cxc - 6, cyc - 6, 12, 12, 0xE8C46A);
    fill(cxc - 2, cyc - 2, 4, 4, 0x14263C);
}

/* ---------------- 相册：把开机神龙当第一张照片 ---------------- */
static void draw_gallery_app(void) {
    draw_header(4, "相册");
    vgrad(PX, PY + 96, PW, PH - 96, 0x111C2B, 0x0B1626);
    int dx = PX + (PW - DRAGON_W) / 2;
    draw_sprite(dx, PY + 110, 255);
    rrect(PX + 24, PY + 130 + DRAGON_H, PW - 48, 96, 18, 0x1D3550);
    text_c(20, PX + PW / 2, PY + 152 + DRAGON_H, "SXOS1 开机神龙", 0xFFFFFF);
    text_c(20, PX + PW / 2, PY + 190 + DRAGON_H, "共 1 张照片", 0x9FB3C8);
}

static void draw_generic_app(int app) {
    draw_header(app, APP_NAME[app]);
    vgrad(PX, PY + 96, PW, PH - 96, 0x14263C, 0x0B1626);
    rrect(PX + 60, PY + 220, PW - 120, 300, 24, 0x1D3550);
    app_icon(PX + PW / 2 - 40, PY + 260, 80, app);
    text_c(34, PX + PW / 2, PY + 370, APP_NAME[app], 0xFFFFFF);
    text_c(20, PX + PW / 2, PY + 430, "界面演示", 0x9FB3C8);
    text_c(20, PX + PW / 2, PY + 470, "此页为界面演示", 0x9FB3C8);
}

/* ---------------- 开机画面：神龙 + SXOS1 + 进度条 ---------------- */
static void splash(void) {
    int dx = (SW - DRAGON_W) / 2;
    int dy = 90;
    int rx = dx - 40, ry = dy - 30, rw = DRAGON_W + 80, rh = DRAGON_H + 60;

    fill(0, 0, SW, SH, 0x000000);

    /* 龙身淡入 */
    for (int a = 0; a <= 255; a += 17) {
        fill(rx, ry, rw, rh, 0x000000);
        draw_sprite(dx, dy, a);
    }
    draw_sprite(dx, dy, 255);

    /* 名字 */
    text_c(34, SW / 2, dy + DRAGON_H + 26, "SXOS1", 0xE8C46A);
    text_c(20, SW / 2, dy + DRAGON_H + 72, "正在启动", 0x8FA0B4);

    /* 进度条 */
    int bw = 420, bx = (SW - bw) / 2, by = dy + DRAGON_H + 116;
    rrect(bx, by, bw, 6, 3, 0x2A3240);
    for (int p = 0; p <= 100; p += 4) {
        rrect(bx, by, bw * p / 100 + 1, 6, 3, 0xE8C46A);
        /* 进度条下面刷一行，防止旧长度残留（靠先画底槽实现，这里只前进） */
        msleep(55);
    }
    msleep(700);
}

/* 把机身四角重新切圆，任何界面内容都不会顶破圆角 */
static void clip_corners(void) {
    int r = 40, X = PX - 4, Y = PY, W = PW + 8, H = PH;
    for (int dy = 0; dy < r; dy++) {
        int t = r - 1 - dy, dx = isqrt_i(r * r - t * t);
        for (int i = 0; i < r - dx; i++) {
            px(X + i, Y + dy, 0x0A0C10);                 /* 左上 */
            px(X + W - 1 - i, Y + dy, 0x0A0C10);         /* 右上 */
            px(X + i, Y + H - 1 - dy, 0x0A0C10);         /* 左下 */
            px(X + W - 1 - i, Y + H - 1 - dy, 0x0A0C10); /* 右下 */
        }
    }
}

/* 指针 */
static void draw_cursor(void) {
    for (int i = 0; i < 18; i++)
        for (int j = 0; j <= i; j++) {
            int X = MX + j, Y = MY + i;
            if (X < 0 || Y < 0 || X >= SW || Y >= SH) continue;
            FB[Y * PITCHP + X] = (j == i || j == 0) ? 0x101010 : 0xFFFFFF;
        }
    fill(MX + 1, MY + 18, 10, 8, 0x101010);
    fill(MX + 2, MY + 18, 8, 6, 0xFFFFFF);
}

/* ---------------- 指针局部重绘 ----------------
 * 原来鼠标每动一个像素都要重画整屏（1024x768 ≈ 78 万次写），
 * 真机上就是指针拖影、发涩。这里把指针底下的像素存下来，
 * 移动时先还原旧位置、再在新位置存背景画指针，只碰 20x30 的小块。 */
#define CUR_W 22
#define CUR_H 32
static u32 CUR_BG[CUR_W * CUR_H];
static int CBX, CBY, CBW, CBH, CB_VALID = 0;

static void cursor_erase(void) {
    if (!CB_VALID) return;
    for (int j = 0; j < CBH; j++)
        for (int i = 0; i < CBW; i++) {
            int X = CBX + i, Y = CBY + j;
            if (X >= 0 && Y >= 0 && X < SW && Y < SH) FB[Y * PITCHP + X] = CUR_BG[j * CBW + i];
        }
    CB_VALID = 0;
}

static void cursor_paint(void) {
    cursor_erase();
    CBX = MX > 0 ? MX - 1 : 0;
    CBY = MY > 0 ? MY - 1 : 0;
    int ex = MX + 20, ey = MY + 28;
    if (ex > SW) ex = SW;
    if (ey > SH) ey = SH;
    CBW = ex - CBX; CBH = ey - CBY;
    if (CBW <= 0 || CBH <= 0) return;
    if (CBW > CUR_W) CBW = CUR_W;
    if (CBH > CUR_H) CBH = CUR_H;
    for (int j = 0; j < CBH; j++)
        for (int i = 0; i < CBW; i++)
            CUR_BG[j * CBW + i] = FB[(CBY + j) * PITCHP + CBX + i];
    CB_VALID = 1;
    draw_cursor();
}

static void render(void) {
    /* 桌面背景（手机外的部分）：深灰工作台 */
    fill(0, 0, SW, SH, 0x0A0C10);
    /* 机身 */
    rrect(PX - 10, PY - 6, PW + 20, PH + 12, 46, 0x1A1D22);
    rrect(PX - 4, PY, PW + 8, PH, 40, 0x000000);
    /* 内容 */
    if (SCREEN == 0) draw_lock();
    else if (SCREEN == 1) draw_home();
    else {
        if (APP == 0) draw_phone_app();
        else if (APP == 1) draw_messages_app();
        else if (APP == 4) draw_gallery_app();
        else if (APP == 7) draw_settings_app();
        else if (APP == 9) draw_clock_app();
        else if (APP == 10) draw_calc_app();
        else draw_generic_app(APP);
    }
    clip_corners();
    /* 品牌字 */
    draw_text(20, 30, SH - 40, "SXOS1", 0x5A6472);
}

void kmain(u32 magic, MBInfo *mbi) {
    (void)magic;
    FB = (u32 *)(u32)mbi->framebuffer_addr;
    SW = mbi->framebuffer_width;
    SH = mbi->framebuffer_height;
    PITCHP = mbi->framebuffer_pitch / 4;
    if (SW <= 0 || SH <= 0) { SW = 1024; SH = 768; PITCHP = 1024; }

    irq_setup();                 /* 定时器 + 中断，给 msleep 和空闲休眠用 */
    mouse_init();
    splash();

    int lx = -1, ly = -1, ls = -1, la = -1, dirty = 1;
    int last_min = -1;
    int need_full = 1;
    (void)dirty;
    for (;;) {
        mouse_poll();
        {
            int hh, mm, dd, mo2, wd2;
            read_time(&hh, &mm, &dd, &mo2, &wd2);
            if (mm != last_min) { last_min = mm; need_full = 1; }   /* 分钟一跳就刷新状态栏 */
        }
        if (SCREEN != ls || APP != la || need_full) {
            CB_VALID = 0;            /* 整屏重画，旧指针底片作废，别糊回去 */
            NHITS = 0;
            render();
            cursor_paint();
            need_full = 0;
            ls = SCREEN; la = APP;
        } else if (MX != lx || MY != ly) {
            cursor_paint();          /* 只有指针动：只重画那一小块 */
        }
        lx = MX; ly = MY;
        if (CLICKED) {
            CLICKED = 0;
            for (int i = NHITS - 1; i >= 0; i--) {
                Hit *h = &HITS[i];
                if (CLICK_X >= h->x && CLICK_X < h->x + h->w && CLICK_Y >= h->y && CLICK_Y < h->y + h->h) {
                    int a = h->act;
                    if (a == 1) { SCREEN = 1; }                     /* 解锁 */
                    else if (a == 2) { SCREEN = 1; APP = -1; }       /* 返回 */
                    else if (a == 3) { SCREEN = 1; APP = -1; }       /* 回桌面 */
                    else if (a >= 100 && a < 112) { APP = a - 100; SCREEN = 2; }
                    else if (a >= 200) { calc_key(a - 200); }
                    need_full = 1;
                    break;
                }
            }
        }
        /* 没有要重画的东西就睡，等下一次时钟中断或鼠标数据来唤醒 */
        if (!need_full && !CLICKED) __asm__ volatile("hlt");
    }
}
