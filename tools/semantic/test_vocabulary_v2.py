"""Validate compatible capability pairs without lexical data or inference."""

from itertools import permutations
import json
from pathlib import Path
import unittest

from classifier_v2 import classify
from generate import validate


CONFIG = json.loads(Path(__file__).with_name("config_v2.json").read_text())


class VocabularyTest(unittest.TestCase):
    def test_profiles_for_every_compatible_pair_in_both_evidence_orders(self):
        capabilities = CONFIG["capabilities"]
        incompatible = {frozenset(pair) for pair in CONFIG["incompatible"]}
        for first, second in permutations(capabilities, 2):
            if (capabilities[first]["group"] == capabilities[second]["group"]
                    or frozenset((first, second)) in incompatible):
                continue
            with self.subTest(first=first, second=second):
                sense = dict(definition="Synthetic definition", evidence={
                    first: dict(strength=.97), second: dict(strength=.95),
                })
                record = dict(word="TEST", score=4, zipf=5, senses=[sense])
                catalog, traces = classify([record], CONFIG, CONFIG["floor"])
                self.assertEqual(traces["TEST"]["capabilities"], [first, second])
                validate(catalog)


if __name__ == "__main__":
    unittest.main()
