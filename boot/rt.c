/*
 * Quill bare-metal runtime (x86_64, freestanding).
 *
 * The Quill compiler's runtime calls a small slice of libc: printf-style formatting,
 * malloc/free, string and memory functions, libm, a few POSIX calls (pthreads, usleep,
 * getentropy, dprintf) and exit. On bare metal there is no libc, so this file provides
 * exactly that slice, on top of the hardware:
 *
 *   output   VGA text mode (80x25, scrolling) and the COM1 serial port (QEMU -serial stdio)
 *   input    COM1 and the PS/2 keyboard, polled
 *   memory   a heap from the end of the kernel to the end of RAM (Multiboot memory info)
 *   time     the PIT, for sleeping
 *   random   RDRAND when the CPU has it, else a TSC-seeded generator
 *   threads  one CPU and no scheduler: Thread.start runs the thread to completion,
 *            join returns at once and mutexes are no-ops
 *   exit     QEMU's isa-debug-exit device (the exit code reaches the host), then halt
 *
 * It also implements the std.bare intrinsics (ports, VGA cells, CPU control).
 *
 * Compiled by clang: --target=x86_64-unknown-none-elf -ffreestanding -mno-red-zone.
 */
typedef unsigned char u8;
typedef unsigned short u16;
typedef unsigned int u32;
typedef unsigned long long u64;
typedef long long i64;
typedef unsigned long size_t;
typedef __builtin_va_list va_list;
#define va_start __builtin_va_start
#define va_end __builtin_va_end
#define va_arg __builtin_va_arg
#define NULL ((void *)0)

/* ───────────────────────── ports and CPU ───────────────────────── */

static inline void outb(u16 port, u8 v) { __asm__ volatile("outb %0, %1" : : "a"(v), "Nd"(port)); }
static inline u8 inb(u16 port) { u8 v; __asm__ volatile("inb %1, %0" : "=a"(v) : "Nd"(port)); return v; }
static inline void outw(u16 port, u16 v) { __asm__ volatile("outw %0, %1" : : "a"(v), "Nd"(port)); }
static inline u16 inw(u16 port) { u16 v; __asm__ volatile("inw %1, %0" : "=a"(v) : "Nd"(port)); return v; }
static inline void outl(u16 port, u32 v) { __asm__ volatile("outl %0, %1" : : "a"(v), "Nd"(port)); }
static inline u32 inl(u16 port) { u32 v; __asm__ volatile("inl %1, %0" : "=a"(v) : "Nd"(port)); return v; }
static inline u64 rdtsc(void) { u32 lo, hi; __asm__ volatile("rdtsc" : "=a"(lo), "=d"(hi)); return ((u64)hi << 32) | lo; }
static inline void cpuid(u32 leaf, u32 *a, u32 *b, u32 *c, u32 *d) {
    __asm__ volatile("cpuid" : "=a"(*a), "=b"(*b), "=c"(*c), "=d"(*d) : "a"(leaf), "c"(0));
}

/* ───────────────────────── memory and strings ───────────────────────── */

void *memcpy(void *d, const void *s, size_t n) {
    u8 *dp = d; const u8 *sp = s;
    while (n--) *dp++ = *sp++;
    return d;
}
void *memmove(void *d, const void *s, size_t n) {
    u8 *dp = d; const u8 *sp = s;
    if (dp < sp) { while (n--) *dp++ = *sp++; }
    else { dp += n; sp += n; while (n--) *--dp = *--sp; }
    return d;
}
void *memset(void *d, int c, size_t n) {
    u8 *dp = d;
    while (n--) *dp++ = (u8)c;
    return d;
}
int memcmp(const void *a, const void *b, size_t n) {
    const u8 *x = a, *y = b;
    for (; n; n--, x++, y++) if (*x != *y) return *x - *y;
    return 0;
}
size_t strlen(const char *s) { size_t n = 0; while (s[n]) n++; return n; }
int strcmp(const char *a, const char *b) {
    while (*a && *a == *b) { a++; b++; }
    return (u8)*a - (u8)*b;
}

/* ───────────────────────── serial (COM1) ───────────────────────── */

#define COM1 0x3F8
static int serial_ok;
static int serial_pending = -1;   /* a byte that arrived before serial_init */

static void serial_init(void) {
    outb(COM1 + 7, 0x5A);   /* a UART is there if its scratch register keeps a value */
    serial_ok = inb(COM1 + 7) == 0x5A;
    if (!serial_ok) return;
    if (inb(COM1 + 5) & 1) serial_pending = inb(COM1);
    outb(COM1 + 1, 0x00);   /* no interrupts                    */
    outb(COM1 + 3, 0x80);   /* DLAB on                          */
    outb(COM1 + 0, 0x01);   /* 115200 baud                      */
    outb(COM1 + 1, 0x00);
    outb(COM1 + 3, 0x03);   /* 8 bits, no parity, 1 stop        */
    outb(COM1 + 4, 0x03);   /* DTR, RTS. The FIFO control register is left alone: changing it
                               flushes bytes already received. */
}
static void serial_put(char c) {
    if (!serial_ok) return;
    for (int i = 0; i < 100000 && !(inb(COM1 + 5) & 0x20); i++) {}
    outb(COM1, (u8)c);
}
static int serial_get(void) {
    if (serial_pending >= 0) { int c = serial_pending; serial_pending = -1; return c; }
    return serial_ok && (inb(COM1 + 5) & 1) ? inb(COM1) : -1;
}

/* ───────────────────────── VGA text mode ───────────────────────── */

#define VGA ((volatile u16 *)0xB8000)
#define COLS 80
#define ROWS 25
static int cur_x, cur_y;
static u8 colour = 0x07;               /* light grey on black */
static int esc_state;                  /* inside an ANSI escape sequence: 1 = ESC, 2 = CSI */
static int esc_args[4], esc_n;

static void vga_cursor(void) {
    u16 pos = (u16)(cur_y * COLS + cur_x);
    outb(0x3D4, 0x0F); outb(0x3D5, pos & 0xFF);
    outb(0x3D4, 0x0E); outb(0x3D5, pos >> 8);
}
static void vga_clear(void) {
    for (int i = 0; i < COLS * ROWS; i++) VGA[i] = (u16)colour << 8 | ' ';
    cur_x = cur_y = 0;
    vga_cursor();
}
static void vga_scroll(void) {
    for (int i = 0; i < COLS * (ROWS - 1); i++) VGA[i] = VGA[i + COLS];
    for (int i = COLS * (ROWS - 1); i < COLS * ROWS; i++) VGA[i] = (u16)colour << 8 | ' ';
    cur_y = ROWS - 1;
}

/* ANSI SGR colours (std.console) map onto the 16 VGA colours. */
static const u8 ansi_to_vga[8] = {0, 4, 2, 6, 1, 5, 3, 7};
static void ansi_sgr(void) {
    if (esc_n == 0) { colour = 0x07; return; }
    for (int i = 0; i < esc_n; i++) {
        int a = esc_args[i];
        if (a == 0) colour = 0x07;
        else if (a == 1) colour |= 0x08;
        else if (a >= 30 && a <= 37) colour = (colour & 0xF8) | ansi_to_vga[a - 30];
        else if (a >= 90 && a <= 97) colour = (colour & 0xF0) | 0x08 | ansi_to_vga[a - 90];
        else if (a >= 40 && a <= 47) colour = (colour & 0x8F) | (u8)(ansi_to_vga[a - 40] << 4);
        else if (a == 39) colour = (colour & 0xF0) | 0x07;
        else if (a == 49) colour &= 0x0F;
    }
}
static void vga_put(char ch) {
    u8 c = (u8)ch;
    if (esc_state == 1) { esc_state = c == '[' ? 2 : 0; esc_n = 0; esc_args[0] = 0; return; }
    if (esc_state == 2) {
        if (c >= '0' && c <= '9') { if (esc_n == 0) esc_n = 1; esc_args[esc_n - 1] = esc_args[esc_n - 1] * 10 + (c - '0'); return; }
        if (c == ';') { if (esc_n == 0) esc_n = 1; if (esc_n < 4) esc_args[esc_n++] = 0; return; }
        esc_state = 0;
        if (c == 'm') ansi_sgr();
        else if (c == 'J') vga_clear();
        else if (c == 'H') { cur_y = esc_n > 0 && esc_args[0] ? esc_args[0] - 1 : 0; cur_x = esc_n > 1 && esc_args[1] ? esc_args[1] - 1 : 0; }
        return;
    }
    if (c == 0x1B) { esc_state = 1; return; }
    if (c == '\n') { cur_x = 0; cur_y++; }
    else if (c == '\r') cur_x = 0;
    else if (c == '\b') { if (cur_x) cur_x--; }
    else if (c == '\t') cur_x = (cur_x + 8) & ~7;
    else if (c >= 0x20 && c < 0x80) { VGA[cur_y * COLS + cur_x] = (u16)colour << 8 | c; cur_x++; }
    /* bytes of UTF-8 sequences (0x80+) have no VGA glyph and are skipped */
    if (cur_x >= COLS) { cur_x = 0; cur_y++; }
    if (cur_y >= ROWS) vga_scroll();
}

static void console_write(const char *s, size_t n) {
    for (size_t i = 0; i < n; i++) {
        if (s[i] == '\n') serial_put('\r');
        serial_put(s[i]);
        vga_put(s[i]);
    }
    vga_cursor();
}

/* ───────────────────────── PS/2 keyboard ───────────────────────── */

static const char kb_lower[128] = {
    0, 27, '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '-', '=', '\b', '\t',
    'q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p', '[', ']', '\n', 0, 'a', 's',
    'd', 'f', 'g', 'h', 'j', 'k', 'l', ';', '\'', '`', 0, '\\', 'z', 'x', 'c', 'v',
    'b', 'n', 'm', ',', '.', '/', 0, '*', 0, ' ',
};
static const char kb_upper[128] = {
    0, 27, '!', '@', '#', '$', '%', '^', '&', '*', '(', ')', '_', '+', '\b', '\t',
    'Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P', '{', '}', '\n', 0, 'A', 'S',
    'D', 'F', 'G', 'H', 'J', 'K', 'L', ':', '"', '~', 0, '|', 'Z', 'X', 'C', 'V',
    'B', 'N', 'M', '<', '>', '?', 0, '*', 0, ' ',
};
static int kb_shift;
static int keyboard_get(void) {
    if (!(inb(0x64) & 1)) return -1;
    u8 sc = inb(0x60);
    if (sc == 0x2A || sc == 0x36) { kb_shift = 1; return -1; }
    if (sc == 0xAA || sc == 0xB6) { kb_shift = 0; return -1; }
    if (sc & 0x80) return -1;
    char c = (kb_shift ? kb_upper : kb_lower)[sc & 0x7F];
    return c ? (u8)c : -1;
}

/* Blocking read of one byte. Keys typed on the PS/2 keyboard are echoed, the way a
 * terminal in cooked mode would; serial input is echoed by the host terminal. */
int getchar(void) {
    for (;;) {
        int c = serial_get();
        if (c == 4) return -1;                    /* Ctrl-D: end of input, as in a terminal */
        if (c >= 0) return c == '\r' ? '\n' : c;
        c = keyboard_get();
        if (c >= 0) { char ch = (char)c; console_write(&ch, 1); return c; }
        __asm__ volatile("pause");
    }
}

/* ───────────────────────── formatting ───────────────────────── */

typedef struct { char *buf; size_t cap, len; int to_console; } out_t;

static void out_ch(out_t *o, char c) {
    if (o->to_console) { console_write(&c, 1); o->len++; return; }
    if (o->len + 1 < o->cap) o->buf[o->len] = c;
    o->len++;
}
static void out_str(out_t *o, const char *s, size_t n) { while (n--) out_ch(o, *s++); }

static void out_u64(out_t *o, u64 v, int base, int upper) {
    char tmp[24]; int n = 0;
    const char *dig = upper ? "0123456789ABCDEF" : "0123456789abcdef";
    do { tmp[n++] = dig[v % base]; v /= base; } while (v);
    while (n) out_ch(o, tmp[--n]);
}

/* %g with the default precision (6 significant digits), like C: fixed notation when the
 * exponent is in -5..5, exponential otherwise, trailing zeros dropped. */
static void out_g(out_t *o, double v) {
    if (v != v) { out_str(o, "nan", 3); return; }
    if (v < 0 || (v == 0 && 1 / v < 0)) { out_ch(o, '-'); v = -v; }
    if (v > 1.7976931348623157e308) { out_str(o, "inf", 3); return; }
    if (v == 0) { out_ch(o, '0'); return; }
    int e = 0;
    double m = v;
    while (m >= 10) { m /= 10; e++; }
    while (m < 1) { m *= 10; e--; }
    /* 6 significant digits, rounded */
    u64 digits = (u64)(m * 100000.0 + 0.5);
    if (digits >= 1000000) { digits /= 10; e++; }
    char d[6];
    for (int i = 5; i >= 0; i--) { d[i] = (char)('0' + digits % 10); digits /= 10; }
    int last = 5;
    while (last > 0 && d[last] == '0') last--;
    if (e < -4 || e >= 6) {
        out_ch(o, d[0]);
        if (last > 0) { out_ch(o, '.'); out_str(o, d + 1, (size_t)last); }
        out_ch(o, 'e'); out_ch(o, e < 0 ? '-' : '+');
        int ae = e < 0 ? -e : e;
        if (ae < 10) out_ch(o, '0');
        out_u64(o, (u64)ae, 10, 0);
    } else if (e >= 0) {
        for (int i = 0; i <= e; i++) out_ch(o, i <= 5 ? d[i] : '0');
        if (last > e) { out_ch(o, '.'); out_str(o, d + e + 1, (size_t)(last - e)); }
    } else {
        out_str(o, "0.", 2);
        for (int i = 0; i < -e - 1; i++) out_ch(o, '0');
        out_str(o, d, (size_t)last + 1);
    }
}

static void vformat(out_t *o, const char *f, va_list ap) {
    for (; *f; f++) {
        if (*f != '%') { out_ch(o, *f); continue; }
        f++;
        int lng = 0;
        while (*f == 'l' || *f == 'z' || *f == 'h') { if (*f != 'h') lng++; f++; }
        switch (*f) {
        case 's': { const char *s = va_arg(ap, const char *); if (!s) s = "(null)"; out_str(o, s, strlen(s)); break; }
        case 'c': out_ch(o, (char)va_arg(ap, int)); break;
        case 'd': case 'i': {
            i64 v = lng ? va_arg(ap, i64) : va_arg(ap, int);
            if (v < 0) { out_ch(o, '-'); out_u64(o, (u64)0 - (u64)v, 10, 0); }
            else out_u64(o, (u64)v, 10, 0);
            break;
        }
        case 'u': out_u64(o, lng ? va_arg(ap, u64) : va_arg(ap, u32), 10, 0); break;
        case 'x': out_u64(o, lng ? va_arg(ap, u64) : va_arg(ap, u32), 16, 0); break;
        case 'X': out_u64(o, lng ? va_arg(ap, u64) : va_arg(ap, u32), 16, 1); break;
        case 'p': out_str(o, "0x", 2); out_u64(o, (u64)va_arg(ap, void *), 16, 0); break;
        case 'g': case 'f': case 'e': out_g(o, va_arg(ap, double)); break;
        case '%': out_ch(o, '%'); break;
        default: out_ch(o, '%'); out_ch(o, *f); break;
        }
    }
}

int printf(const char *f, ...) {
    out_t o = {0, 0, 0, 1};
    va_list ap; va_start(ap, f); vformat(&o, f, ap); va_end(ap);
    return (int)o.len;
}
int dprintf(int fd, const char *f, ...) {
    (void)fd;                        /* stdout and stderr share the screen */
    out_t o = {0, 0, 0, 1};
    va_list ap; va_start(ap, f); vformat(&o, f, ap); va_end(ap);
    return (int)o.len;
}
int snprintf(char *buf, size_t cap, const char *f, ...) {
    out_t o = {buf, cap, 0, 0};
    va_list ap; va_start(ap, f); vformat(&o, f, ap); va_end(ap);
    if (cap) buf[o.len < cap ? o.len : cap - 1] = 0;
    return (int)o.len;
}
int fflush(void *f) { (void)f; return 0; }
/* the optimiser turns printf("x\n") and friends into these */
int putchar(int c) { char ch = (char)c; console_write(&ch, 1); return c; }
int puts(const char *s) { console_write(s, strlen(s)); console_write("\n", 1); return 0; }
int fputc(int c, void *f) { (void)f; return putchar(c); }
int fputs(const char *s, void *f) { (void)f; console_write(s, strlen(s)); return 0; }
size_t fwrite(const void *p, size_t sz, size_t n, void *f) { (void)f; console_write(p, sz * n); return n; }

/* ───────────────────────── heap ───────────────────────── */
/* First-fit over an explicit list of free blocks only, so allocating stays fast however
 * many blocks are in use. Every block starts with a 32-byte header that records its size
 * and its physical predecessor, so free() merges a block with free neighbours on both
 * sides. Payloads are 16-byte aligned. */

extern char __heap_start[];
typedef struct block {
    size_t size;                 /* whole block, header included; multiple of 16 */
    size_t free;
    struct block *prev_phys;     /* the block just below in memory, or NULL */
    struct block *next_free;     /* free list link (meaningful while free)  */
} block_t;
#define HDR ((size_t)sizeof(block_t))
static block_t *free_list;
static char *heap_lo, *heap_hi;
static u64 heap_bytes;

static block_t *next_phys(block_t *b) {
    char *n = (char *)b + b->size;
    return n < heap_hi ? (block_t *)n : NULL;
}
static void free_unlink(block_t *b) {
    for (block_t **pp = &free_list; *pp; pp = &(*pp)->next_free)
        if (*pp == b) { *pp = b->next_free; return; }
}
static void free_push(block_t *b) { b->free = 1; b->next_free = free_list; free_list = b; }

static void heap_init(u64 end) {
    u64 start = ((u64)__heap_start + 15) & ~15ULL;
    if (end <= start + 4096) end = start + (16ULL << 20);
    end &= ~15ULL;
    heap_lo = (char *)start; heap_hi = (char *)end;
    block_t *b = (block_t *)start;
    b->size = end - start; b->prev_phys = NULL;
    free_list = NULL; free_push(b);
    heap_bytes = end - start;
}

void *malloc(size_t n) {
    size_t need = ((n + 15) & ~(size_t)15) + HDR;
    for (block_t **pp = &free_list; *pp; pp = &(*pp)->next_free) {
        block_t *b = *pp;
        if (b->size < need) continue;
        *pp = b->next_free;
        if (b->size - need >= HDR + 16) {         /* split off the tail as a new free block */
            block_t *rest = (block_t *)((char *)b + need);
            rest->size = b->size - need;
            rest->prev_phys = b;
            block_t *after = next_phys(rest);
            if (after) after->prev_phys = rest;
            b->size = need;
            free_push(rest);
        }
        b->free = 0;
        return (char *)b + HDR;
    }
    return NULL;
}
void free(void *p) {
    if (!p) return;
    block_t *b = (block_t *)((char *)p - HDR);
    block_t *n = next_phys(b);
    if (n && n->free) {                            /* absorb the free block above */
        free_unlink(n);
        b->size += n->size;
        block_t *after = next_phys(b);
        if (after) after->prev_phys = b;
    }
    block_t *prev = b->prev_phys;
    if (prev && prev->free) {                      /* or melt into the free block below */
        prev->size += b->size;
        block_t *after = next_phys(prev);
        if (after) after->prev_phys = prev;
        return;
    }
    free_push(b);
}
void *calloc(size_t n, size_t m) {
    size_t t = n * m;
    void *p = malloc(t);
    if (p) memset(p, 0, t);
    return p;
}
void *realloc(void *p, size_t n) {
    if (!p) return malloc(n);
    block_t *b = (block_t *)((char *)p - HDR);
    size_t have = b->size - HDR;
    if (n <= have) return p;
    void *q = malloc(n);
    if (q) { memcpy(q, p, have); free(p); }
    return q;
}

/* ───────────────────────── time ───────────────────────── */

/* Busy-wait about one millisecond on PIT channel 2 (the speaker timer). */
static void pit_wait_1ms(void) {
    outb(0x61, (inb(0x61) & 0xFD) | 0x01);   /* gate on, speaker off */
    outb(0x43, 0xB0);                         /* channel 2, lobyte/hibyte, mode 0 */
    outb(0x42, 1193 & 0xFF);                  /* 1193182 Hz / 1000 */
    outb(0x42, 1193 >> 8);
    u8 t = inb(0x61) & 0xFE;                  /* restart the count */
    outb(0x61, t); outb(0x61, t | 1);
    while (!(inb(0x61) & 0x20)) {}
}
int usleep(u32 us) {
    for (u32 ms = (us + 999) / 1000; ms; ms--) pit_wait_1ms();
    return 0;
}

/* ───────────────────────── randomness ───────────────────────── */

static u64 rng_state;
static int has_rdrand;
int getentropy(void *buf, size_t n) {
    u8 *p = buf;
    while (n) {
        u64 r = 0;
        int ok = 0;
        if (has_rdrand) {
            for (int i = 0; i < 10 && !ok; i++) __asm__ volatile("rdrand %0; setc %b1" : "=r"(r), "=q"(ok));
        }
        if (!ok) {   /* xorshift64*, seeded from the TSC */
            rng_state ^= rdtsc();
            rng_state ^= rng_state >> 12; rng_state ^= rng_state << 25; rng_state ^= rng_state >> 27;
            r = rng_state * 0x2545F4914F6CDD1DULL;
        }
        for (int i = 0; i < 8 && n; i++, n--) { *p++ = (u8)r; r >>= 8; }
    }
    return 0;
}

/* ───────────────────────── threads (single CPU, no scheduler) ───────────────────────── */

int pthread_create(void *t, void *attr, void *(*fn)(void *), void *arg) {
    (void)attr;
    *(u64 *)t = 1;
    fn(arg);
    return 0;
}
int pthread_join(u64 t, void **ret) { (void)t; if (ret) *ret = NULL; return 0; }
int pthread_mutex_init(void *m, void *a) { (void)m; (void)a; return 0; }
int pthread_mutex_lock(void *m) { (void)m; return 0; }
int pthread_mutex_unlock(void *m) { (void)m; return 0; }
int pthread_mutex_destroy(void *m) { (void)m; return 0; }

/* ───────────────────────── exit ───────────────────────── */

static void halt_forever(void) { for (;;) __asm__ volatile("cli; hlt"); }

/* atexit handlers run in reverse order of registration, as in C (the memory checker's
 * leak report is one). */
static void (*exit_handlers[32])(void);
static int exit_count;
int atexit(void (*fn)(void)) {
    if (exit_count == 32) return -1;
    exit_handlers[exit_count++] = fn;
    return 0;
}

void exit(int code) {
    while (exit_count > 0) exit_handlers[--exit_count]();
    static const char msg[] = "\n[quill: kernel finished; halted]\n";
    if (code) {
        char line[48];
        int n = snprintf(line, sizeof line, "\n[quill: kernel exited with code %d]\n", code);
        console_write(line, (size_t)n);
    } else {
        console_write(msg, sizeof msg - 1);
    }
    /* QEMU's isa-debug-exit (iobase 0xf4) makes QEMU exit with status (code << 1) | 1. */
    outb(0xF4, (u8)code);
    halt_forever();
}

void quill_cpu_fault(u64 vector, u64 error, u64 rip) {
    static const char *names[] = {
        "divide error", "debug", "NMI", "breakpoint", "overflow", "bound range", "invalid opcode",
        "device not available", "double fault", "coprocessor overrun", "invalid TSS", "segment not present",
        "stack fault", "general protection fault", "page fault", "reserved", "x87 floating point",
        "alignment check", "machine check", "SIMD floating point", "virtualisation", "control protection",
    };
    const char *name = vector < sizeof names / sizeof *names ? names[vector] : "reserved";
    u64 cr2 = 0;
    if (vector == 14) __asm__ volatile("mov %%cr2, %0" : "=r"(cr2));
    char line[160];
    int n = snprintf(line, sizeof line, "\n\x1b[91mCPU exception %llu (%s), error %llx, at rip %p",
                     vector, name, error, (void *)rip);
    console_write(line, (size_t)n);
    if (vector == 14) {
        n = snprintf(line, sizeof line, ", address %p", (void *)cr2);
        console_write(line, (size_t)n);
        if (cr2 < 4096) {
            static const char hint[] = " (a null pointer: out of memory? try more RAM, e.g. quill boot --memory 1G)";
            console_write(hint, sizeof hint - 1);
        }
    }
    console_write("\x1b[0m\n", 5);
    outb(0xF4, 3);
    halt_forever();
}

/* ───────────────────────── libm ───────────────────────── */
/* SSE has square root; the rest use the x87 FPU, which every x86_64 CPU still carries. */

double sqrt(double x) { double r; __asm__("sqrtsd %1, %0" : "=x"(r) : "x"(x)); return r; }
double fabs(double x) { return x < 0 ? -x : x; }
double sin(double x) { __asm__("fsin" : "+t"(x)); return x; }
double cos(double x) { __asm__("fcos" : "+t"(x)); return x; }
double tan(double x) { double one; __asm__("fptan" : "+t"(x), "=u"(one)); return x; }
double atan2(double y, double x) {
    double r;
    __asm__("fpatan" : "=t"(r) : "0"(x), "u"(y) : "st(1)");
    return r;
}
double atan(double x) { return atan2(x, 1.0); }
double asin(double x) { return atan2(x, sqrt((1 - x) * (1 + x))); }
double acos(double x) { return atan2(sqrt((1 - x) * (1 + x)), x); }
double floor(double x) {
    if (x != x || x >= 4503599627370496.0 || x <= -4503599627370496.0) return x;
    double t = (double)(i64)x;
    return t > x ? t - 1 : t;
}
double ceil(double x) { double f = floor(x); return f < x ? f + 1 : f; }
double trunc(double x) { return x < 0 ? ceil(x) : floor(x); }
double round(double x) { return x < 0 ? -floor(-x + 0.5) : floor(x + 0.5); }
double fmod(double x, double y) {
    double r;
    __asm__("1: fprem; fnstsw %%ax; testb $4, %%ah; jnz 1b" : "=t"(r) : "0"(x), "u"(y) : "ax", "cc");
    return r;
}
/* log2(x) via FYL2X, 2^x via F2XM1 + FSCALE */
static double log2_(double x) {
    double r;
    __asm__("fld1; fxch; fyl2x" : "=t"(r) : "0"(x));
    return r;
}
static double exp2_(double x) {
    double i = round(x), f = x - i, r;
    __asm__("f2xm1" : "+t"(f));
    f += 1.0;
    __asm__("fscale" : "=t"(r) : "0"(f), "u"(i));
    return r;
}
double log(double x) { return x > 0 ? log2_(x) * 0.6931471805599453 : (x == 0 ? -1.0 / 0.0 : 0.0 / 0.0); }
double log10(double x) { return x > 0 ? log2_(x) * 0.30102999566398120 : (x == 0 ? -1.0 / 0.0 : 0.0 / 0.0); }
double exp(double x) { return exp2_(x * 1.4426950408889634); }
double pow(double x, double y) {
    if (y == 0) return 1;
    if (x == 0) return y > 0 ? 0 : 1.0 / 0.0;
    if (x < 0) {
        double yi = trunc(y);
        if (yi != y) return 0.0 / 0.0;
        double r = exp2_(y * log2_(-x));
        return ((i64)yi & 1) ? -r : r;
    }
    return exp2_(y * log2_(x));
}
double sinh(double x) { double e = exp(x); return (e - 1 / e) / 2; }
double cosh(double x) { double e = exp(x); return (e + 1 / e) / 2; }
double tanh(double x) { if (x > 20) return 1; if (x < -20) return -1; double e = exp(2 * x); return (e - 1) / (e + 1); }

/* ───────────────────────── std.bare intrinsics ───────────────────────── */

i64 quill_bare_in8(i64 p) { return inb((u16)p); }
i64 quill_bare_in16(i64 p) { return inw((u16)p); }
i64 quill_bare_in32(i64 p) { return inl((u16)p); }
void quill_bare_out8(i64 p, i64 v) { outb((u16)p, (u8)v); }
void quill_bare_out16(i64 p, i64 v) { outw((u16)p, (u16)v); }
void quill_bare_out32(i64 p, i64 v) { outl((u16)p, (u32)v); }
i64 quill_bare_rdtsc(void) { return (i64)rdtsc(); }
void quill_bare_halt(void) { __asm__ volatile("hlt"); }
void quill_bare_cli(void) { __asm__ volatile("cli"); }
void quill_bare_sti(void) { __asm__ volatile("sti"); }
void quill_bare_pause(void) { __asm__ volatile("pause"); }
void quill_bare_reboot(void) {
    while (inb(0x64) & 2) {}
    outb(0x64, 0xFE);                 /* pulse the CPU reset line through the 8042 */
    halt_forever();
}
void quill_bare_poweroff(void) { outb(0xF4, 0); outw(0x604, 0x2000); halt_forever(); }  /* QEMU */
void quill_bare_vga_put(i64 x, i64 y, i64 ch, i64 attr) {
    if (x >= 0 && x < COLS && y >= 0 && y < ROWS) VGA[y * COLS + x] = (u16)((attr & 0xFF) << 8 | (ch & 0xFF));
}
i64 quill_bare_vga_get(i64 x, i64 y) {
    return x >= 0 && x < COLS && y >= 0 && y < ROWS ? VGA[y * COLS + x] : 0;
}
void quill_bare_vga_clear(void) { vga_clear(); }
void quill_bare_vga_cursor(i64 x, i64 y) {
    if (x >= 0 && x < COLS && y >= 0 && y < ROWS) { cur_x = (int)x; cur_y = (int)y; vga_cursor(); }
}
void quill_bare_vga_colour(i64 attr) { colour = (u8)attr; }
void quill_bare_serial_write(const char *s) { while (*s) serial_put(*s++); }
i64 quill_bare_serial_read(void) { return serial_get(); }
i64 quill_bare_key(void) { int c = serial_get(); return c >= 0 ? c : keyboard_get(); }
i64 quill_bare_heap_bytes(void) { return (i64)heap_bytes; }
static u64 boot_mem_bytes;
i64 quill_bare_memory_bytes(void) { return (i64)boot_mem_bytes; }
void quill_bare_sleep_ms(i64 ms) { while (ms-- > 0) pit_wait_1ms(); }

/* ───────────────────────── entry ───────────────────────── */

extern int main(void);
typedef void (*ctor_t)(void);
extern ctor_t __init_array_start[], __init_array_end[];

struct multiboot_info { u32 flags, mem_lower, mem_upper; };

void quill_kmain(u32 magic, u32 info) {
    serial_init();
    vga_clear();
    u64 mem_end = 0;
    if (magic == 0x2BADB002 && info) {
        struct multiboot_info *mb = (struct multiboot_info *)(u64)info;
        if (mb->flags & 1) {
            mem_end = 0x100000ULL + (u64)mb->mem_upper * 1024;   /* mem_upper counts KiB above 1 MiB */
            boot_mem_bytes = mem_end;
            if (mem_end > 0xC0000000ULL) mem_end = 0xC0000000ULL; /* stay below the PCI hole */
        }
    }
    heap_init(mem_end);
    u32 a, b, c, d;
    cpuid(1, &a, &b, &c, &d);
    has_rdrand = (c >> 30) & 1;
    rng_state = rdtsc() | 1;
    for (ctor_t *f = __init_array_start; f < __init_array_end; f++) (*f)();
    exit(main());
}
