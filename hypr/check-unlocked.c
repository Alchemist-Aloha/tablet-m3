#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#include <wayland-client.h>
#include "hyprland-lock-notify-v1-client-protocol.h"

struct session {
    struct hyprland_lock_notifier_v1 *manager;
    bool locked;
};

static void on_locked(void *data, struct hyprland_lock_notification_v1 *notification)
{
    ((struct session *)data)->locked = true;
}

static void on_unlocked(void *data, struct hyprland_lock_notification_v1 *notification)
{
    ((struct session *)data)->locked = false;
}

static const struct hyprland_lock_notification_v1_listener lock_events = {
    .locked = on_locked,
    .unlocked = on_unlocked,
};

static void on_global(void *data, struct wl_registry *registry, uint32_t name,
                      const char *interface, uint32_t version)
{
    struct session *session = data;
    if (!strcmp(interface, hyprland_lock_notifier_v1_interface.name))
        session->manager = wl_registry_bind(registry, name, &hyprland_lock_notifier_v1_interface, 1);
}

static void on_global_remove(void *data, struct wl_registry *registry, uint32_t name) {}

static const struct wl_registry_listener registry_events = {
    .global = on_global,
    .global_remove = on_global_remove,
};

int main(void)
{
    struct session session = {0};
    struct wl_display *display = wl_display_connect(NULL);
    if (!display) return 2;
    struct wl_registry *registry = wl_display_get_registry(display);
    if (!registry) return 2;
    wl_registry_add_listener(registry, &registry_events, &session);
    if (wl_display_roundtrip(display) < 0 || !session.manager) return 2;

    struct hyprland_lock_notification_v1 *notification =
        hyprland_lock_notifier_v1_get_lock_notification(session.manager);
    if (!notification) return 2;
    hyprland_lock_notification_v1_add_listener(notification, &lock_events, &session);
    if (wl_display_roundtrip(display) < 0) return 2;

    hyprland_lock_notification_v1_destroy(notification);
    hyprland_lock_notifier_v1_destroy(session.manager);
    wl_registry_destroy(registry);
    wl_display_disconnect(display);
    return session.locked ? 1 : 0;
}
