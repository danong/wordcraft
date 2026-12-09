import json
import unittest

from generate import (
    CONFIG_PATH, DEFAULT, DELIVERIES, EFFECTS, MODIFIERS, compatible, select_mechanics,
)


class ClassifierTest(unittest.TestCase):
    def test_low_confidence_is_ordinary(self):
        thresholds = json.loads(CONFIG_PATH.read_text())["selection"]["thresholds"]
        scores = dict.fromkeys((*EFFECTS, *DELIVERIES, *MODIFIERS), 0.14)
        scores["baseline"] = 0.21
        effects, delivery, modifier, decisions = select_mechanics(scores, thresholds)
        self.assertEqual((effects, delivery, modifier), DEFAULT)
        self.assertEqual(set(decisions.values()), {"fallback"})

    def test_unsupported_modifiers_are_rejected(self):
        self.assertFalse(compatible(["poison"], "beam", "spread"))
        self.assertFalse(compatible(["slow"], "projectile", "critical"))
        self.assertTrue(compatible(["poison", "physical"], "projectile", "spread"))


if __name__ == "__main__":
    unittest.main()
