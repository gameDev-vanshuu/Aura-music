CXX := g++
CXXFLAGS := -O2 -Wall -Wextra -std=c++17
PW_CFLAGS := $(shell pkg-config --cflags libpipewire-0.3 fftw3f)
PW_LIBS := $(shell pkg-config --libs libpipewire-0.3 fftw3f)
FFTW_CFLAGS := $(shell pkg-config --cflags fftw3f)
FFTW_LIBS := $(shell pkg-config --libs fftw3f)

.PHONY: all clean test

all: bin/aura-audio

bin/aura-audio: src/audio/aura_audio.cpp src/audio/dsp_processor.hpp
	@mkdir -p bin
	$(CXX) $(CXXFLAGS) $(PW_CFLAGS) src/audio/aura_audio.cpp -o bin/aura-audio $(PW_LIBS) -lm

bin/test_audio_dsp: tests/test_audio_dsp.cpp src/audio/dsp_processor.hpp
	@mkdir -p bin
	$(CXX) $(CXXFLAGS) $(FFTW_CFLAGS) -Isrc/audio tests/test_audio_dsp.cpp -o bin/test_audio_dsp $(FFTW_LIBS) -lm

test: bin/aura-audio bin/test_audio_dsp
	./bin/test_audio_dsp

clean:
	rm -rf bin/aura-audio bin/test_audio_dsp
