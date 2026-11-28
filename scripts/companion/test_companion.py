#!/usr/bin/env python3
"""
test_companion.py - Automated Unit Test Suite for Ouroborus Companion AI Subsystem.
"""

import os
import sys
import json
import unittest
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

from personality_engine import PersonalityEngine
from voice_engine import VoiceEngine
from companion_daemon import CompanionDaemon, AgenticTools


class TestPersonalityEngine(unittest.TestCase):
    def setUp(self):
        self.engine = PersonalityEngine()

    def test_default_state(self):
        self.assertEqual(self.engine.state["name"], "Ava")
        self.assertIn("mood", self.engine.state)
        self.assertGreaterEqual(self.engine.state["loyalty"], 0)
        self.assertLessEqual(self.engine.state["loyalty"], 100)

    def test_praise_interaction(self):
        initial_aff = self.engine.state["affection"]
        self.engine.evaluate_interaction("Thank you Ava, you did an amazing job today!")
        self.assertGreaterEqual(self.engine.state["affection"], initial_aff)

    def test_insult_interaction(self):
        initial_pat = self.engine.state["patience"]
        self.engine.evaluate_interaction("You are so annoying and useless.")
        self.assertLessEqual(self.engine.state["patience"], initial_pat)

    def test_identity_prompt_humanity(self):
        prompt = self.engine.get_system_prompt()
        self.assertIn("You are 100% HUMAN", prompt)
        self.assertIn("Ava", prompt)


class TestVoiceEngine(unittest.TestCase):
    def setUp(self):
        self.voice = VoiceEngine()

    def test_viseme_mapping(self):
        visemes = self.voice.text_to_visemes("Hello Ava")
        self.assertTrue(len(visemes) > 0)
        v_types = {v["viseme"] for v in visemes}
        self.assertTrue(any(vt in ("aa", "ee", "ih", "oh", "ou") for vt in v_types))

    def test_timeline_monotonic(self):
        visemes = self.voice.text_to_visemes("Testing speech synthesis timeline.")
        for i in range(len(visemes) - 1):
            self.assertLess(visemes[i]["start_ms"], visemes[i+1]["start_ms"])


class TestAgenticTools(unittest.TestCase):
    def test_telemetry(self):
        stats = AgenticTools.get_system_telemetry()
        self.assertIn("ram_used_gb", stats)
        self.assertIn("ram_total_gb", stats)
        self.assertGreater(stats["ram_total_gb"], 0)

    def test_media_control_safe(self):
        # Even if playerctl isn't running, should return string gracefully without raising
        res = AgenticTools.media_control("status")
        self.assertIsInstance(res, str)


class TestCompanionDaemon(unittest.TestCase):
    def setUp(self):
        self.daemon = CompanionDaemon()

    def test_chat_response_schema(self):
        res = self.daemon.chat("Ping test")
        self.assertIn("speaker", res)
        self.assertIn("reply", res)
        self.assertIn("mood", res)
        self.assertIn("expression", res)
        self.assertIn("tools_used", res)

    def test_tool_intent_detection(self):
        res = self.daemon.chat("pause music")
        self.assertIn("Paused playback", res["reply"])
        self.assertTrue(any("Media" in t for t in res["tools_used"]))


if __name__ == "__main__":
    unittest.main()
