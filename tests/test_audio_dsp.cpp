#include "dsp_processor.hpp"

#include <algorithm>
#include <cassert>
#include <cmath>
#include <iostream>
#include <vector>

namespace {

int max_bar_index(const std::vector<float>& bars) {
    return static_cast<int>(std::distance(bars.begin(), std::max_element(bars.begin(), bars.end())));
}

void test_ring_buffer() {
    aura::AudioRingBuffer rb(16);
    float batch1[10];
    for (int i = 0; i < 10; ++i) batch1[i] = static_cast<float>(i + 1);
    rb.push(batch1, 10);

    float batch2[12];
    for (int i = 0; i < 12; ++i) batch2[i] = static_cast<float>(100 + i);
    rb.push(batch2, 12); // wraps around 16-element buffer

    float out[8]{};
    bool ok = rb.read_latest(out, 8);
    assert(ok);
    for (int i = 0; i < 8; ++i) {
        assert(std::fabs(out[i] - static_cast<float>(104 + i)) < 1e-5f);
    }
    std::cout << "[PASS] AudioRingBuffer wrap-around\n";
}

void test_fft_frequency_mapping() {
    aura::DspConfig cfg;
    cfg.sample_rate = 48000;
    cfg.fft_size = 2048;
    cfg.num_bars = 32;
    cfg.wave_points = 64;
    cfg.sensitivity = 1.2f;
    cfg.smoothing = 0.0f; // instant response for deterministic bin check
    cfg.fps = 60;

    aura::DspProcessor dsp(cfg);
    constexpr double kTwoPi = 6.28318530717958647692;

    std::vector<float> low_tone(2048);
    for (size_t i = 0; i < low_tone.size(); ++i) {
        low_tone[i] = 0.5f * static_cast<float>(std::sin(kTwoPi * 220.0 * i / 48000.0));
    }
    auto f_low = dsp.process(low_tone.data(), low_tone.size(), true);
    assert(f_low.active);
    assert(f_low.rms > 0.1f);
    assert(f_low.bars.size() == 32);
    assert(f_low.wave.size() == 64);
    int peak_low = max_bar_index(f_low.bars);

    std::vector<float> high_tone(2048);
    for (size_t i = 0; i < high_tone.size(); ++i) {
        high_tone[i] = 0.5f * static_cast<float>(std::sin(kTwoPi * 4000.0 * i / 48000.0));
    }
    auto f_high = dsp.process(high_tone.data(), high_tone.size(), true);
    assert(f_high.active);
    int peak_high = max_bar_index(f_high.bars);

    assert(peak_high > peak_low + 8);
    std::cout << "[PASS] FFT frequency mapping (220Hz bar=" << peak_low
              << ", 4000Hz bar=" << peak_high << ")\n";

    std::string json = aura::DspProcessor::to_json(f_high);
    assert(json.find("\"active\":true") != std::string::npos);
    assert(json.find("\"bars\":[") != std::string::npos);
    assert(json.find("\"wave\":[") != std::string::npos);
    std::cout << "[PASS] DSP JSON serialization\n";
}

void test_silence_decay() {
    aura::DspConfig cfg;
    cfg.smoothing = 0.5f;
    cfg.fps = 60;
    aura::DspProcessor dsp(cfg);

    std::vector<float> tone(2048, 0.0f);
    constexpr double kTwoPi = 6.28318530717958647692;
    for (size_t i = 0; i < tone.size(); ++i) {
        tone[i] = 0.6f * static_cast<float>(std::sin(kTwoPi * 440.0 * i / 48000.0));
    }
    auto f1 = dsp.process(tone.data(), tone.size(), true);
    assert(f1.active);

    aura::DspFrame f_idle;
    for (int step = 0; step < 80; ++step) {
        f_idle = dsp.process(nullptr, 0, true);
    }
    assert(!f_idle.active);
    for (float b : f_idle.bars) {
        assert(b < 0.005f);
    }
    std::cout << "[PASS] Silence decay to idle\n";
}

} // namespace

int main() {
    test_ring_buffer();
    test_fft_frequency_mapping();
    test_silence_decay();
    std::cout << "All AURA DSP tests passed.\n";
    return 0;
}
