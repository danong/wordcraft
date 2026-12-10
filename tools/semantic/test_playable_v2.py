"""Model-independent tests for rack enumeration and effective specialization."""
import json
from pathlib import Path
import tempfile
import unittest

from playable_v2 import playable_choices, playable_metrics, role_signatures


class PlayableTest(unittest.TestCase):
    def test_choice_is_multiset_and_includes_dictionary_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            dictionary = Path(tmp) / "dictionary.txt"
            dictionary.write_text("ARE\nART\nTAR\nTART\nRAT\nTAR\nAT\nR2D\n", encoding="utf-8")
            self.assertEqual(playable_choices(dictionary, {"one": "TARE", "two": "TART"}), {
                "one": ("ARE", "ART", "RAT", "TAR"),
                "two": ("ART", "RAT", "TAR", "TART"),
            })

    def test_detects_default_projectiles_and_power_only_upgrades(self):
        projectile = dict(trigger="periodic", targeting="nearest_enemy", delivery="projectile",
                          effects=["physical"], parameters=dict(critical=0, damage=[2.3, 0.84],
                                                                interval=0.95, reach=3.16))
        row = dict(word="TAR", score=5, tower=[projectile], upgrade=dict(power=[0.05, 0.008]))
        self.assertEqual(role_signatures(row), {"tower": None, "upgrade": None})
        projectile["parameters"]["critical"] = 0.2
        row["upgrade"]["modifiers"] = dict(critical=[0.02, 0.008])
        for role in ("tower", "upgrade"):
            self.assertIsNotNone(role_signatures(row)[role])

    def test_separates_vocab_exclusion_abstention_and_mechanical_generic(self):
        generic = dict(word="ARE", score=3, tower="generic", upgrade="generic")
        projectile = dict(trigger="periodic", targeting="nearest_enemy", delivery="projectile",
                          effects=["physical"])
        attack = dict(word="TAR", score=3, tower=[projectile], upgrade=dict(pierce=True))
        choices = {"rack": ("ARE", "TAR", "TART")}
        with tempfile.TemporaryDirectory() as tmp:
            legacy = Path(tmp) / "legacy.json"
            legacy.write_text(json.dumps(dict(words=[dict(word="ARE")])), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "exclusion reason"):
                playable_metrics(choices, dict(words=[generic, attack]), {}, legacy)
            report = playable_metrics(choices, dict(words=[generic, attack]),
                                      {"TART": "no ordinary WordNet sense"}, legacy)
        unique = report["unique"]
        self.assertEqual(unique["dictionary_only_legacy"], 2)
        self.assertEqual(unique["vocabulary_excluded"], {"no ordinary WordNet sense": 1})
        self.assertEqual(unique["roles"]["tower"]["classifier_abstained"], 1)
        self.assertEqual(unique["roles"]["tower"]["mechanically_generic"], 1)
        self.assertEqual(unique["roles"]["upgrade"]["effective_rate"], 0.3333)
        self.assertEqual(unique["roles"]["upgrade"]["effective_rate_among_classified"], 0.5)
        self.assertEqual(report["lengths"]["4"]["classified"], 0)


if __name__ == "__main__":
    unittest.main()
