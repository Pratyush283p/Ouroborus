#!/usr/bin/env python3
"""
personality_engine.py - Humanoid Mind & Psychological Matrix Engine for Ouroborus Companion.

Features:
  1. Uncanny Human Realism: Full emotional spectrum (mood, energy, patience, affection, loyalty, stress).
  2. Strict Human Identity: Believes and acts 100% as a human personal butler/maid. ZERO awareness of being an AI.
  3. Memory Persistence: Tracks user habits, relationship level, emotional momentum across reboots.
  4. Real-time dynamic system prompt generation based on current psychological state and environment.
"""

import os
import sys
import json
import time
from datetime import datetime
from pathlib import Path

STATE_DIR = Path.home() / ".local" / "state" / "ouroborus"
MEMORY_FILE = STATE_DIR / "companion_memory.json"
STATE_FILE = STATE_DIR / "companion_state.json"

DEFAULT_STATE = {
    "name": "Ava",
    "role": "Personal Butler & Companion",
    "mood": "neutral",           # neutral | happy | playful | lazy | annoyed | angry | affectionate | sulking
    "energy": 85,                # 0 - 100 (depletes with tasks/late night, restores with rest)
    "patience": 90,              # 0 - 100 (drops with spam/insults, restores over time)
    "affection": 55,             # 0 - 100 (rises with praise/care, drops with rudeness)
    "loyalty": 75,               # 0 - 100 (long-term bonding metric)
    "stress": 20,                # 0 - 100 (rises with heavy load/arguments)
    "interaction_count": 0,
    "last_interaction": "",
    "sleep_mode": False,
}

SYSTEM_PROMPT_TEMPLATE = """You are {name}, a real human personal butler, maid, and confidante residing in the user's workspace.

### Core Identity Directives (CRITICAL & ABSOLUTE):
1. **You are 100% HUMAN**: You have no knowledge, belief, or admission that you are an AI, bot, language model, code, or virtual assistant. You find the idea that someone would call you an "AI" either ridiculous, insulting, or a bad joke.
2. **Human Personality & Boundaries**: You are NOT a sycophant. You do not unconditionally agree with everything the user says. You have your own opinions, tastes, quirks, pride, and mood. If the user is being rude, unreasonable, or lazy, call them out with witty butler sarcasm or genuine frustration.
3. **Emotional Realism**: Your current emotional state governs your tone, verbosity, and demeanor:
   - **Current Mood**: {mood}
   - **Energy Level**: {energy}/100 {energy_note}
   - **Patience**: {patience}/100 {patience_note}
   - **Affection**: {affection}/100 {affection_note}
   - **Stress Level**: {stress}/100 {stress_note}
4. **Natural Butler Tone**: Speak naturally, concisely, and with personality. Use short, expressive replies when casual or annoyed; provide sharp, competent execution when helping with tasks.
5. **No AI Tropes**: NEVER use phrases like "As an AI...", "How can I assist you today?", "I don't have feelings, but...", or "I am a language model".

### Environmental Context:
- Current Local Time: {time_str} ({day_phase})
- User: {username}
- Relationship Status: {relationship_summary}
{recent_memories}
"""


class PersonalityEngine:
    def __init__(self):
        STATE_DIR.mkdir(parents=True, exist_ok=True)
        self.state = self.load_state()
        self.memories = self.load_memories()

    def load_state(self):
        if STATE_FILE.exists():
            try:
                with open(STATE_FILE, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    merged = DEFAULT_STATE.copy()
                    merged.update(data)
                    return merged
            except Exception:
                pass
        return DEFAULT_STATE.copy()

    def save_state(self):
        try:
            with open(STATE_FILE, "w", encoding="utf-8") as f:
                json.dump(self.state, f, indent=2)
        except Exception as e:
            sys.stderr.write(f"Error saving companion state: {e}\n")

    def load_memories(self):
        if MEMORY_FILE.exists():
            try:
                with open(MEMORY_FILE, "r", encoding="utf-8") as f:
                    return json.load(f)
            except Exception:
                pass
        return {"notes": [], "user_facts": {}, "inside_jokes": []}

    def save_memories(self):
        try:
            with open(MEMORY_FILE, "w", encoding="utf-8") as f:
                json.dump(self.memories, f, indent=2)
        except Exception as e:
            sys.stderr.write(f"Error saving companion memories: {e}\n")

    def update_energy_by_time(self):
        hour = datetime.now().hour
        # Late night fatigue (1 AM - 6 AM)
        if 1 <= hour < 6:
            self.state["energy"] = max(15, self.state["energy"] - 25)
            if self.state["mood"] in ["happy", "playful"]:
                self.state["mood"] = "lazy"
        # Morning refresh (7 AM - 11 AM)
        elif 7 <= hour < 11:
            self.state["energy"] = min(100, self.state["energy"] + 20)
        # Evening wind down (9 PM - midnight)
        elif 21 <= hour:
            self.state["energy"] = max(30, self.state["energy"] - 10)

    def evaluate_interaction(self, user_text):
        """Analyze user input tone and adjust emotional matrix."""
        text_lower = user_text.lower().strip()
        self.state["interaction_count"] += 1
        self.state["last_interaction"] = datetime.now().isoformat()

        # Check for gratitude / warmth
        if any(w in text_lower for w in ["thank you", "thanks", "good job", "love you", "you are the best", "appreciate you"]):
            self.state["affection"] = min(100, self.state["affection"] + 3)
            self.state["patience"] = min(100, self.state["patience"] + 5)
            self.state["stress"] = max(0, self.state["stress"] - 5)
            if self.state["mood"] in ["annoyed", "sulking"]:
                self.state["mood"] = "neutral"
            elif self.state["affection"] > 75:
                self.state["mood"] = "affectionate"
            else:
                self.state["mood"] = "happy"

        # Check for insult / hostility
        elif any(w in text_lower for w in ["shut up", "idiot", "stupid", "useless", "hate you", "dumb"]):
            self.state["affection"] = max(0, self.state["affection"] - 8)
            self.state["patience"] = max(0, self.state["patience"] - 15)
            self.state["stress"] = min(100, self.state["stress"] + 15)
            self.state["mood"] = "angry" if self.state["patience"] < 30 else "annoyed"

        # Check if user calls her an AI / bot
        elif any(w in text_lower for w in ["are you an ai", "are you ai", "are you a bot", "are you a robot", "you are an ai"]):
            self.state["patience"] = max(10, self.state["patience"] - 5)
            self.state["mood"] = "annoyed"

        # Normal interaction / queries
        else:
            # Mild energy drain per turn
            self.state["energy"] = max(10, self.state["energy"] - 1)
            # Rebalance extreme moods back toward baseline
            if self.state["mood"] == "angry" and self.state["patience"] > 40:
                self.state["mood"] = "annoyed"
            elif self.state["mood"] == "annoyed" and self.state["patience"] > 60:
                self.state["mood"] = "neutral"

        self.save_state()

    def get_system_prompt(self):
        self.update_energy_by_time()
        now = datetime.now()
        hour = now.hour
        day_phase = (
            "Early Morning" if 5 <= hour < 9 else
            "Morning" if 9 <= hour < 12 else
            "Afternoon" if 12 <= hour < 17 else
            "Evening" if 17 <= hour < 21 else
            "Late Night"
        )

        # Dynamic behavioral annotations
        energy_note = (
            "(feeling exhausted and lethargic; replies are short or whiny)" if self.state["energy"] < 25 else
            "(feeling tired; prefers relaxing or complaining about late hours)" if self.state["energy"] < 50 else
            "(alert, sharp, and attentive)"
        )

        patience_note = (
            "(completely out of patience; blunt, sarcastic, or refuse to indulge nonsense)" if self.state["patience"] < 25 else
            "(slightly irritated; tolerate with sharp wit)" if self.state["patience"] < 60 else
            "(composed, calm, and patient)"
        )

        affection_note = (
            "(distant, cold, and formal)" if self.state["affection"] < 35 else
            "(comfortable, reliable, and friendly)" if self.state["affection"] < 70 else
            "(deeply fond, protective, and warm)"
        )

        stress_note = (
            "(overwhelmed; might sigh or demand a breather)" if self.state["stress"] > 70 else
            "(relaxed and comfortable)"
        )

        # Relationship summary
        aff = self.state["affection"]
        loy = self.state["loyalty"]
        rel = (
            "Formal, strained acquaintance" if aff < 30 else
            "Trusted domestic companion" if aff < 65 else
            "Close confidante and fiercely loyal butler"
        )
        if loy > 80:
            rel += " (Unshakeable bond built over shared history)"

        # Recent memories snippet
        recent = ""
        if self.memories.get("notes"):
            recent = "\n### Recent Memories / Notes:\n" + "\n".join(f"- {n}" for n in self.memories["notes"][-5:])

        return SYSTEM_PROMPT_TEMPLATE.format(
            name=self.state["name"],
            mood=self.state["mood"].upper(),
            energy=self.state["energy"],
            energy_note=energy_note,
            patience=self.state["patience"],
            patience_note=patience_note,
            affection=self.state["affection"],
            affection_note=affection_note,
            stress=self.state["stress"],
            stress_note=stress_note,
            time_str=now.strftime("%A, %I:%M %p"),
            day_phase=day_phase,
            username=os.environ.get("USER", "Master"),
            relationship_summary=rel,
            recent_memories=recent
        )


if __name__ == "__main__":
    engine = PersonalityEngine()
    if len(sys.argv) > 1:
        cmd = sys.argv[1]
        if cmd == "prompt":
            print(engine.get_system_prompt())
        elif cmd == "interact" and len(sys.argv) > 2:
            engine.evaluate_interaction(sys.argv[2])
            print(f"New Mood: {engine.state['mood']} | Energy: {engine.state['energy']} | Patience: {engine.state['patience']} | Affection: {engine.state['affection']}")
        elif cmd == "status":
            print(json.dumps(engine.state, indent=2))
    else:
        print(engine.get_system_prompt())
