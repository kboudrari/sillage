#pragma once
#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <CoreAudio/CoreAudioTypes.h>

// One capture callback writes; one independent device callback reads.
// Only the owner of an index updates it. No allocations or locks in either callback.
class StereoPipe {
    struct Frame { float left, right; };
    static constexpr uint64_t capacity = 65536;
    std::array<Frame, capacity> ring{};
    std::atomic<uint64_t> written{0}, consumed{0};
    double position = 0, ratio = 1, correction = 0;
    uint64_t target = 1024;
    bool primed = false;
    static_assert(std::atomic<float>::is_always_lock_free);
    std::atomic<float> targetGain{1.0f};
    float currentGain = 1.0f, gainStep = 1.0f;

public:
    void configure(double sourceRate, double sinkRate, uint32_t inputBlock, uint32_t outputBlock, float initialGain = 1.0f) {
        setGain(initialGain);
        currentGain = targetGain.load(std::memory_order_relaxed);
        gainStep = static_cast<float>(1.0 / std::max(1.0, sinkRate * 0.005));
        ratio = sourceRate / sinkRate;
        target = std::clamp<uint64_t>(std::max<double>({sourceRate * 0.025, 2.0 * inputBlock,
                                                        2.0 * outputBlock * ratio}), 64, capacity / 3);
    }

    void setGain(float gain) {
        targetGain.store(std::clamp(gain, 0.0f, 1.0f), std::memory_order_relaxed);
    }

    void capture(const AudioBufferList *input) {
        if (!input || !input->mNumberBuffers) return;
        const auto &a = input->mBuffers[0];
        const bool split = a.mNumberChannels == 1 && input->mNumberBuffers > 1;
        const auto &b = split ? input->mBuffers[1] : a;
        if (!a.mData || !b.mData || !a.mNumberChannels || !b.mNumberChannels) return;
        const auto *left = static_cast<const float *>(a.mData);
        const auto *right = static_cast<const float *>(b.mData) + (!split && a.mNumberChannels > 1);
        uint64_t frames = std::min(a.mDataByteSize / sizeof(float) / a.mNumberChannels,
                                   b.mDataByteSize / sizeof(float) / b.mNumberChannels);
        const auto begin = written.load(std::memory_order_relaxed);
        const auto room = capacity - (begin - consumed.load(std::memory_order_acquire));
        frames = std::min(frames, room);
        for (uint64_t n = 0; n < frames; ++n)
            ring[(begin + n) % capacity] = {left[n * a.mNumberChannels], right[n * b.mNumberChannels]};
        written.store(begin + frames, std::memory_order_release);
    }

    void render(float *output, uint32_t frames, uint32_t channels) {
        std::fill_n(output, size_t(frames) * channels, 0.0f);
        const auto end = written.load(std::memory_order_acquire);
        double available = end - position;
        if (!primed && available < target) return;
        // Skip stale samples after a stalled output device.
        if (available > 3 * target) {
            position = end - target;
            available = target;
        }
        primed = true;
        // Gently track independent device clocks around the nominal rate ratio.
        const double error = (available - target) / target;
        correction += 0.02 * (std::clamp(error * 0.003, -0.005, 0.005) - correction);
        const float gain = targetGain.load(std::memory_order_relaxed);
        const double step = ratio * (1 + correction);
        for (uint32_t n = 0; n < frames; ++n) {
            const auto i = static_cast<uint64_t>(position);
            if (i + 1 >= end) { primed = false; break; }
            const float t = static_cast<float>(position - i);
            const auto &a = ring[i % capacity], &b = ring[(i + 1) % capacity];
            const float l = a.left + (b.left - a.left) * t;
            const float r = a.right + (b.right - a.right) * t;
            // Slew over at most five milliseconds to avoid clicks when the slider moves.
            if (currentGain < gain) currentGain = std::min(gain, currentGain + gainStep);
            else if (currentGain > gain) currentGain = std::max(gain, currentGain - gainStep);
            output[n * channels] = currentGain * (channels == 1 ? (l + r) * 0.5f : l);
            if (channels > 1) output[n * channels + 1] = currentGain * r;
            position = std::min<double>(end, position + step);
        }
        consumed.store(static_cast<uint64_t>(position), std::memory_order_release);
    }
};
