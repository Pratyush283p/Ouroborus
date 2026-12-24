#!/usr/bin/env python3
"""
voice_engine.py - Unified STT (Whisper + Smart VAD), TTS (Piper / Edge-TTS / espeak-ng),
and Viseme Lip-Sync Engine for Ouroborus Companion.
"""

import os
import re
import sys
import wave
import math
import time
import struct
import shutil
import collections
import subprocess
import threading
from pathlib import Path
from typing import Dict, List, Any, Optional

AUDIO_CACHE_DIR = Path("/tmp/ouroborus_companion_audio")
AUDIO_CACHE_DIR.mkdir(parents=True, exist_ok=True)

WHISPER_BIN = Path.home() / ".local" / "bin" / "whisper-cli"
WHISPER_MODEL_DIR = Path.home() / ".local" / "share" / "whisper-models"

HALLUCINATIONS = {
    "", "you", "thank you", "thank you.", "thanks for watching.",
    "thanks for watching", "bye.", "bye", "so", "."
}


class VoiceEngine:
    def __init__(
        self,
        voice_name: str = "en-gb-x-rp+f3",
        edge_voice: str = "en-US-AvaMultilingualNeural",
        speed: int = 160,
        pitch: int = 64,
    ):
        self.voice_name = voice_name
        self.edge_voice = edge_voice
        self.speed = speed
        self.pitch = pitch
        self.current_process: Optional[subprocess.Popen] = None
        self._lock = threading.Lock()
        self._detect_backends()

    def _detect_backends(self):
        venv_py = Path(__file__).resolve().parent / ".venv" / "bin" / "python"
        self.kokoro_py = str(venv_py) if venv_py.exists() else None
        self.kokoro_model = Path.home() / ".local" / "share" / "kokoro-tts" / "kokoro-v1.0.onnx"
        self.kokoro_voices = Path.home() / ".local" / "share" / "kokoro-tts" / "voices-v1.0.bin"
        self.has_kokoro = bool(self.kokoro_py and self.kokoro_model.exists() and self.kokoro_voices.exists())
        self.kokoro_voice = os.environ.get("KOKORO_VOICE", "af_heart")

        self.has_espeak = shutil.which("espeak-ng") is not None or shutil.which("espeak") is not None
        self.has_piper = shutil.which("piper") is not None or shutil.which("piper-tts") is not None
        venv_edge = Path(__file__).resolve().parent / ".venv" / "bin" / "edge-tts"
        self.edge_tts_bin = shutil.which("edge-tts") or (str(venv_edge) if venv_edge.exists() else None)
        self.has_edge_tts = self.edge_tts_bin is not None
        self.has_pw_record = shutil.which("pw-record") is not None

        self.mp3_player = shutil.which("mpv") or shutil.which("ffplay")
        if shutil.which("pw-play"):
            self.player = "pw-play"
        elif shutil.which("paplay"):
            self.player = "paplay"
        elif self.mp3_player:
            self.player = "mpv" if shutil.which("mpv") else "ffplay"
        elif shutil.which("aplay"):
            self.player = "aplay"
        else:
            self.player = None

        self.whisper_model = None
        for candidate in ["ggml-large-v3-turbo-q5_0.bin", "ggml-base.en.bin"]:
            p = WHISPER_MODEL_DIR / candidate
            if p.exists():
                self.whisper_model = p
                break

    def text_to_visemes(self, text: str) -> List[Dict[str, Any]]:
        """Decompose spoken text into lip-sync viseme timeline."""
        words = re.findall(r"\b\w+\b", text.lower())
        visemes: List[Dict[str, Any]] = []
        current_ms = 0

        for word in words:
            for ch in word:
                if ch in ("a", "à", "á"):
                    v, dur = "aa", 110
                elif ch in ("e", "é", "è"):
                    v, dur = "ih", 90
                elif ch in ("i", "y"):
                    v, dur = "ee", 100
                elif ch in ("o", "ô"):
                    v, dur = "oh", 115
                elif ch in ("u", "w"):
                    v, dur = "ou", 100
                elif ch in ("m", "b", "p"):
                    v, dur = "closed", 80
                else:
                    v, dur = "neutral", 60
                visemes.append({"viseme": v, "start_ms": current_ms, "duration_ms": dur})
                current_ms += dur
            current_ms += 45
        return visemes

    def _play_audio_file(self, audio_path: Path):
        if not audio_path.exists():
            return
        if audio_path.suffix.lower() == ".mp3" and self.mp3_player:
            if Path(self.mp3_player).name == "mpv":
                cmd = [self.mp3_player, "--no-video", "--really-quiet", str(audio_path)]
            else:
                cmd = [self.mp3_player, "-nodisp", "-autoexit", "-loglevel", "quiet", str(audio_path)]
        elif not self.player:
            return
        elif self.player == "mpv":
            cmd = ["mpv", "--no-video", "--really-quiet", str(audio_path)]
        elif self.player == "ffplay":
            cmd = ["ffplay", "-nodisp", "-autoexit", "-loglevel", "quiet", str(audio_path)]
        else:
            cmd = [self.player, str(audio_path)]

        with self._lock:
            self.current_process = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.current_process.wait()
        with self._lock:
            self.current_process = None

    @staticmethod
    def sanitize_for_speech(text: str) -> str:
        """Convert common *vocal cues* to spoken interjections and strip leftover markdown/tags."""
        t = re.sub(r"\[[^\]]*\]", "", text)
        cues = [
            (r"\*(?:sighs?|exhales?)\*", "ahh... "),
            (r"\*(?:laughs?|chuckles?|giggles?|snickers?)\*", "haha, "),
            (r"\*(?:yawns?)\*", "haah... "),
            (r"\*(?:gasps?)\*", "oh! "),
            (r"\*(?:groans?|whimpers?)\*", "ugh... "),
        ]
        for pat, rep in cues:
            t = re.sub(pat, rep, t, flags=re.IGNORECASE)
        t = re.sub(r"\*[^*]+\*", "", t)
        t = re.sub(r"[*_`#~>|]+", " ", t)
        return re.sub(r"\s+", " ", t).strip()

    def speak(self, text: str, non_blocking: bool = True) -> Dict[str, Any]:
        """Synthesize and speak the exact generated text."""
        clean_text = self.sanitize_for_speech(text)
        if not clean_text:
            return {"status": "empty", "text": "", "visemes": []}

        self.stop()
        visemes = self.text_to_visemes(clean_text)
        total_ms = visemes[-1]["start_ms"] + visemes[-1]["duration_ms"] if visemes else 0

        def _worker():
            try:
                # 1. Kokoro-ONNX offline female neural TTS (ElevenLabs-grade, zero cloud)
                if self.has_kokoro and self.player:
                    wav_path = AUDIO_CACHE_DIR / f"kokoro_{os.getpid()}_{time.time_ns()}.wav"
                    kokoro_script = (
                        "import sys, soundfile as sf; from kokoro_onnx import Kokoro; "
                        f"k = Kokoro({str(self.kokoro_model)!r}, {str(self.kokoro_voices)!r}); "
                        f"samples, sr = k.create(sys.stdin.read(), voice={self.kokoro_voice!r}, speed=1.05, lang='en-us'); "
                        f"sf.write({str(wav_path)!r}, samples, sr)"
                    )
                    try:
                        p = subprocess.run(
                            [self.kokoro_py, "-c", kokoro_script],
                            input=clean_text, text=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=25
                        )
                        if p.returncode == 0 and wav_path.exists() and wav_path.stat().st_size > 0:
                            self._play_audio_file(wav_path)
                            wav_path.unlink(missing_ok=True)
                            return
                    except Exception:
                        pass
                    finally:
                        wav_path.unlink(missing_ok=True)

                # 2. Piper neural TTS (offline)
                piper_bin = shutil.which("piper") or shutil.which("piper-tts")
                piper_model = os.environ.get("PIPER_MODEL", "")
                if piper_bin and piper_model and Path(piper_model).exists():
                    wav_path = AUDIO_CACHE_DIR / "speech.wav"
                    p = subprocess.run(
                        [piper_bin, "--model", piper_model, "--output_file", str(wav_path)],
                        input=clean_text, text=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
                    )
                    if p.returncode == 0 and wav_path.exists():
                        self._play_audio_file(wav_path)
                        return

                # 2. Edge-TTS female neural voice (if installed)
                if self.has_edge_tts and self.mp3_player:
                    mp3_path = AUDIO_CACHE_DIR / f"speech_{os.getpid()}_{time.time_ns()}.mp3"
                    try:
                        p = subprocess.run(
                            [self.edge_tts_bin, "--voice", self.edge_voice, "--rate=+4%", "--text", clean_text, "--write-media", str(mp3_path)],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=25
                        )
                        if p.returncode == 0 and mp3_path.exists() and mp3_path.stat().st_size > 0:
                            self._play_audio_file(mp3_path)
                            mp3_path.unlink(missing_ok=True)
                            return
                    except Exception:
                        pass
                    finally:
                        mp3_path.unlink(missing_ok=True)

                # 3. Local espeak-ng female RP voice
                if self.has_espeak:
                    bin_name = "espeak-ng" if shutil.which("espeak-ng") else "espeak"
                    with self._lock:
                        self.current_process = subprocess.Popen(
                            [bin_name, "-v", self.voice_name, "-s", str(self.speed), "-p", str(self.pitch), clean_text],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
                        )
                    self.current_process.wait()
                    with self._lock:
                        self.current_process = None
            except Exception as e:
                print(f"[!] VoiceEngine playback error: {e}", file=sys.stderr)

        if non_blocking:
            threading.Thread(target=_worker, daemon=True).start()
        else:
            _worker()

        return {
            "status": "speaking",
            "text": clean_text,
            "duration_ms": total_ms,
            "visemes": visemes,
        }

    def stop(self):
        """Immediately stop active TTS playback."""
        with self._lock:
            if self.current_process and self.current_process.poll() is None:
                self.current_process.terminate()
                try:
                    self.current_process.wait(timeout=1)
                except Exception:
                    self.current_process.kill()
                self.current_process = None

    def listen(self, initial_timeout_s: float = 5.0, post_silence_s: float = 1.3, max_duration_s: float = 12.0) -> str:
        """Record speech from default PipeWire mic using dynamic VAD and transcribe via Whisper."""
        if not self.has_pw_record or not WHISPER_BIN.exists() or not self.whisper_model:
            return ""

        # Stop any active speech so Ava doesn't transcribe herself
        self.stop()

        # Calibrate ALSA/PipeWire mic safely
        if shutil.which("amixer"):
            subprocess.run(["amixer", "-c", "0", "sset", "Front Mic Boost", "0"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            subprocess.run(["amixer", "-c", "0", "sset", "Capture", "45"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if shutil.which("wpctl"):
            subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "0"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        cmd = ["pw-record", "--rate", "16000", "--channels", "1", "--format", "s16", "--raw", "-"]
        try:
            proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        except Exception:
            return ""

        chunk_bytes = 3200  # 100ms @ 16kHz s16 mono
        pre_buffer = collections.deque(maxlen=6)
        speech_frames: List[bytes] = []
        speech_detected = False
        silence_chunks = 0
        chunks_recorded = 0
        noise_floor = None

        max_init = int(initial_timeout_s * 10)
        max_post = int(post_silence_s * 10)
        max_total = int(max_duration_s * 10)

        try:
            while chunks_recorded < max_total:
                raw = proc.stdout.read(chunk_bytes)
                if not raw or len(raw) < chunk_bytes:
                    break
                chunks_recorded += 1
                samples = struct.unpack(f"{len(raw)//2}h", raw)
                mean_bias = sum(samples) / len(samples)
                rms = math.sqrt(sum((s - mean_bias) ** 2 for s in samples) / len(samples))

                if noise_floor is None:
                    noise_floor = rms
                elif rms < noise_floor:
                    noise_floor = 0.8 * noise_floor + 0.2 * rms
                else:
                    noise_floor = 0.98 * noise_floor + 0.02 * rms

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
                        if silence_chunks >= max_init:
                            break
                else:
                    speech_frames.append(raw)
                    silence_thresh = max(noise_floor * 1.5, 200.0)
                    if rms < silence_thresh:
                        silence_chunks += 1
                        if silence_chunks >= max_post:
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
            return ""

        tmp_wav = AUDIO_CACHE_DIR / f"stt_{os.getpid()}_{int(time.time())}.wav"
        try:
            with wave.open(str(tmp_wav), "wb") as wf:
                wf.setnchannels(1)
                wf.setsampwidth(2)
                wf.setframerate(16000)
                wf.writeframes(b"".join(speech_frames))

            res = subprocess.run(
                [str(WHISPER_BIN), "-m", str(self.whisper_model), "-f", str(tmp_wav), "-nt", "-np", "-t", "4", "--suppress-nst"],
                capture_output=True, text=True, timeout=20
            )
            cleaned = re.sub(r"\[[^\]]*\]|\([^)]*\)", "", res.stdout).replace("\n", " ").strip()
            if cleaned.lower() in HALLUCINATIONS:
                return ""
            return cleaned
        except Exception:
            return ""
        finally:
            tmp_wav.unlink(missing_ok=True)


if __name__ == "__main__":
    engine = VoiceEngine()
    mode = sys.argv[1] if len(sys.argv) > 1 else "speak"
    if mode == "listen":
        print(engine.listen())
    else:
        phrase = " ".join(sys.argv[1:]) if len(sys.argv) > 1 else "Good evening. Everything is running smoothly."
        res = engine.speak(phrase, non_blocking=False)
        print(f"[✓] Spoke {len(res['visemes'])} visemes ({res['duration_ms']}ms)")
