#include <cstdint>
#include <cstdlib>
#include <memory>
#include <string>
#include <utility>
#include <vector>
#include <unistd.h>

#include <gio/gio.h>
#include <fcitx-utils/capabilityflags.h>
#include <fcitx-utils/event.h>
#include <fcitx-utils/handlertable.h>
#include <fcitx-utils/misc.h>
#include <fcitx/addonfactory.h>
#include <fcitx/addoninstance.h>
#include <fcitx/addonmanager.h>
#include <fcitx/event.h>
#include <fcitx/inputcontext.h>
#include <fcitx/instance.h>

namespace {
std::string env(const char *key, std::string fallback = {}) {
    if (const char *value = std::getenv(key); value && *value) return value;
    return fallback;
}

class FocusBridge final : public fcitx::AddonInstance {
public:
    explicit FocusBridge(fcitx::AddonManager *manager)
        : instance(manager->instance()),
          marker(env("XDG_RUNTIME_DIR") + "/tablet-m3/active"),
          qs(env("XDG_CONFIG_HOME", env("HOME") + "/.config") + "/quickshell/tablet-m3/bin/qs") {
        debounce = manager->eventLoop()->addTimeEvent(CLOCK_MONOTONIC, 0, 0,
            [this](fcitx::EventSourceTime *, uint64_t) { update(); return true; });
        debounce->setEnabled(false);

        for (auto event : {fcitx::EventType::InputContextFocusIn,
                           fcitx::EventType::InputContextFocusOut,
                           fcitx::EventType::InputContextCapabilityChanged,
                           fcitx::EventType::InputContextInvokeAction,
                           fcitx::EventType::InputContextReset}) {
            watchers.emplace_back(instance->watchEvent(event, fcitx::EventWatcherPhase::PostInputMethod,
                [this, event](fcitx::Event &) {
                    if (event == fcitx::EventType::InputContextFocusIn ||
                        event == fcitx::EventType::InputContextInvokeAction) {
                        entered = true;
                    } else if (event == fcitx::EventType::InputContextReset) {
                        resetSeen = true;
                    }
                    debounce->setTime(fcitx::now(CLOCK_MONOTONIC) + 110000);
                    debounce->setOneShot();
                }));
        }
    }

private:
    void update() {
        const bool refocused = std::exchange(entered, false);
        const bool wasReset = std::exchange(resetSeen, false);
        if (access(marker.c_str(), F_OK) != 0) {
            last = false;
            return;
        }
        auto *context = instance->lastFocusedInputContext();
        bool typing = context && context->hasFocus() &&
                      !context->capabilityFlags().test(fcitx::CapabilityFlag::Disable);
        const uint64_t nowUs = fcitx::now(CLOCK_MONOTONIC);

        bool shouldEmit = (typing != last);
        if (typing && refocused) {
            shouldEmit = true;
        } else if (typing && wasReset && (nowUs - lastEmitUs >= 450000)) {
            /* Tapping an already-focused text field often sends Reset without FocusIn. */
            shouldEmit = true;
        }
        if (!shouldEmit) return;

        last = typing;
        lastEmitUs = nowUs;
        const char *argv[] = {qs.c_str(), "ipc", "-c", "tablet-m3", "call", "osk", "focus",
                              typing ? "true" : "false", nullptr};
        auto flags = static_cast<GSubprocessFlags>(G_SUBPROCESS_FLAGS_STDOUT_SILENCE |
                                                   G_SUBPROCESS_FLAGS_STDERR_SILENCE);
        auto *child = g_subprocess_newv(argv, flags, nullptr);
        if (child) g_object_unref(child);
    }

    fcitx::Instance *instance;
    std::string marker;
    std::string qs;
    bool last = false;
    bool entered = false;
    bool resetSeen = false;
    uint64_t lastEmitUs = 0;
    std::unique_ptr<fcitx::EventSourceTime> debounce;
    std::vector<std::unique_ptr<fcitx::HandlerTableEntry<fcitx::EventHandler>>> watchers;
};

class FocusFactory final : public fcitx::AddonFactory {
public:
    fcitx::AddonInstance *create(fcitx::AddonManager *manager) override { return new FocusBridge(manager); }
};
}

FCITX_ADDON_FACTORY_V2(tabletm3focus, FocusFactory);
