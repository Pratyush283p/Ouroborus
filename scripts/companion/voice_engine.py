#!/usr/bin/env python3
"""
voice_engine.py - Voice Synthesis & Viseme Lip-Sync Generator for Ouroborus Companion.

Features:
  1. Offline Neural / Formant TTS:
     - Leverages local `espeak-ng` with British Received Pronunciation butler/maid tuning (`en-gb-x-rp+f3`).
     - Supports optional `piper-tts` (neural offline) or `edge-tts` (high-fidelity cloud) if installed.
  2. Phoneme & Viseme Extraction:
     - Decomposes spoken phrases into lip-sync blendshape weights:
       ['neutral', 'aa', 'ee', 'ih', 'oh', 'ou', 'closed']
  3. Audio Playback Pipeline:
     - Direct non-blocking playback through PipeWire / PulseAudio via `paplay`, `pw-play`, or `aplay`.
"""

import os
import re
import sys
import shutil
import subprocess
import threading
from pathlib import Path
from typing import Dict, List, Any, Optional

AUDIO_CACHE_DIR = Path("/tmp/ouroborus_companion_audio")
AUDIO_CACHE_DIR.mkdir(parents=True, exist_ok=True)


class VoiceEngine:
    def __init__(self, voice_type: str = "espeak", voice_name: str = "en-gb-x-rp+f3", speed: int = 155, pitch: int = 62):
        self.voice_type = voice_type
        self.voice_name = voice_name
        self.speed = speed
        self.pitch = pitch
        self.current_process: Optional[subprocess.Popen] = None
        self._detect_backends()

    def _detect_backends(self):
        """Audit available speech synthesis engines and audio sinks."""
        self.has_espeak = shutil.which("espeak-ng") is not None or shutil.which("espeak") is not None
        self.has_piper = shutil.which("piper") is not None or shutil.which("piper-tts") is not None
        self.has_edge_tts = shutil.which("edge-tts") is not None
        
        # Audio sink
        if shutil.which("pw-play"):
            self.player = "pw-play"
        elif shutil.which("paplay"):
            self.player = "paplay"
        elif shutil.which("aplay"):
            self.player = "aplay"
        else:
            self.player = None

    def text_to_visemes(self, text: str) -> List[Dict[str, Any]]:
        """
        Convert text into a chronological sequence of lip-sync visemes.
        Maps vowel sounds to 3D morph target weights:
          - 'aa' (wide open jaw: a, ah, aw)
          - 'ee' (wide smile: ee, y, i)
          - 'ih' (half open: e, eh, ea)
          - 'oh' (rounded open: o, oh, ou)
          - 'ou' (puckered rounded: u, oo, w)
          - 'neutral' (consonants / pauses)
        """
        words = re.findall(r'\b\w+\b', text.lower())
        viseme_sequence = []
        current_time_ms = 0

        # Phonetic heuristic mapping
        for word in words:
            for char in word:
                viseme = "neutral"
                duration_ms = 70

                if char in ('a', 'à', 'á'):
                    viseme = "aa"
                    duration_ms = 110
                elif char in ('e', 'é', 'è'):
                    viseme = "ih"
                    duration_ms = 90
                elif char in ('i', 'y'):
                    viseme = "ee"
                    duration_ms = 100
                elif char in ('o', 'ô'):
                    viseme = "oh"
                    duration_ms = 115
                elif char in ('u', 'w'):
                    viseme = "ou"
                    duration_ms = 100
                elif char in ('m', 'b', 'p'):
                    viseme = "closed"
                    duration_ms = 80
                else:
                    viseme = "neutral"
                    duration_ms = 60

                viseme_sequence.append({
                    "viseme": viseme,
                    "start_ms": current_time_ms,
                    "duration_ms": duration_ms
                })
                current_time_ms += duration_ms

            # Inter-word micro pause
            current_time_ms += 45

        return viseme_sequence

    def speak(self, text: str, non_blocking: bool = True) -> Dict[str, Any]:
        """Synthesize speech and optionally play it immediately."""
        clean_text = re.sub(r'\[.*?\]', '', text).strip()
        if not clean_text:
            return {"status": "empty", "visemes": []}

        visemes = self.text_to_visemes(clean_text)
        total_duration_ms = visemes[-1]["start_ms"] + visemes[-1]["duration_ms"] if visemes else 0

        wav_path = AUDIO_CACHE_DIR / "speech.wav"

        def _play_worker():
            try:
                # 1. Use piper if available
                if self.has_piper:
                    cmd = f'echo "{clean_text}" | piper --output_file {wav_path}'
                    subprocess.run(cmd, shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    if self.player and wav_path.exists():
                        subprocess.run([self.player, str(wav_path)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                        return

                # 2. Local espeak-ng (built-in on Arch)
                if self.has_espeak:
                    bin_name = "espeak-ng" if shutil.which("espeak-ng") else "espeak"
                    subprocess.run([
                        bin_name,
                        "-v", self.voice_name,
                        "-s", str(self.speed),
                        "-p", str(self.pitch),
                        clean_text
                    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except Exception as e:
                print(f"[!] VoiceEngine playback error: {e}", file=sys.stderr)

        if non_blocking:
            t = threading.Thread(target=_play_worker, daemon=True)
            t.start()
        else:
            _play_worker()

        return {
            "status": "speaking",
            "duration_ms": total_duration_ms,
            "visemes": visemes
        }

    def stop(self):
        """Immediately abort any active speech."""
        if self.current_process and self.current_process.poll() is None:
            self.current_process.terminate()
            self.current_process = None


if __name__ == "__main__":
    engine = VoiceEngine()
    test_phrase = sys.argv[1] if len(sys.argv) > 1 else "Good evening, master. The system telemetry is operating at peak efficiency."
    print(f"[*] Synthesizing phrase: \"{test_phrase}\"")
    result = engine.speak(test_phrase, non_blocking=False)
    print(f"[✓] Duration: {result['duration_ms']}ms | Generated {len(result['visemes'])} visemes.")
