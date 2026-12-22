// Reel's night light. Reads a colour temperature (kelvin) per line on stdin and fades to it.
// The screen returns to normal by itself when this exits. Build: scripts/night/build.sh
#define _GNU_SOURCE
#include <math.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include "gamma.h"

struct out { uint32_t name, size; struct wl_output *wl; struct zwlr_gamma_control_v1 *g; struct out *next; };
static struct out *outs;
static struct zwlr_gamma_control_manager_v1 *mgr;
static double now = 6500, goal = 6500;

static double clamp(double v) { return v < 0 ? 0 : v > 1 ? 1 : v; }
static void white(double k, double c[3]) {          // blackbody colour, scaled so 6500 K is neutral
    double t = k / 100;
    c[0] = 1;
    c[1] = clamp((99.4708 * log(t) - 161.1196) / (99.4708 * log(65) - 161.1196));
    c[2] = t <= 19 ? 0 : clamp((138.5177 * log(t - 10) - 305.0448) / (138.5177 * log(55) - 305.0448));
}
static void paint(struct out *o) {
    if (!o->g || !o->size) return;
    size_t len = o->size * 6;
    int fd = memfd_create("gamma", MFD_CLOEXEC);
    if (fd < 0 || ftruncate(fd, len) < 0) { if (fd >= 0) close(fd); return; }
    uint16_t *m = mmap(0, len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (m == MAP_FAILED) { close(fd); return; }
    double c[3]; white(now, c);
    for (int ch = 0; ch < 3; ch++)
        for (uint32_t i = 0; i < o->size; i++) m[ch * o->size + i] = 65535.0 * i / (o->size - 1) * c[ch];
    munmap(m, len);
    zwlr_gamma_control_v1_set_gamma(o->g, fd);
    close(fd);
}
static void size_(void *d, struct zwlr_gamma_control_v1 *g, uint32_t n) { struct out *o = d; o->size = n; paint(o); }
static void failed(void *d, struct zwlr_gamma_control_v1 *g) { struct out *o = d; zwlr_gamma_control_v1_destroy(g); o->g = 0; puts("unavailable"); fflush(stdout); }
static const struct zwlr_gamma_control_v1_listener gl = { size_, failed };
static void take(struct out *o) { if (mgr && !o->g) { o->g = zwlr_gamma_control_manager_v1_get_gamma_control(mgr, o->wl); zwlr_gamma_control_v1_add_listener(o->g, &gl, o); } }
static void add(void *d, struct wl_registry *r, uint32_t n, const char *i, uint32_t v) {
    if (!strcmp(i, "wl_output")) {
        struct out *o = calloc(1, sizeof *o); o->name = n; o->wl = wl_registry_bind(r, n, &wl_output_interface, 1); o->next = outs; outs = o; take(o);
    } else if (!strcmp(i, "zwlr_gamma_control_manager_v1")) {
        mgr = wl_registry_bind(r, n, &zwlr_gamma_control_manager_v1_interface, 1);
        for (struct out *o = outs; o; o = o->next) take(o);
    }
}
static void gone(void *d, struct wl_registry *r, uint32_t n) {
    for (struct out **p = &outs; *p; p = &(*p)->next) if ((*p)->name == n) {
        struct out *o = *p; *p = o->next; if (o->g) zwlr_gamma_control_v1_destroy(o->g); wl_output_destroy(o->wl); free(o); return;
    }
}
static const struct wl_registry_listener rl = { add, gone };

int main(void) {
    struct wl_display *d = wl_display_connect(0);
    if (!d) return 1;
    wl_registry_add_listener(wl_display_get_registry(d), &rl, 0);
    wl_display_roundtrip(d);
    if (!mgr) { puts("unavailable"); return 2; }
    char buf[256]; size_t have = 0;
    struct pollfd p[2] = { { wl_display_get_fd(d), POLLIN, 0 }, { 0, POLLIN, 0 } };
    for (;;) {
        while (wl_display_prepare_read(d)) wl_display_dispatch_pending(d);
        wl_display_flush(d);
        int moving = fabs(now - goal) > 1;
        if (poll(p, 2, moving ? 33 : -1) < 0) { wl_display_cancel_read(d); continue; }
        if (p[0].revents & POLLIN) { if (wl_display_read_events(d) < 0) return 1; } else wl_display_cancel_read(d);
        if (p[0].revents & (POLLHUP | POLLERR)) return 1;
        wl_display_dispatch_pending(d);
        if (p[1].revents) {
            ssize_t n = read(0, buf + have, sizeof buf - 1 - have);
            if (n <= 0) return 0;
            have += n; buf[have] = 0;
            char *s = buf, *e;
            while ((e = strchr(s, '\n'))) { double k = atof(s); if (k >= 1500 && k <= 6500) goal = k; s = e + 1; }
            have = strlen(s); memmove(buf, s, have + 1);
            if (have > sizeof buf - 2) have = 0;
        }
        if (moving) {
            now += (goal - now) * 0.07;
            if (fabs(now - goal) < 8) now = goal;
            for (struct out *o = outs; o; o = o->next) paint(o);
        }
    }
}
