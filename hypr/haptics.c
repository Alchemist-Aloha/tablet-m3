#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

#define MAX_DEVICES 4
#define EFFECT_COUNT 4

enum effect_kind {
    EFF_KEY = 0,
    EFF_MOD = 1,
    EFF_TICK = 2,
    EFF_HEAVY = 3,
};

struct effect_spec {
    uint16_t duration_ms;
    uint16_t base_strength;
};

static const struct effect_spec BASE_SPECS[EFFECT_COUNT] = {
    [EFF_KEY]   = { .duration_ms = 12, .base_strength = 0x5800 },
    [EFF_MOD]   = { .duration_ms = 16, .base_strength = 0x7c00 },
    [EFF_TICK]  = { .duration_ms = 10, .base_strength = 0x4200 },
    [EFF_HEAVY] = { .duration_ms = 24, .base_strength = 0xa800 },
};

struct haptic_dev {
    int fd;
    int16_t effect_ids[EFFECT_COUNT];
};

static struct haptic_dev g_devs[MAX_DEVICES];
static int g_dev_count = 0;
static int g_strength_pct = 70; /* 0..100 */

static bool test_bit(const unsigned long *bits, unsigned int bit) {
    return (bits[bit / (8 * sizeof(unsigned long))] >> (bit % (8 * sizeof(unsigned long)))) & 1UL;
}

static uint16_t scaled_magnitude(uint16_t base, int pct) {
    if (pct <= 0) return 0;
    if (pct > 100) pct = 100;
    /* Scale around 70% = nominal base_strength, clamping to 0xffff. */
    uint32_t v = ((uint32_t)base * (uint32_t)pct) / 70U;
    if (v < 0x1800) v = 0x1800;
    if (v > 0xffff) v = 0xffff;
    return (uint16_t)v;
}

static void upload_effects_for_dev(struct haptic_dev *dev) {
    for (int i = 0; i < EFFECT_COUNT; ++i) {
        struct ff_effect eff;
        memset(&eff, 0, sizeof(eff));
        eff.type = FF_RUMBLE;
        eff.id = dev->effect_ids[i];
        eff.replay.length = BASE_SPECS[i].duration_ms;
        eff.replay.delay = 0;
        uint16_t mag = scaled_magnitude(BASE_SPECS[i].base_strength, g_strength_pct);
        eff.u.rumble.strong_magnitude = mag;
        eff.u.rumble.weak_magnitude = mag;
        if (ioctl(dev->fd, EVIOCSFF, &eff) == 0) {
            dev->effect_ids[i] = eff.id;
        }
    }
}

static void close_devices(void) {
    for (int i = 0; i < g_dev_count; ++i) {
        for (int e = 0; e < EFFECT_COUNT; ++e) {
            if (g_devs[i].effect_ids[e] >= 0) {
                ioctl(g_devs[i].fd, EVIOCRMFF, (int)g_devs[i].effect_ids[e]);
                g_devs[i].effect_ids[e] = -1;
            }
        }
        if (g_devs[i].fd >= 0) {
            close(g_devs[i].fd);
            g_devs[i].fd = -1;
        }
    }
    g_dev_count = 0;
}

static void discover_devices(void) {
    close_devices();
    DIR *dir = opendir("/dev/input");
    if (!dir) return;

    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL && g_dev_count < MAX_DEVICES) {
        if (strncmp(ent->d_name, "event", 5) != 0) continue;

        char path[300];
        snprintf(path, sizeof(path), "/dev/input/%s", ent->d_name);
        int fd = open(path, O_RDWR | O_CLOEXEC);
        if (fd < 0) continue;

        char name[128] = {0};
        if (ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name) < 0) {
            close(fd);
            continue;
        }

        unsigned long ff_bits[(FF_MAX + 8 * sizeof(unsigned long)) / (8 * sizeof(unsigned long))];
        memset(ff_bits, 0, sizeof(ff_bits));
        bool has_rumble = ioctl(fd, EVIOCGBIT(EV_FF, sizeof(ff_bits)), ff_bits) >= 0 &&
                          test_bit(ff_bits, FF_RUMBLE);

        bool is_haptic = strcasestr(name, "haptic") != NULL ||
                         strcasestr(name, "vibrat") != NULL ||
                         strcasestr(name, "aw86") != NULL;

        if (!has_rumble || !is_haptic) {
            close(fd);
            continue;
        }

        struct haptic_dev *dev = &g_devs[g_dev_count++];
        dev->fd = fd;
        for (int e = 0; e < EFFECT_COUNT; ++e) dev->effect_ids[e] = -1;
        upload_effects_for_dev(dev);
    }
    closedir(dir);
}

static void play_effect(enum effect_kind kind) {
    if (g_strength_pct <= 0) return;
    if (g_dev_count == 0) discover_devices();
    if (g_dev_count == 0) return;

    bool failed = false;
    for (int i = 0; i < g_dev_count; ++i) {
        if (g_devs[i].fd < 0 || g_devs[i].effect_ids[kind] < 0) continue;
        struct input_event ev;
        memset(&ev, 0, sizeof(ev));
        ev.type = EV_FF;
        ev.code = (uint16_t)g_devs[i].effect_ids[kind];
        ev.value = 1;
        if (write(g_devs[i].fd, &ev, sizeof(ev)) < 0) {
            failed = true;
        }
    }
    if (failed) {
        discover_devices();
    }
}

int main(void) {
    discover_devices();

    char line[128];
    while (fgets(line, sizeof(line), stdin) != NULL) {
        size_t len = strlen(line);
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r'))
            line[--len] = '\0';
        if (len == 0) continue;

        if (strcmp(line, "key") == 0) {
            play_effect(EFF_KEY);
        } else if (strcmp(line, "mod") == 0) {
            play_effect(EFF_MOD);
        } else if (strcmp(line, "tick") == 0) {
            play_effect(EFF_TICK);
        } else if (strcmp(line, "heavy") == 0) {
            play_effect(EFF_HEAVY);
        } else if (strncmp(line, "strength ", 9) == 0) {
            int pct = atoi(line + 9);
            if (pct < 0) pct = 0;
            if (pct > 100) pct = 100;
            if (pct != g_strength_pct) {
                g_strength_pct = pct;
                for (int i = 0; i < g_dev_count; ++i) {
                    upload_effects_for_dev(&g_devs[i]);
                }
            }
        } else if (strcmp(line, "rescan") == 0) {
            discover_devices();
        } else if (strcmp(line, "quit") == 0) {
            break;
        }
    }

    close_devices();
    return 0;
}
