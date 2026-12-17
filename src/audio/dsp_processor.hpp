#pragma once

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstddef>
#include <cstdio>
#include <fftw3.h>
#include <sstream>
#include <string>
#include <vector>

namespace aura {

// Lock-free single-producer single-consumer ring buffer for real-time audio capture.
class AudioRingBuffer {
public:
    explicit AudioRingBuffer(size_t capacity_pow2 = 32768)
        : capacity_(next_pow2(capacity_pow2)),
          mask_(capacity_ - 1),
          buffer_(capacity_, 0.0f) {}

    void push(const float* samples, size_t count) noexcept {
        size_t w = write_idx_.load(std::memory_order_relaxed);
        for (size_t i = 0; i < count; ++i) {
            buffer_[(w + i) & mask_] = samples[i];
        }
        write_idx_.store(w + count, std::memory_order_release);
    }

    // Copies the most recent `count` samples into `out`.
    // Returns false if fewer than `count` samples have ever been written.
    bool read_latest(float* out, size_t count) const noexcept {
        size_t w = write_idx_.load(std::memory_order_acquire);
        if (w == 0 || count > capacity_) {
            std::fill(out, out + count, 0.0f);
            return false;
        }
        size_t start = (w >= count) ? (w - count) : 0;
        size_t zero_pad = (w < count) ? (count - w) : 0;
        if (zero_pad > 0) {
            std::fill(out, out + zero_pad, 0.0f);
        }
        size_t available = count - zero_pad;
        for (size_t i = 0; i < available; ++i) {
            out[zero_pad + i] = buffer_[(start + i) & mask_];
        }
        return true;
    }

    size_t write_count() const noexcept {
        return write_idx_.load(std::memory_order_acquire);
    }

private:
    static size_t next_pow2(size_t v) noexcept {
        size_t p = 1;
        while (p < v) p <<= 1;
        return p;
    }

    size_t capacity_;
    size_t mask_;
    std::vector<float> buffer_;
    std::atomic<size_t> write_idx_{0};
};

struct DspConfig {
    int sample_rate = 48000;
    int fft_size = 2048;
    int num_bars = 32;
    int wave_points = 64;
    float sensitivity = 1.25f;
    float smoothing = 0.68f;
    int fps = 45;
};

struct DspFrame {
    bool connected = false;
    bool active = false;
    float rms = 0.0f;
    float peak = 0.0f;
    float beat = 0.0f;
    float bass = 0.0f;
    float mid = 0.0f;
    float high = 0.0f;
    std::vector<float> bars;
    std::vector<float> peaks;
    std::vector<float> wave;
};

class DspProcessor {
public:
    explicit DspProcessor(const DspConfig& cfg = DspConfig{}) {
        configure(cfg);
    }

    ~DspProcessor() {
        destroy_fft();
    }

    DspProcessor(const DspProcessor&) = delete;
    DspProcessor& operator=(const DspProcessor&) = delete;

    void configure(const DspConfig& cfg) {
        DspConfig clamped = cfg;
        clamped.sample_rate = std::clamp(clamped.sample_rate, 8000, 384000);
        clamped.fft_size = std::clamp(clamped.fft_size, 512, 8192);
        clamped.num_bars = std::clamp(clamped.num_bars, 8, 96);
        clamped.wave_points = std::clamp(clamped.wave_points, 16, 256);
        clamped.sensitivity = std::clamp(clamped.sensitivity, 0.1f, 6.0f);
        clamped.smoothing = std::clamp(clamped.smoothing, 0.0f, 0.96f);
        clamped.fps = std::clamp(clamped.fps, 10, 120);

        bool need_fft_rebuild = (clamped.fft_size != cfg_.fft_size) || (fft_plan_ == nullptr);
        bool need_bands_rebuild = need_fft_rebuild ||
                                  (clamped.num_bars != cfg_.num_bars) ||
                                  (clamped.sample_rate != cfg_.sample_rate);
        cfg_ = clamped;

        if (need_fft_rebuild) {
            rebuild_fft();
        }
        if (need_bands_rebuild) {
            rebuild_bands();
        }
        if (static_cast<int>(smoothed_bars_.size()) != cfg_.num_bars) {
            smoothed_bars_.assign(cfg_.num_bars, 0.0f);
            peak_bars_.assign(cfg_.num_bars, 0.0f);
            peak_hold_timers_.assign(cfg_.num_bars, 0);
        }
    }

    const DspConfig& config() const noexcept { return cfg_; }

    DspFrame process(const float* samples, size_t count, bool connected) {
        DspFrame frame;
        frame.connected = connected;
        frame.bars.assign(cfg_.num_bars, 0.0f);
        frame.peaks.assign(cfg_.num_bars, 0.0f);
        frame.wave.assign(cfg_.wave_points, 0.0f);

        const int N = cfg_.fft_size;
        if (!samples || count == 0 || !fft_plan_) {
            decay_idle(frame);
            return frame;
        }

        // Compute RMS and peak of incoming window, and apply Hann window into FFT buffer.
        double sum_sq = 0.0;
        float max_abs = 0.0f;
        const size_t use_count = std::min(count, static_cast<size_t>(N));
        const size_t offset = static_cast<size_t>(N) - use_count;

        for (size_t i = 0; i < offset; ++i) {
            fft_in_[i] = 0.0f;
        }
        for (size_t i = 0; i < use_count; ++i) {
            float s = std::clamp(samples[i], -1.0f, 1.0f);
            float abs_s = std::fabs(s);
            if (abs_s > max_abs) max_abs = abs_s;
            sum_sq += static_cast<double>(s) * static_cast<double>(s);
            fft_in_[offset + i] = s * window_[offset + i];
        }

        float rms = static_cast<float>(std::sqrt(sum_sq / static_cast<double>(use_count)));
        frame.rms = std::clamp(rms * cfg_.sensitivity * 1.8f, 0.0f, 1.0f);
        frame.peak = std::clamp(max_abs * cfg_.sensitivity, 0.0f, 1.0f);

        // Downsample recent samples to waveform points (preserve sign, peak-pick per bucket).
        const size_t wave_window = std::min(use_count, static_cast<size_t>(1024));
        const size_t wave_start = use_count - wave_window;
        const double step = static_cast<double>(wave_window) / static_cast<double>(cfg_.wave_points);
        for (int w = 0; w < cfg_.wave_points; ++w) {
            size_t b0 = wave_start + static_cast<size_t>(w * step);
            size_t b1 = wave_start + static_cast<size_t>((w + 1) * step);
            if (b1 <= b0) b1 = std::min(use_count, b0 + 1);
            float best = 0.0f;
            for (size_t idx = b0; idx < b1 && idx < use_count; ++idx) {
                if (std::fabs(samples[idx]) > std::fabs(best)) {
                    best = samples[idx];
                }
            }
            frame.wave[w] = std::clamp(best * cfg_.sensitivity, -1.0f, 1.0f);
        }

        // Silence threshold check to save cycles & report clean idle state.
        if (max_abs < 1e-5f) {
            decay_idle(frame);
            return frame;
        }

        frame.active = true;

        fftwf_execute(fft_plan_);

        const int num_bins = N / 2;
        const float norm = 2.0f / (static_cast<float>(N) * 0.5f); // Compensate Hann window coherent gain

        float flux = 0.0f;
        float bass_acc = 0.0f;
        float mid_acc = 0.0f;
        float high_acc = 0.0f;
        int bass_cnt = 0, mid_cnt = 0, high_cnt = 0;

        for (int b = 0; b < cfg_.num_bars; ++b) {
            const auto& band = bands_[b];
            float mag_max = 0.0f;
            double mag_sum = 0.0;
            int cnt = 0;
            for (int k = band.bin_start; k <= band.bin_end && k < num_bins; ++k) {
                float re = fft_out_[k][0];
                float im = fft_out_[k][1];
                float mag = std::sqrt(re * re + im * im) * norm;
                if (mag > mag_max) mag_max = mag;
                mag_sum += mag;
                ++cnt;
            }
            float raw = (cnt > 0) ? (0.65f * mag_max + 0.35f * static_cast<float>(mag_sum / cnt)) : 0.0f;
            // Apply frequency weighting + logarithmic perceptual scaling.
            float weighted = raw * band.weight * cfg_.sensitivity * 2.4f;
            float scaled = std::log1p(weighted * 8.0f) / std::log1p(8.0f);
            scaled = std::clamp(scaled, 0.0f, 1.0f);

            // Asymmetric attack/release smoothing for snappy response and smooth decay.
            float prev = smoothed_bars_[b];
            float smoothed = 0.0f;
            if (scaled > prev) {
                float attack = 1.0f - (cfg_.smoothing * 0.45f);
                smoothed = prev + attack * (scaled - prev);
            } else {
                float release = 1.0f - cfg_.smoothing;
                smoothed = prev + release * (scaled - prev);
            }
            if (smoothed < 0.002f) smoothed = 0.0f;
            smoothed_bars_[b] = smoothed;
            frame.bars[b] = smoothed;

            // Peak-hold indicator with short hang then gravity drop.
            if (smoothed >= peak_bars_[b]) {
                peak_bars_[b] = smoothed;
                peak_hold_timers_[b] = std::max(4, cfg_.fps / 6);
            } else if (peak_hold_timers_[b] > 0) {
                --peak_hold_timers_[b];
            } else {
                peak_bars_[b] = std::max(0.0f, peak_bars_[b] - (0.9f / static_cast<float>(cfg_.fps)));
            }
            frame.peaks[b] = peak_bars_[b];

            // Spectral flux for beat detection (focused on lower half of spectrum).
            if (b < cfg_.num_bars / 2) {
                float diff = scaled - prev_raw_bars_[b];
                if (diff > 0.0f) flux += diff;
            }
            prev_raw_bars_[b] = scaled;

            float frac = static_cast<float>(b) / static_cast<float>(std::max(1, cfg_.num_bars - 1));
            if (frac < 0.25f) {
                bass_acc += smoothed;
                ++bass_cnt;
            } else if (frac < 0.65f) {
                mid_acc += smoothed;
                ++mid_cnt;
            } else {
                high_acc += smoothed;
                ++high_cnt;
            }
        }

        frame.bass = bass_cnt > 0 ? bass_acc / bass_cnt : 0.0f;
        frame.mid = mid_cnt > 0 ? mid_acc / mid_cnt : 0.0f;
        frame.high = high_cnt > 0 ? high_acc / high_cnt : 0.0f;

        // Adaptive spectral flux beat detector.
        flux_avg_ = flux_avg_ * 0.88f + flux * 0.12f;
        float beat_val = 0.0f;
        if (flux > flux_avg_ * 1.45f && flux > 0.35f) {
            beat_val = std::clamp((flux - flux_avg_) * 1.2f, 0.2f, 1.0f);
        }
        beat_decay_ = std::max(beat_val, beat_decay_ * 0.78f);
        if (beat_decay_ < 0.02f) beat_decay_ = 0.0f;
        frame.beat = beat_decay_;

        return frame;
    }

    static std::string to_json(const DspFrame& frame) {
        std::ostringstream os;
        os.setf(std::ios::fixed);
        os.precision(3);
        os << "{\"connected\":" << (frame.connected ? "true" : "false")
           << ",\"active\":" << (frame.active ? "true" : "false")
           << ",\"rms\":" << frame.rms
           << ",\"peak\":" << frame.peak
           << ",\"beat\":" << frame.beat
           << ",\"bass\":" << frame.bass
           << ",\"mid\":" << frame.mid
           << ",\"high\":" << frame.high
           << ",\"bars\":[";
        for (size_t i = 0; i < frame.bars.size(); ++i) {
            if (i > 0) os << ',';
            os << frame.bars[i];
        }
        os << "],\"peaks\":[";
        for (size_t i = 0; i < frame.peaks.size(); ++i) {
            if (i > 0) os << ',';
            os << frame.peaks[i];
        }
        os << "],\"wave\":[";
        for (size_t i = 0; i < frame.wave.size(); ++i) {
            if (i > 0) os << ',';
            os << frame.wave[i];
        }
        os << "]}";
        return os.str();
    }

private:
    struct BandRange {
        int bin_start;
        int bin_end;
        float weight;
    };

    void destroy_fft() {
        if (fft_plan_) {
            fftwf_destroy_plan(fft_plan_);
            fft_plan_ = nullptr;
        }
        if (fft_in_) {
            fftwf_free(fft_in_);
            fft_in_ = nullptr;
        }
        if (fft_out_) {
            fftwf_free(fft_out_);
            fft_out_ = nullptr;
        }
    }

    void rebuild_fft() {
        destroy_fft();
        const int N = cfg_.fft_size;
        fft_in_ = fftwf_alloc_real(N);
        fft_out_ = fftwf_alloc_complex(N / 2 + 1);
        fft_plan_ = fftwf_plan_dft_r2c_1d(N, fft_in_, fft_out_, FFTW_ESTIMATE);

        window_.resize(N);
        constexpr double kTwoPi = 6.28318530717958647692;
        for (int i = 0; i < N; ++i) {
            window_[i] = static_cast<float>(0.5 * (1.0 - std::cos(kTwoPi * i / (N - 1))));
        }
    }

    void rebuild_bands() {
        bands_.clear();
        prev_raw_bars_.assign(cfg_.num_bars, 0.0f);

        const float f_min = 38.0f;
        const float f_max = std::min(16500.0f, static_cast<float>(cfg_.sample_rate) * 0.45f);
        const float bin_hz = static_cast<float>(cfg_.sample_rate) / static_cast<float>(cfg_.fft_size);
        const int max_bin = cfg_.fft_size / 2 - 1;

        for (int b = 0; b < cfg_.num_bars; ++b) {
            float t0 = static_cast<float>(b) / static_cast<float>(cfg_.num_bars);
            float t1 = static_cast<float>(b + 1) / static_cast<float>(cfg_.num_bars);
            float freq0 = f_min * std::pow(f_max / f_min, t0);
            float freq1 = f_min * std::pow(f_max / f_min, t1);
            float center = std::sqrt(freq0 * freq1);

            int k0 = std::clamp(static_cast<int>(std::floor(freq0 / bin_hz)), 1, max_bin);
            int k1 = std::clamp(static_cast<int>(std::ceil(freq1 / bin_hz)), k0, max_bin);

            // Mild pink-noise tilt compensation so treble stays expressive without muddying bass.
            float tilt = std::pow(center / 250.0f, 0.38f);
            tilt = std::clamp(tilt, 0.72f, 2.8f);
            bands_.push_back(BandRange{k0, k1, tilt});
        }
    }

    void decay_idle(DspFrame& frame) {
        bool any_left = false;
        float release = 1.0f - std::max(0.55f, cfg_.smoothing);
        for (int b = 0; b < cfg_.num_bars; ++b) {
            smoothed_bars_[b] *= (1.0f - release);
            if (smoothed_bars_[b] < 0.004f) smoothed_bars_[b] = 0.0f;
            else any_left = true;
            peak_bars_[b] = std::max(0.0f, peak_bars_[b] - (1.2f / static_cast<float>(cfg_.fps)));
            if (peak_bars_[b] > 0.004f) any_left = true;
            frame.bars[b] = smoothed_bars_[b];
            frame.peaks[b] = peak_bars_[b];
        }
        beat_decay_ *= 0.75f;
        if (beat_decay_ < 0.01f) beat_decay_ = 0.0f;
        frame.beat = beat_decay_;
        frame.active = any_left;
    }

    DspConfig cfg_{};
    float* fft_in_ = nullptr;
    fftwf_complex* fft_out_ = nullptr;
    fftwf_plan fft_plan_ = nullptr;
    std::vector<float> window_;
    std::vector<BandRange> bands_;
    std::vector<float> smoothed_bars_;
    std::vector<float> peak_bars_;
    std::vector<int> peak_hold_timers_;
    std::vector<float> prev_raw_bars_;
    float flux_avg_ = 0.0f;
    float beat_decay_ = 0.0f;
};

} // namespace aura
