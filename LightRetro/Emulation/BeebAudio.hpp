#pragma once
#include "FrameAudio.hpp"
#include <array>
#include <algorithm>

// b2 submits 5,000 stereo frames every 20 ms. Feed the iOS mixer 50 kHz
// instead of asking it to open a 250 kHz source. Three cascaded five-sample
// running averages attenuate aliases before decimation. Retain the phase
// across batch boundaries, including the single-sample callback.
class BeebAudio {
    static constexpr int factor = 5;
    struct Average {
        int buffer[factor]{};
        int sum = 0;
        int add(int sample, unsigned slot) {
            sum += sample - buffer[slot];
            buffer[slot] = sample;
            return sum;
        }
    };
    Average filter[2][3]{};
    unsigned slot = 0;
public:
    void push(AudioRing& ring, const int16_t* samples, size_t frames) {
        std::array<int16_t, 512> output;
        size_t used = 0;
        for (size_t i = 0; i < frames; ++i) {
            for (unsigned channel = 0; channel < 2; ++channel) {
                int value = *samples++;
                for (auto& stage : filter[channel]) value = stage.add(value, slot);
                if (slot == factor - 1) output[used++] = int16_t(value / (factor * factor * factor));
            }
            slot = (slot + 1) % factor;
            if (used == output.size()) {
                ring.push(output.data(), used / 2);
                used = 0;
            }
        }
        if (used) ring.push(output.data(), used / 2);
    }
};
