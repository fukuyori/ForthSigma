/* The guest program for arm7.fs: what game code does. Compiled to ARM and to Thumb by build_load.py. */
typedef unsigned char u8; typedef unsigned short u16; typedef unsigned int u32; typedef short s16;
struct thing { int x, y, dx, dy; u8 kind, life; u16 tile; };
struct state { struct thing things[32]; u16 map[64 * 32], screen[32 * 20]; u32 random, frames, sum; u8 text[256]; };

__attribute__((noinline)) static u32 next_random(struct state *s) { u32 r = s->random; r ^= r << 13; r ^= r >> 17; r ^= r << 5; return s->random = r; }
__attribute__((noinline)) static int solid(struct state *s, int x, int y) { return s->map[((y >> 11) & 31) * 64 + ((x >> 11) & 63)] & 1; }
__attribute__((noinline)) static void move(struct state *s, struct thing *t) {
    int x = t->x + t->dx, y = t->y + t->dy;
    if (solid(s, x, t->y)) t->dx = -t->dx; else t->x = x;
    if (solid(s, t->x, y)) t->dy = -(t->dy >> 1); else t->y = y;
    t->dy += 12; if (t->dy > 900) t->dy = 900;
    if (t->life == 0) { t->kind = next_random(s) & 3; t->life = 200; t->dx = (int)(next_random(s) & 511) - 256; } else t->life--;
}
__attribute__((noinline)) static int hits(struct state *s) {
    int n = 0;
    for (int i = 0; i < 32; i++) for (int j = i + 1; j < 32; j++) {
        int dx = s->things[i].x - s->things[j].x, dy = s->things[i].y - s->things[j].y;
        if (dx < 0) dx = -dx;
        if (dx < 2048 && dy < 2048 && dy > -2048) n += s->things[i].kind * 3 + 1;
    }
    return n;
}
__attribute__((noinline)) static void draw(struct state *s, int sx, int sy) {
    u16 *to = s->screen;
    for (int y = 0; y < 20; y++) { const u16 *row = &s->map[((y + sy) & 31) * 64]; for (int x = 0; x < 32; x++) *to++ = row[(x + sx) & 63] | 0x1000; }
}
__attribute__((noinline)) static u32 check(const u8 *p, int n) { u32 a = 1, b = 0; while (n--) { a += *p++; b += a; if (a & 0x10000) a -= 0xFFF1; } return b << 16 ^ a; }

__attribute__((section(".start"), used, noreturn)) void start(struct state *s) {
    for (;;) {
        for (int i = 0; i < 32; i++) move(s, &s->things[i]);
        s->sum += hits(s); draw(s, s->frames >> 2, s->frames >> 3);
        for (int i = 0; i < 256; i++) s->text[i] = (u8)(s->text[i] + (i ^ s->sum));
        s->sum ^= check(s->text, 256); s->frames++;
    }
}
