#!/usr/bin/env bash
#
# companion-stt.sh - Neural Speech-To-Text backend for Antigravity Companion
# Powered by whisper.cpp with optimized local models and dynamic Voice Activity Detection (VAD).
# Auto-detects speech, cuts on silence / response end, and terminates cleanly with 0 idle resources.
#

export LC_ALL=C
MODEL_DIR="${HOME}/.local/share/whisper-models"
WHISPER_BIN="${HOME}/.local/bin/whisper-cli"
CONF_FILE="${HOME}/.config/caelestia/companion-voice.conf"

DEFAULT_MODEL="${MODEL_DIR}/ggml-large-v3-turbo-q5_0.bin"
if [ ! -f "$DEFAULT_MODEL" ]; then
    DEFAULT_MODEL="${MODEL_DIR}/ggml-base.en.bin"
fi

if [ -f "$CONF_FILE" ]; then
    # shellcheck disable=SC1090
    source "$CONF_FILE"
fi

MODEL="${STT_MODEL:-$DEFAULT_MODEL}"

if [ ! -f "$MODEL" ] || [ ! -x "$WHISPER_BIN" ]; then
    echo ""
    exit 0
fi

# Ensure microphone mixer levels are calibrated (no rail-to-rail clipping distortion)
if command -v amixer >/dev/null 2>&1; then
    amixer -c 0 sset 'Front Mic Boost' 0 >/dev/null 2>&1 || true
    amixer -c 0 sset 'Capture' 45 >/dev/null 2>&1 || true
fi
if command -v wpctl >/dev/null 2>&1; then
    wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0 >/dev/null 2>&1 || true
fi

tmp_wav="/tmp/caelestia-stt-$$.wav"
trap 'rm -f "$tmp_wav"' EXIT

# Run Python-based smart VAD recording
python3 - << 'EOF' "$tmp_wav"
import sys, os, subprocess, struct, math, time, collections, wave

wav_out = sys.argv[1]

# Record from default PipeWire source (no integer target IDs)
cmd = [
    "pw-record",
    "--rate", "16000",
    "--channels", "1",
    "--format", "s16",
    "--raw", "-"
]

try:
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
except Exception:
    sys.exit(0)

chunk_ms = 100
chunk_bytes = int(16000 * (chunk_ms / 1000.0) * 2) # 3200 bytes per 100ms

pre_buffer = collections.deque(maxlen=6) # 600ms pre-speech buffer
speech_frames = []
speech_detected = False
silence_chunks = 0
chunks_recorded = 0
noise_floor = None

# VAD parameters:
# Up to 4.5s initial window to detect speech start
# 1.3s post-speech silence cutoff once speech has ended
# 10.0s maximum total speech duration
MAX_INITIAL_SILENCE_CHUNKS = 45     # 4.5 seconds
MAX_POST_SPEECH_SILENCE_CHUNKS = 13 # 1.3 seconds
MAX_TOTAL_CHUNKS = 100              # 10.0 seconds

try:
    while chunks_recorded < MAX_TOTAL_CHUNKS:
        raw = proc.stdout.read(chunk_bytes)
        if not raw or len(raw) < chunk_bytes:
            break

        chunks_recorded += 1
        samples = struct.unpack(f"{len(raw)//2}h", raw)
        mean_bias = sum(samples) / len(samples)
        rms = math.sqrt(sum((s - mean_bias) ** 2 for s in samples) / len(samples))

        # Dynamic ambient noise floor tracking
        if noise_floor is None:
            noise_floor = rms
        else:
            if rms < noise_floor:
                noise_floor = 0.8 * noise_floor + 0.2 * rms
            else:
                noise_floor = 0.98 * noise_floor + 0.02 * rms

        # Speech threshold: typical ambient is 50-120; speech is 800-15000
        threshold = max(noise_floor * 2.5, 350.0)

        if not speech_detected:
            pre_buffer.append(raw)
            if rms > threshold:
                speech_detected = True
                speech_frames.extend(pre_buffer)
                pre_buffer.clear()
                silence_chunks = 0
            else:
                silence_chunks += 1
                if silence_chunks >= MAX_INITIAL_SILENCE_CHUNKS:
                    # No speech detected within initial timeout
                    break
        else:
            speech_frames.append(raw)
            silence_thresh = max(noise_floor * 1.5, 200.0)
            if rms < silence_thresh:
                silence_chunks += 1
                if silence_chunks >= MAX_POST_SPEECH_SILENCE_CHUNKS:
                    # User completed their utterance
                    break
            else:
                silence_chunks = 0
finally:
    proc.terminate()
    try:
        proc.wait(timeout=1)
    except Exception:
        proc.kill()

if not speech_detected or len(speech_frames) < 5:
    sys.exit(0)

# Write recorded speech frames to 16kHz 16-bit mono WAV
with wave.open(wav_out, "wb") as wf:
    wf.setnchannels(1)
    wf.setsampwidth(2)
    wf.setframerate(16000)
    wf.writeframes(b"".join(speech_frames))

EOF

if [ ! -s "$tmp_wav" ]; then
    echo ""
    exit 0
fi

# Transcribe with whisper-cli
raw_output=$("$WHISPER_BIN" -m "$MODEL" -f "$tmp_wav" -nt -np -t 4 --suppress-nst 2>/dev/null)

cleaned=$(echo "$raw_output" | sed -E -e 's/\[BLANK_AUDIO\]//g' -e 's/\[[^]]*\]//g' -e 's/\([^)]*\)//g' | tr '\n' ' ' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

# Filter out common Whisper hallucination artifacts on near-silence
shopt -s nocasematch
case "$cleaned" in
    ""|"you"|"thank you"|"thank you."|"thanks for watching."|"thanks for watching"|"bye."|"bye"|"so")
        cleaned=""
        ;;
esac

echo "$cleaned"
