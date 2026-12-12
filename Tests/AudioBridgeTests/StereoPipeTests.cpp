#include "../../Sources/AudioBridge/StereoPipe.hpp"
#include <cassert>
#include <vector>
#include <iostream>

struct StereoBuffers {
    UInt32 count = 2;
    AudioBuffer channels[2];
};

int main() {
    // Feed simultaneous, unrelated signals at different rates to two routes.
    StereoPipe music, browser;
    music.configure(44100, 48000, 441, 480);
    browser.configure(48000, 44100, 480, 441);
    std::vector<float> song(441 * 2), left(480, 0.75f), right(480, -0.25f);
    for (int n = 0; n < 441; ++n) { song[2*n] = 0.1f; song[2*n+1] = 0.3f; }
    AudioBufferList packed{1, {{2, UInt32(song.size() * sizeof(float)), song.data()}}};
    StereoBuffers split{2, {{1, 480 * sizeof(float), left.data()}, {1, 480 * sizeof(float), right.data()}}};
    std::vector<float> stereo(480 * 2), mono(441);
    for (int block = 0; block < 1000; ++block) {
        music.capture(&packed);
        browser.capture(reinterpret_cast<AudioBufferList *>(&split));
        music.render(stereo.data(), 480, 2);
        browser.render(mono.data(), 441, 1);
        if (block > 4) {
            for (size_t n = 0; n < stereo.size(); n += 2) {
                assert(stereo[n] == 0.1f && stereo[n+1] == 0.3f);
            }
            for (auto sample : mono) assert(sample == 0.25f);
        }
    }
    for (int block = 0; block < 20; ++block) music.render(stereo.data(), 480, 2);
    for (auto sample : stereo) assert(sample == 0);
    for (int block = 0; block < 200; ++block) music.capture(&packed);
    music.render(stereo.data(), 480, 2);
    assert(stereo[0] == 0.1f && stereo[1] == 0.3f);

    // Check pitch/time conversion using a real waveform over many ring wraps.
    StereoPipe resampler;
    resampler.configure(44100, 48000, 441, 480);
    int crossings = 0;
    float previous = 0;
    for (int block = 0; block < 102; ++block) {
        for (int n = 0; n < 441; ++n)
            song[2*n] = song[2*n+1] = std::sin((block * 441 + n) * (2 * M_PI * 440 / 44100));
        resampler.capture(&packed);
        resampler.render(stereo.data(), 480, 2);
        if (block >= 2) for (int n = 0; n < 480; ++n) {
            if (previous <= 0 && stereo[2*n] > 0) ++crossings;
            previous = stereo[2*n];
        }
    }
    assert(std::abs(crossings - 440) <= 1);
    std::cout << "OK: isolation, stereo/mono, 44.1/48 kHz, pitch, underrun, overflow and wraparound.\n";
}
