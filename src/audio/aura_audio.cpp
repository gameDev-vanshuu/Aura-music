#include "dsp_processor.hpp"

#include <pipewire/pipewire.h>
#include <spa/param/audio/format-utils.h>
#include <spa/param/props.h>

#include <atomic>
#include <chrono>
#include <csignal>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <iostream>
#include <mutex>
#include <string>
#include <thread>
#include <unistd.h>
#include <vector>

namespace {

std::atomic<bool> g_running{true};

void handle_signal(int) {
    g_running.store(false, std::memory_order_relaxed);
}

struct PwCaptureState {
    pw_thread_loop* loop = nullptr;
    pw_stream* stream = nullptr;
    spa_audio_info_raw format{};
    std::atomic<int> sample_rate{48000};
    std::atomic<int> channels{2};
    std::atomic<bool> connected{false};
    std::atomic<bool> stream_error{false};
    aura::AudioRingBuffer ring{32768};
    std::string target_node;
    // Scratch buffer preallocated for RT callback (never reallocates in on_process)
    float mono_scratch[8192]{};
};

void on_stream_state_changed(void* userdata, enum pw_stream_state old_state,
                             enum pw_stream_state state, const char* error) {
    (void)old_state;
    auto* st = static_cast<PwCaptureState*>(userdata);
    if (state == PW_STREAM_STATE_STREAMING || state == PW_STREAM_STATE_PAUSED) {
        st->connected.store(true, std::memory_order_release);
        st->stream_error.store(false, std::memory_order_release);
    } else if (state == PW_STREAM_STATE_ERROR) {
        std::fprintf(stderr, "aura-audio: PipeWire stream error: %s\n", error ? error : "unknown");
        st->connected.store(false, std::memory_order_release);
        st->stream_error.store(true, std::memory_order_release);
    } else if (state == PW_STREAM_STATE_UNCONNECTED) {
        st->connected.store(false, std::memory_order_release);
    }
}

void on_stream_param_changed(void* userdata, uint32_t id, const struct spa_pod* param) {
    auto* st = static_cast<PwCaptureState*>(userdata);
    if (!param || id != SPA_PARAM_Format) return;

    spa_audio_info info{};
    if (spa_format_parse(param, &info.media_type, &info.media_subtype) < 0) return;
    if (info.media_type != SPA_MEDIA_TYPE_audio ||
        info.media_subtype != SPA_MEDIA_SUBTYPE_raw) return;

    if (spa_format_audio_raw_parse(param, &st->format) >= 0) {
        if (st->format.rate > 0) {
            st->sample_rate.store(static_cast<int>(st->format.rate), std::memory_order_release);
        }
        if (st->format.channels > 0) {
            st->channels.store(static_cast<int>(st->format.channels), std::memory_order_release);
        }
    }
}

void on_stream_process(void* userdata) {
    auto* st = static_cast<PwCaptureState*>(userdata);
    pw_buffer* b = pw_stream_dequeue_buffer(st->stream);
    if (!b) return;

    spa_buffer* buf = b->buffer;
    if (buf->datas[0].data == nullptr) {
        pw_stream_queue_buffer(st->stream, b);
        return;
    }

    const uint32_t n_bytes = buf->datas[0].chunk->size;
    const uint32_t ch = std::max(1u, static_cast<uint32_t>(st->channels.load(std::memory_order_relaxed)));
    const uint32_t stride = sizeof(float) * ch;
    const uint32_t n_frames = n_bytes / stride;
    const auto* samples = static_cast<const float*>(buf->datas[0].data);

    uint32_t processed = 0;
    while (processed < n_frames) {
        uint32_t chunk = std::min(n_frames - processed, 8192u);
        for (uint32_t i = 0; i < chunk; ++i) {
            float sum = 0.0f;
            const uint32_t base = (processed + i) * ch;
            for (uint32_t c = 0; c < ch; ++c) {
                sum += samples[base + c];
            }
            st->mono_scratch[i] = sum / static_cast<float>(ch);
        }
        st->ring.push(st->mono_scratch, chunk);
        processed += chunk;
    }

    pw_stream_queue_buffer(st->stream, b);
}

const pw_stream_events kStreamEvents = [] {
    pw_stream_events ev{};
    ev.version = PW_VERSION_STREAM_EVENTS;
    ev.state_changed = on_stream_state_changed;
    ev.param_changed = on_stream_param_changed;
    ev.process = on_stream_process;
    return ev;
}();

bool start_pipewire(PwCaptureState& st) {
    st.loop = pw_thread_loop_new("aura-pw-loop", nullptr);
    if (!st.loop) return false;

    pw_thread_loop_lock(st.loop);

    pw_properties* props = pw_properties_new(
        PW_KEY_MEDIA_TYPE, "Audio",
        PW_KEY_MEDIA_CATEGORY, "Capture",
        PW_KEY_MEDIA_ROLE, "Music",
        PW_KEY_APP_NAME, "AURA Visualizer",
        PW_KEY_NODE_NAME, "aura-audio-monitor",
        PW_KEY_STREAM_CAPTURE_SINK, "true",
        PW_KEY_NODE_PASSIVE, "true",
        PW_KEY_NODE_LATENCY, "512/48000",
        nullptr
    );
    if (!st.target_node.empty()) {
        pw_properties_set(props, PW_KEY_TARGET_OBJECT, st.target_node.c_str());
    }

    st.stream = pw_stream_new_simple(
        pw_thread_loop_get_loop(st.loop),
        "aura-capture",
        props,
        &kStreamEvents,
        &st
    );

    if (!st.stream) {
        pw_thread_loop_unlock(st.loop);
        pw_thread_loop_destroy(st.loop);
        st.loop = nullptr;
        return false;
    }

    uint8_t buffer[1024];
    spa_pod_builder b = SPA_POD_BUILDER_INIT(buffer, sizeof(buffer));
    spa_audio_info_raw req_info{};
    req_info.format = SPA_AUDIO_FORMAT_F32;
    req_info.rate = 48000;
    req_info.channels = 2;

    const spa_pod* params[1];
    params[0] = spa_format_audio_raw_build(&b, SPA_PARAM_EnumFormat, &req_info);

    int res = pw_stream_connect(
        st.stream,
        PW_DIRECTION_INPUT,
        PW_ID_ANY,
        static_cast<pw_stream_flags>(
            PW_STREAM_FLAG_AUTOCONNECT |
            PW_STREAM_FLAG_MAP_BUFFERS |
            PW_STREAM_FLAG_RT_PROCESS
        ),
        params,
        1
    );

    if (res < 0) {
        pw_stream_destroy(st.stream);
        st.stream = nullptr;
        pw_thread_loop_unlock(st.loop);
        pw_thread_loop_destroy(st.loop);
        st.loop = nullptr;
        return false;
    }

    pw_thread_loop_unlock(st.loop);
    if (pw_thread_loop_start(st.loop) < 0) {
        pw_thread_loop_lock(st.loop);
        pw_stream_destroy(st.stream);
        st.stream = nullptr;
        pw_thread_loop_unlock(st.loop);
        pw_thread_loop_destroy(st.loop);
        st.loop = nullptr;
        return false;
    }

    return true;
}

void stop_pipewire(PwCaptureState& st) {
    if (st.loop) {
        pw_thread_loop_stop(st.loop);
        pw_thread_loop_lock(st.loop);
        if (st.stream) {
            pw_stream_destroy(st.stream);
            st.stream = nullptr;
        }
        pw_thread_loop_unlock(st.loop);
        pw_thread_loop_destroy(st.loop);
        st.loop = nullptr;
    }
    st.connected.store(false, std::memory_order_release);
}

// Lightweight non-blocking parser for stdin JSON config lines:
// e.g. {"fps":60,"sensitivity":1.4,"smoothing":0.65,"bars":32}
bool parse_number_field(const std::string& line, const std::string& key, double& out_val) {
    std::string needle = "\"" + key + "\"";
    size_t pos = line.find(needle);
    if (pos == std::string::npos) return false;
    size_t colon = line.find(':', pos + needle.size());
    if (colon == std::string::npos) return false;
    size_t start = line.find_first_not_of(" \t", colon + 1);
    if (start == std::string::npos) return false;
    char* endptr = nullptr;
    double v = std::strtod(line.c_str() + start, &endptr);
    if (endptr == line.c_str() + start) return false;
    out_val = v;
    return true;
}

void apply_stdin_updates(std::string& pending, aura::DspConfig& cfg, bool& dirty) {
    char buf[512];
    ssize_t n = 0;
    while ((n = ::read(STDIN_FILENO, buf, sizeof(buf))) > 0) {
        pending.append(buf, static_cast<size_t>(n));
    }
    size_t nl = std::string::npos;
    while ((nl = pending.find('\n')) != std::string::npos) {
        std::string line = pending.substr(0, nl);
        pending.erase(0, nl + 1);
        double v = 0.0;
        if (parse_number_field(line, "fps", v)) { cfg.fps = static_cast<int>(v); dirty = true; }
        if (parse_number_field(line, "bars", v)) { cfg.num_bars = static_cast<int>(v); dirty = true; }
        if (parse_number_field(line, "wave", v)) { cfg.wave_points = static_cast<int>(v); dirty = true; }
        if (parse_number_field(line, "sensitivity", v)) { cfg.sensitivity = static_cast<float>(v); dirty = true; }
        if (parse_number_field(line, "smoothing", v)) { cfg.smoothing = static_cast<float>(v); dirty = true; }
    }
}

void print_usage() {
    std::printf(
        "aura-audio - PipeWire + FFTW3f real-time audio analyzer for Project AURA\n"
        "Usage: aura-audio [options]\n"
        "  --fps <10-120>          Output frame rate (default: 45)\n"
        "  --bars <8-96>           Number of log-spaced spectrum bars (default: 32)\n"
        "  --wave <16-256>         Number of waveform samples (default: 64)\n"
        "  --sensitivity <0.1-6.0> Input gain multiplier (default: 1.25)\n"
        "  --smoothing <0.0-0.96>  Release smoothing factor (default: 0.68)\n"
        "  --target <node>         Optional PipeWire target node name/id\n"
        "  --help                  Show this help\n"
    );
}

} // namespace

int main(int argc, char** argv) {
    aura::DspConfig cfg;
    PwCaptureState pw_state;

    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--help" || arg == "-h") {
            print_usage();
            return 0;
        } else if (arg == "--fps" && i + 1 < argc) {
            cfg.fps = std::atoi(argv[++i]);
        } else if (arg == "--bars" && i + 1 < argc) {
            cfg.num_bars = std::atoi(argv[++i]);
        } else if (arg == "--wave" && i + 1 < argc) {
            cfg.wave_points = std::atoi(argv[++i]);
        } else if (arg == "--sensitivity" && i + 1 < argc) {
            cfg.sensitivity = static_cast<float>(std::atof(argv[++i]));
        } else if (arg == "--smoothing" && i + 1 < argc) {
            cfg.smoothing = static_cast<float>(std::atof(argv[++i]));
        } else if (arg == "--target" && i + 1 < argc) {
            pw_state.target_node = argv[++i];
        }
    }

    std::signal(SIGINT, handle_signal);
    std::signal(SIGTERM, handle_signal);
    std::signal(SIGPIPE, SIG_IGN);

    // Non-blocking stdin for live settings updates from Quickshell
    int stdin_flags = fcntl(STDIN_FILENO, F_GETFL, 0);
    if (stdin_flags >= 0) {
        fcntl(STDIN_FILENO, F_SETFL, stdin_flags | O_NONBLOCK);
    }

    pw_init(&argc, &argv);

    aura::DspProcessor dsp(cfg);
    std::vector<float> window_buf(cfg.fft_size, 0.0f);

    bool pw_started = start_pipewire(pw_state);
    auto last_reconnect_try = std::chrono::steady_clock::now();
    size_t last_ring_writes = 0;
    int stale_ticks = 0;
    std::string stdin_pending;

    // Disable stdio buffering for immediate line-by-line delivery to Quickshell SplitParser
    std::setvbuf(stdout, nullptr, _IONBF, 0);

    while (g_running.load(std::memory_order_relaxed)) {
        auto frame_start = std::chrono::steady_clock::now();

        bool cfg_dirty = false;
        apply_stdin_updates(stdin_pending, cfg, cfg_dirty);

        int pw_rate = pw_state.sample_rate.load(std::memory_order_acquire);
        if (pw_rate != cfg.sample_rate) {
            cfg.sample_rate = pw_rate;
            cfg_dirty = true;
        }
        if (cfg_dirty) {
            dsp.configure(cfg);
            cfg = dsp.config();
            if (static_cast<int>(window_buf.size()) != cfg.fft_size) {
                window_buf.assign(cfg.fft_size, 0.0f);
            }
        }

        // Handle PipeWire connection / reconnection gracefully
        if (!pw_started || pw_state.stream_error.load(std::memory_order_acquire)) {
            auto now = std::chrono::steady_clock::now();
            if (now - last_reconnect_try > std::chrono::seconds(2)) {
                stop_pipewire(pw_state);
                pw_started = start_pipewire(pw_state);
                last_reconnect_try = now;
            }
        }

        bool is_connected = pw_state.connected.load(std::memory_order_acquire);
        size_t writes = pw_state.ring.write_count();
        bool has_new_audio = (writes != last_ring_writes);
        last_ring_writes = writes;

        aura::DspFrame frame;
        if (is_connected && has_new_audio) {
            stale_ticks = 0;
            pw_state.ring.read_latest(window_buf.data(), window_buf.size());
            frame = dsp.process(window_buf.data(), window_buf.size(), true);
        } else {
            ++stale_ticks;
            // Decay bars smoothly to zero when PipeWire pauses stream (no audio playing)
            frame = dsp.process(nullptr, 0, is_connected);
        }

        // When completely idle & decayed, throttle output to ~4 Hz to minimize CPU usage,
        // otherwise emit at full configured FPS.
        bool should_emit = frame.active || has_new_audio || (stale_ticks % std::max(1, cfg.fps / 4) == 0);
        if (should_emit) {
            std::string json = aura::DspProcessor::to_json(frame);
            json.push_back('\n');
            if (::write(STDOUT_FILENO, json.data(), json.size()) < 0) {
                if (errno == EPIPE) break;
            }
        }

        int target_fps = (frame.active || has_new_audio) ? cfg.fps : std::min(cfg.fps, 12);
        auto period = std::chrono::microseconds(1000000 / std::max(1, target_fps));
        auto elapsed = std::chrono::steady_clock::now() - frame_start;
        if (elapsed < period) {
            std::this_thread::sleep_for(period - elapsed);
        }
    }

    stop_pipewire(pw_state);
    pw_deinit();
    return 0;
}
