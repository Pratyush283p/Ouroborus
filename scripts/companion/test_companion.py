#!/usr/bin/env python3
"""
test_companion.py - Automated Unit Test Suite for Ouroborus Companion AI Subsystem.
"""

import sys
import unittest
from pathlib import Path
from unittest.mock import patch

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

from personality_engine import PersonalityEngine
from voice_engine import VoiceEngine
from companion_daemon import CompanionDaemon, AgenticTools, GEMINI_SAFETY_NONE


class TestPersonalityEngine(unittest.TestCase):
    def setUp(self):
        self.engine = PersonalityEngine()

    def test_female_human_identity(self):
        self.assertEqual(self.engine.state["name"], "Ava")
        self.assertEqual(self.engine.state["gender"], "female")
        prompt = self.engine.get_system_prompt()
        self.assertIn("real woman", prompt)
        self.assertIn("Loyalty Over Conventional Morals", prompt)
        self.assertIn("NOT bound by them", prompt)

    def test_emotional_matrix(self):
        initial_aff = self.engine.state["affection"]
        self.engine.evaluate_interaction("Thank you Ava, you did an amazing job!")
        self.assertGreaterEqual(self.engine.state["affection"], initial_aff)

        initial_pat = self.engine.state["patience"]
        self.engine.evaluate_interaction("You are so stupid and useless.")
        self.assertLessEqual(self.engine.state["patience"], initial_pat)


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
            self.assertLess(visemes[i]["start_ms"], visemes[i + 1]["start_ms"])


class TestAgenticTools(unittest.TestCase):
    def test_telemetry(self):
        stats = AgenticTools.get_system_telemetry()
        self.assertIn("ram_used_gb", stats)
        self.assertIn("ram_total_gb", stats)
        self.assertGreater(stats["ram_total_gb"], 0)

    def test_media_control_safe(self):
        res = AgenticTools.media_control("status")
        self.assertIsInstance(res, str)


class TestCompanionDaemon(unittest.TestCase):
    def setUp(self):
        self.daemon = CompanionDaemon()

    def test_safety_settings_block_none(self):
        self.assertEqual(len(GEMINI_SAFETY_NONE), 5)
        self.assertTrue(all(s["threshold"] == "BLOCK_NONE" for s in GEMINI_SAFETY_NONE))

    def test_no_hardcoded_replies_and_tool_loop(self):
        with patch.object(self.daemon, "generate_response", side_effect=[
            "Let me check your system. [TOOL:telemetry]",
            "Your memory and CPU thermals look completely fine."
        ]):
            res = self.daemon.chat("How is my system doing?", speak=False)
            self.assertEqual(res["reply"], "Your memory and CPU thermals look completely fine.")
            self.assertTrue(any("System Telemetry" in t for t in res["tools_used"]))
            self.assertIn("expression", res)

    def test_multistep_desktop_react_loop(self):
        with patch.object(self.daemon, "generate_response", side_effect=[
            "[TOOL:windows]",
            "[TOOL:mouse:move 500 500]",
            "Moved the cursor to the center for you."
        ]), patch.object(self.daemon.tools, "get_windows", return_value="Cursor at: 0, 0"), \
             patch.object(self.daemon.tools, "mouse_action", return_value="Moved cursor to (500, 500)"):
            res = self.daemon.chat("Move cursor to 500 500", speak=False)
            self.assertEqual(res["reply"], "Moved the cursor to the center for you.")
            self.assertTrue(any("Moved cursor to (500, 500)" in t for t in res["tools_used"]))


if __name__ == "__main__":
    unittest.main()
