#pragma once
#include "libretro.h"
#include <algorithm>
#include <array>
#include <cstdint>
#include <utility>

// All events and core callbacks occur on the emulation thread. PUAE and VICE
// read callback state during retro_run, while their hotkeys use input_state.
// Keep both paths in sync, even for taps shorter than a display refresh.
class ComputerInput {
    struct Button {
        bool held = false;
        unsigned minimumFrames = 0;
        bool active() const { return held || minimumFrames; }
        void set(bool down) {
            if (down && !held) minimumFrames = 2;
            held = down;
        }
        void tick() { if (minimumFrames) --minimumFrames; }
    };
    std::array<Button, RETROK_LAST> keys{};
    std::array<Button, 2> mouse{};
    int16_t dx = 0, dy = 0;

    static int16_t accumulate(int16_t current, int64_t delta) {
        return int16_t(std::clamp<int64_t>(delta, INT16_MIN - current, INT16_MAX - current) + current);
    }
    uint16_t modifiers() const {
        uint16_t mask = 0;
        if (key(RETROK_LSHIFT) || key(RETROK_RSHIFT)) mask |= RETROKMOD_SHIFT;
        if (key(RETROK_LCTRL) || key(RETROK_RCTRL)) mask |= RETROKMOD_CTRL;
        if (key(RETROK_LALT) || key(RETROK_RALT)) mask |= RETROKMOD_ALT;
        if (key(RETROK_LMETA) || key(RETROK_RMETA)) mask |= RETROKMOD_META;
        return mask;
    }
    void emit(unsigned code, bool down) const {
        if (!callback) return;
        const uint16_t mods = modifiers();
        uint32_t character = down && code >= 32 && code < 127 ? code : 0;
        if ((mods & RETROKMOD_SHIFT) && character >= 'a' && character <= 'z')
            character -= 'a' - 'A';
        callback(down, code, character, mods);
    }
public:
    retro_keyboard_event_t callback = nullptr;
    bool key(unsigned id) const { return id < keys.size() && keys[id].active(); }
    void setKey(int64_t id, bool down) {
        // Older cores have smaller keyboard arrays. No media/browser keys.
        if (id <= RETROK_UNKNOWN || id > RETROK_OEM_102) return;
        auto& state = keys[id];
        const bool wasDown = state.active();
        state.set(down);
        if (wasDown != state.active()) emit(unsigned(id), state.active());
    }
    void move(int64_t x, int64_t y) {
        dx = accumulate(dx, x);
        dy = accumulate(dy, y);
    }
    void setMouseButton(int64_t id, bool down) {
        if (id >= 0 && id < 2) mouse[id].set(down);
    }
    int16_t mouseState(unsigned id) const {
        switch (id) {
            case RETRO_DEVICE_ID_MOUSE_X: return dx;
            case RETRO_DEVICE_ID_MOUSE_Y: return dy;
            case RETRO_DEVICE_ID_MOUSE_LEFT: return mouse[0].active();
            case RETRO_DEVICE_ID_MOUSE_RIGHT: return mouse[1].active();
            default: return 0;
        }
    }
    void finishFrame() {
        for (unsigned i = 0; i < keys.size(); ++i) {
            auto& state = keys[i];
            if (!state.minimumFrames) continue;
            state.tick();
            if (!state.active()) emit(i, false);
        }
        for (auto& state : mouse) state.tick();
        dx = dy = 0;
    }
    void clear() {
        for (unsigned i = 0; i < keys.size(); ++i) {
            if (!keys[i].active()) continue;
            keys[i] = {};
            emit(i, false);
        }
        mouse = {};
        dx = dy = 0;
    }

    // b2 reads the ADC joystick as well as its configurable keyboard bindings.
    static int16_t bbcAxis(unsigned axis, int16_t analogue, uint16_t buttons) {
        if (analogue || axis > 1) return analogue;
        const auto negative = axis ? RETRO_DEVICE_ID_JOYPAD_UP : RETRO_DEVICE_ID_JOYPAD_LEFT;
        const auto positive = axis ? RETRO_DEVICE_ID_JOYPAD_DOWN : RETRO_DEVICE_ID_JOYPAD_RIGHT;
        return int16_t(32767 * (int((buttons >> positive) & 1) - int((buttons >> negative) & 1)));
    }
};
