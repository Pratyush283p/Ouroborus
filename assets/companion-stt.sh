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

# Default to high-accuracy large-v3-turbo-q5_0, fallback to base.en if absent
DEFAULT_MODEL="${MODEL_DIR}/ggml-large-v3-turbo-q5_0.bin"
if [ ! -f "$DEFAULT_MODEL" ]; then
    DEFAULT_MODEL="${MODEL_DIR}/ggml-base.en.bin"
fi

# Load user voice config overrides if present
if [ -f "$CONF_FILE" ]; then
    # shellcheck disable=SC1090
    source "$CONF_FILE"
fi

MODEL="${STT_MODEL:-$DEFAULT_MODEL}"

if [ ! -f "$MODEL" ] || [ ! -x "$WHISPER_BIN" ]; then
    # No local model found; exit cleanly without error
    echo ""
    exit 0
fi

tmp_wav="/tmp/caelestia-stt-$$.wav"
trap 'rm -f "$tmp_wav"' EXIT

# Run Python-based smart VAD recording
# Automatically detects mic node, records, stops on silence or response end
python3 - << 'EOF' "$tmp_wav"
import sys, os, subprocess, struct, math, time, re, wave

wav_out = sys.argv[1]

def get_mic_target():
    try:
        res = subprocess.run(["wpctl", "status"], capture_output=True, text=True, timeout=2)
        in_sources = False
        first_id = None
        for line in res.stdout.splitlines():
            if "Sources:" in line:
                in_sources = True
                continue
            if in_sources:
                if any(k in line for k in ["Filters:", "Streams:", "Sinks:", "Video", "Settings"]):
                    break
                clean_line = re.sub(r"^[│\s]+", "", line)
                m = re.search(r"^(\*)?\s*(\d+)\.", clean_line)
                if m:
                    if m.group(1) == "*":
                        return m.group(2)
                    if first_id is None:
                        first_id = m.group(2)
        if first_id:
            return first_id
    except Exception:
        pass
    return None

target = get_mic_target()
cmd = [
    "pw-record",
    "--rate", "16000",
    "--channels", "1",
    "--format", "s16",
    "--raw", "-"
]
if target:
    cmd.extend(["--target", str(target)])

try:
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
except Exception:
    sys.exit(0)

chunk_ms = 100
chunk_bytes = int(16000 * (chunk_ms / 1000.0) * 2) # 3200 bytes per 100ms

recorded_frames = []
speech_detected = False
silence_chunks = 0
chunks_recorded = 0
noise_samples = []

# VAD parameters:
# 4.5 seconds initial silence timeout (45 chunks)
# 1.0 seconds silence after speech to detect response end (10 chunks)
# Max total speech duration 25 seconds (250 chunks)
MAX_INITIAL_SILENCE_CHUNKS = 45
MAX_POST_SPEECH_SILENCE_CHUNKS = 10
MAX_TOTAL_CHUNKS = 250

try:
    while chunks_recorded < MAX_TOTAL_CHUNKS:
        raw = proc.stdout.read(chunk_bytes)
        if not raw or len(raw) < chunk_bytes:
            break

        chunks_recorded += 1
        samples = struct.unpack(f"{len(raw)//2}h", raw)
        rms = math.sqrt(sum(s * s for s in samples) / len(samples))

        # Baseline noise floor calibration over first 3 chunks (300ms)
        if chunks_recorded <= 3:
            noise_samples.append(rms)
            threshold = max(float(sum(noise_samples) / len(noise_samples)) * 1.35, 120.0)
            continue

        threshold = max(float(sum(noise_samples) / len(noise_samples)) * 1.35, 120.0)

        if rms > threshold:
            speech_detected = True
            silence_chunks = 0
            recorded_frames.append(raw)
        else:
            if speech_detected:
                silence_chunks += 1
                recorded_frames.append(raw)
                if silence_chunks >= MAX_POST_SPEECH_SILENCE_CHUNKS:
                    # User finished speaking (response end detected)
                    break
            else:
                silence_chunks += 1
                if silence_chunks >= MAX_INITIAL_SILENCE_CHUNKS:
                    # No speech detected within initial timeout
                    break
finally:
    proc.terminate()
    try:
        proc.wait(timeout=1)
    except Exception:
        proc.kill()

if not speech_detected or len(recorded_frames) < 4:
    # No valid speech captured
    sys.exit(0)

# Write valid audio frames to WAV
with wave.open(wav_out, "wb") as wf:
    wf.setnchannels(1)
    wf.setsampwidth(2)
    wf.setframerate(16000)
    wf.writeframes(b"".join(recorded_frames))

EOF

# If no audio file was generated or it's empty, exit silently
if [ ! -s "$tmp_wav" ]; then
    echo ""
    exit 0
fi

# Transcribe with whisper-cli
# -nt: no timestamps, -np: no prints (clean text only), -t 6: 6 P-core threads, greedy search (-bs 1 -bo 1)
raw_output=$("$WHISPER_BIN" -m "$MODEL" -f "$tmp_wav" -nt -np -t 6 -bs 1 -bo 1 -sns 2>/dev/null)

# Clean up tokens like [BLANK_AUDIO] or extra whitespace
cleaned=$(echo "$raw_output" | sed -E -e 's/\[BLANK_AUDIO\]//g' -e 's/\[[^]]*\]//g' -e 's/\([^)]*\)//g' | tr '\n' ' ' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

echo "$cleaned"
