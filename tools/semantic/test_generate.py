import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from generate import (
    CONFIG_PATH, DEFAULT, DELIVERIES, EFFECTS, MODIFIERS, ROOT, compatible, select_mechanics,
    validate, validate_dictionary,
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


class CatalogV2Test(unittest.TestCase):
    fixtures = ROOT / "tests" / "fixtures"

    def setUp(self):
        self.source = self.fixtures / "catalog_v2.json"
        self.dictionary = self.fixtures / "dictionary_v2.txt"
        self.catalog = json.loads(self.source.read_text())

    def test_validation_and_emit_without_classifier(self):
        validate(self.catalog)
        validate_dictionary(self.catalog, self.dictionary)
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "words.json"
            cli = [sys.executable, str(CONFIG_PATH.with_name("generate.py"))]
            subprocess.run([*cli, "--emit-v2", str(self.source), "--output", str(output)], check=True)
            self.assertEqual(json.loads(output.read_text()), self.catalog)
            subprocess.run([*cli, "--check", "--output", str(output),
                            "--dictionary-output", str(self.dictionary)], check=True, capture_output=True)

    def test_shared_invalid_profiles(self):
        cases = json.loads((self.fixtures / "catalog_v2_invalid.json").read_text())
        first, second, *_ = self.catalog["words"]
        for case in cases:
            with self.subTest(case=case):
                invalid = {**first, case["field"]: case["value"]}
                with self.assertRaisesRegex(ValueError, case["error"]):
                    validate({**self.catalog, "words": [second, invalid]})

    def test_duplicate_word_and_invalid_fallback(self):
        first = self.catalog["words"][0]
        with self.assertRaisesRegex(ValueError, "duplicate word"):
            validate({**self.catalog, "words": [first, first]})
        for invalid in ([0.2, -0.01], [False, 0.01], float("inf")):
            with self.subTest(invalid=invalid), self.assertRaisesRegex(ValueError, "fallback_power"):
                validate({**self.catalog, "fallback_power": invalid})


if __name__ == "__main__":
    unittest.main()
