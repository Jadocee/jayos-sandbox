/*
 * sandbox-pointer: a pointer for the sandbox's headless compositor.
 *
 *   sandbox-pointer click X Y [left|right|middle]
 *   sandbox-pointer hold X Y MILLISECONDS      press, wait, release
 *   sandbox-pointer scroll X Y NOTCHES         positive is down
 *   sandbox-pointer move X Y
 *   sandbox-pointer drag X Y X2 Y2 MILLISECONDS  press, move there over the
 *                                               time in 16 ms steps, release
 *   sandbox-pointer hover X Y MS [X2 Y2 MS2]...  rest there, then glide to
 *                                               each next point and rest
 *
 * HOVER. The device each run makes goes when it exits, and
 * with no pointer device left sway takes the seat's pointer away: every client
 * is sent a leave, so a hover ended before a shot could be taken, and a
 * tooltip, which shows only under a pointer that stays, was never drawn. One
 * run holds the device for the whole path, gliding between points in 16 ms
 * steps over 120 ms, as a hand passes from one item to the next, so a shot
 * taken while it rests shows what the pointer is over (the control room's
 * folded sidebar, whose tooltip was reported not to follow the pointer).
 *
 * WHY IT EXISTS. sway's headless backend has no input device, so its seat
 * offers no pointer and no client is ever sent one: `swaymsg seat seat0 cursor
 * press button5` reports success and nothing scrolls (sandbox.sh, as
 * run). A surface could be opened over IPC and drawn, but not scrolled,
 * clicked or held, so a control below a page's fold and a key's pressed state
 * could not be seen at all. The wlroots virtual pointer protocol makes a
 * device the compositor treats as a mouse; sway and Hyprland both speak it.
 *
 * WHY BY HAND. The protocol's two interfaces are written out below, as
 * wayland-scanner would generate them from wlr-virtual-pointer-unstable-v1.xml,
 * so the session needs no copy of the XML and no package beyond libwayland
 * and the compiler base-devel already has. The opcodes and signatures are the
 * protocol's, version 2 (wlr-protocols, unstable/wlr-virtual-pointer-unstable-v1.xml).
 *
 * The drag is for a slider: a press, a move and a release are three runs of
 * this program, and the device each run makes is a new one, so a press held
 * across them is released when its device goes. One run holds the button
 * through the motion, as a hand does (the island's mixer, whose
 * rows a poll made again under a held slider -- which a press and a release
 * in place never showed).
 *
 * Coordinates are the output's own pixels, sent as motion_absolute over the
 * extent of the first output the registry names, which in the sandbox is the
 * only one. Exit status: 0 done, 1 refused by the arguments, 2 no compositor or
 * no virtual pointer to be had.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>

/* ── the protocol, as wayland-scanner would write it ───────────────────────── */

extern const struct wl_interface zwlr_virtual_pointer_v1_interface;

static const struct wl_interface *manager_types[] = {
    &wl_seat_interface, &zwlr_virtual_pointer_v1_interface,
    &wl_seat_interface, &wl_output_interface, &zwlr_virtual_pointer_v1_interface,
};
static const struct wl_message manager_requests[] = {
    {"create_virtual_pointer", "?on", manager_types + 0},
    {"destroy", "", NULL},
    {"create_virtual_pointer_with_output", "2?o?on", manager_types + 2},
};
static const struct wl_interface zwlr_virtual_pointer_manager_v1_interface = {
    "zwlr_virtual_pointer_manager_v1", 2, 3, manager_requests, 0, NULL,
};

static const struct wl_interface *null_types[8];
static const struct wl_message pointer_requests[] = {
    {"motion", "uff", null_types},
    {"motion_absolute", "uuuuu", null_types},
    {"button", "uuu", null_types},
    {"axis", "uuf", null_types},
    {"frame", "", null_types},
    {"axis_source", "u", null_types},
    {"axis_stop", "uu", null_types},
    {"axis_discrete", "uufi", null_types},
    {"destroy", "", null_types},
};
const struct wl_interface zwlr_virtual_pointer_v1_interface = {
    "zwlr_virtual_pointer_v1", 2, 9, pointer_requests, 0, NULL,
};

enum { P_MOTION_ABSOLUTE = 1, P_BUTTON = 2, P_FRAME = 4, P_AXIS_SOURCE = 5, P_AXIS_DISCRETE = 7, P_DESTROY = 8 };

/* linux/input-event-codes.h, written out so no kernel header is needed. */
#define BTN_LEFT 0x110
#define BTN_RIGHT 0x111
#define BTN_MIDDLE 0x112

/* ── the registry ──────────────────────────────────────────────────────────── */

static struct wl_seat *seat;
static struct wl_output *output;
static struct wl_proxy *manager;
static int32_t out_w, out_h;

static void mode(void *d, struct wl_output *o, uint32_t flags, int32_t w, int32_t h, int32_t r) {
    (void)d; (void)o; (void)r;
    if (flags & WL_OUTPUT_MODE_CURRENT) { out_w = w; out_h = h; }
}
static void geometry(void *d, struct wl_output *o, int32_t x, int32_t y, int32_t pw, int32_t ph,
                     int32_t sp, const char *make, const char *model, int32_t t) {
    (void)d; (void)o; (void)x; (void)y; (void)pw; (void)ph; (void)sp; (void)make; (void)model; (void)t;
}
static void done(void *d, struct wl_output *o) { (void)d; (void)o; }
static void scale(void *d, struct wl_output *o, int32_t f) { (void)d; (void)o; (void)f; }
static const struct wl_output_listener output_listener = {geometry, mode, done, scale, NULL, NULL};

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t ver) {
    (void)d;
    if (!strcmp(iface, wl_seat_interface.name) && !seat)
        seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
    else if (!strcmp(iface, wl_output_interface.name) && !output) {
        output = wl_registry_bind(r, name, &wl_output_interface, ver < 2 ? ver : 2);
        wl_output_add_listener(output, &output_listener, NULL);
    } else if (!strcmp(iface, zwlr_virtual_pointer_manager_v1_interface.name) && !manager)
        manager = wl_registry_bind(r, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
}
static void global_remove(void *d, struct wl_registry *r, uint32_t name) { (void)d; (void)r; (void)name; }
static const struct wl_registry_listener registry_listener = {global, global_remove};

/* ── the requests ──────────────────────────────────────────────────────────── */

static uint32_t now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint32_t)(t.tv_sec * 1000 + t.tv_nsec / 1000000);
}

static void sleep_ms(long ms) {
    struct timespec t = {ms / 1000, (ms % 1000) * 1000000L};
    nanosleep(&t, NULL);
}

static void move_to(struct wl_proxy *p, uint32_t x, uint32_t y) {
    wl_proxy_marshal(p, P_MOTION_ABSOLUTE, now_ms(), x, y, (uint32_t)out_w, (uint32_t)out_h);
    wl_proxy_marshal(p, P_FRAME);
}

static void button(struct wl_proxy *p, uint32_t code, uint32_t pressed) {
    wl_proxy_marshal(p, P_BUTTON, now_ms(), code, pressed);
    wl_proxy_marshal(p, P_FRAME);
}

static int usage(void) {
    fprintf(stderr, "usage: sandbox-pointer click X Y [left|right|middle] | hold X Y MS | scroll X Y NOTCHES | move X Y"
                    " | drag X Y X2 Y2 MS | hover X Y MS [X2 Y2 MS2]...\n");
    return 1;
}

int main(int argc, char **argv) {
    if (argc < 4) return usage();
    const char *verb = argv[1];
    long x = strtol(argv[2], NULL, 10), y = strtol(argv[3], NULL, 10);
    if (x < 0 || y < 0) return usage();
    /* A drag's other three numbers are read before any compositor is
     * reached, so a wrong one is a 1 wherever it is run. */
    long x2 = 0, y2 = 0, drag_ms = 0;
    if (!strcmp(verb, "drag")) {
        if (argc < 7) return usage();
        x2 = strtol(argv[4], NULL, 10); y2 = strtol(argv[5], NULL, 10); drag_ms = strtol(argv[6], NULL, 10);
        if (x2 < 0 || y2 < 0 || drag_ms < 0) return usage();
    }
    /* A hover's points after the first, three numbers each, read as a drag's
     * are: before any compositor is reached. */
    if (!strcmp(verb, "hover")) {
        if (argc < 5 || (argc - 5) % 3 != 0) return usage();
        for (int i = 4; i < argc; i++)
            if (strtol(argv[i], NULL, 10) < 0) return usage();
    }

    struct wl_display *display = wl_display_connect(NULL);
    if (!display) { fprintf(stderr, "sandbox-pointer: no Wayland display (is the session up?)\n"); return 2; }
    struct wl_registry *registry = wl_display_get_registry(display);
    wl_registry_add_listener(registry, &registry_listener, NULL);
    wl_display_roundtrip(display);
    wl_display_roundtrip(display);
    if (!manager || !output || out_w <= 0 || out_h <= 0) {
        fprintf(stderr, "sandbox-pointer: the compositor offers no virtual pointer, or no output\n");
        return 2;
    }

    struct wl_proxy *p = wl_proxy_marshal_constructor(manager, 0, &zwlr_virtual_pointer_v1_interface, seat, NULL);
    /* The seat gains its pointer as the device appears, and a client binds
     * wl_pointer only once it has: an event sent at once would go before the
     * surface under it could hear it. */
    wl_display_roundtrip(display);
    sleep_ms(150);
    move_to(p, (uint32_t)x, (uint32_t)y);
    wl_display_roundtrip(display);
    sleep_ms(80);

    int rc = 0;
    if (!strcmp(verb, "move")) {
        /* moved above */
    } else if (!strcmp(verb, "click")) {
        uint32_t code = BTN_LEFT;
        if (argc > 4 && !strcmp(argv[4], "right")) code = BTN_RIGHT;
        else if (argc > 4 && !strcmp(argv[4], "middle")) code = BTN_MIDDLE;
        else if (argc > 4 && strcmp(argv[4], "left")) { rc = usage(); goto out; }
        button(p, code, 1);
        wl_display_roundtrip(display);
        sleep_ms(60);
        button(p, code, 0);
    } else if (!strcmp(verb, "hold")) {
        long ms = argc > 4 ? strtol(argv[4], NULL, 10) : 1000;
        if (ms < 0) { rc = usage(); goto out; }
        button(p, BTN_LEFT, 1);
        wl_display_roundtrip(display);
        sleep_ms(ms);
        button(p, BTN_LEFT, 0);
    } else if (!strcmp(verb, "drag")) {
        button(p, BTN_LEFT, 1);
        wl_display_roundtrip(display);
        long steps = drag_ms / 16 > 0 ? drag_ms / 16 : 1;
        for (long i = 1; i <= steps; i++) {
            move_to(p, (uint32_t)(x + (x2 - x) * i / steps), (uint32_t)(y + (y2 - y) * i / steps));
            wl_display_roundtrip(display);
            sleep_ms(16);
        }
        button(p, BTN_LEFT, 0);
    } else if (!strcmp(verb, "hover")) {
        sleep_ms(strtol(argv[4], NULL, 10));
        long px = x, py = y;
        for (int i = 5; i + 2 < argc; i += 3) {
            long nx = strtol(argv[i], NULL, 10), ny = strtol(argv[i + 1], NULL, 10);
            for (long s = 1; s <= 8; s++) {
                move_to(p, (uint32_t)(px + (nx - px) * s / 8), (uint32_t)(py + (ny - py) * s / 8));
                wl_display_roundtrip(display);
                sleep_ms(16);
            }
            px = nx; py = ny;
            sleep_ms(strtol(argv[i + 2], NULL, 10));
        }
    } else if (!strcmp(verb, "scroll")) {
        long n = argc > 4 ? strtol(argv[4], NULL, 10) : 1;
        long step = n < 0 ? -1 : 1;
        for (long i = 0; i != n; i += step) {
            /* A wheel notch: 15 units, one discrete step, as libinput reports one. */
            wl_proxy_marshal(p, P_AXIS_SOURCE, 0 /* wheel */);
            wl_proxy_marshal(p, P_AXIS_DISCRETE, now_ms(), 0 /* vertical */,
                             wl_fixed_from_int((int)(15 * step)), (int32_t)step);
            wl_proxy_marshal(p, P_FRAME);
            wl_display_roundtrip(display);
            sleep_ms(30);
        }
    } else {
        rc = usage();
    }

out:
    wl_display_roundtrip(display);
    sleep_ms(50);
    wl_proxy_marshal(p, P_DESTROY);
    wl_proxy_destroy(p);
    wl_display_roundtrip(display);
    wl_display_disconnect(display);
    return rc;
}
