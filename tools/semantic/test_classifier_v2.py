"""Synthetic sense and adaptation tests, with no model or lexical resources."""
import importlib.util
import json
import tempfile
from pathlib import Path
import unittest

from classifier_v2 import adapt, classify
from generate import validate
from pipeline_v2 import evidence_strength

CONFIG = json.loads(Path(__file__).with_name("config_v2.json").read_text())


def record(*sense_scores):
    return dict(word="FIRE", score=7, zipf=5, senses=[
        dict(definition=f"synthetic sense {index}", evidence={
            name: dict(strength=score) for name, score in scores.items()
        }) for index, scores in enumerate(sense_scores)
    ])


class SenseClassifierTest(unittest.TestCase):
    def classify(self, *scores):
        catalog, traces = classify([record(*scores)], CONFIG, .46)
        validate(catalog)
        return catalog["words"][0], traces["FIRE"]

    def test_never_merges_different_senses(self):
        row, trace = self.classify(dict(burn=.61, field=.6), dict(pull=.60, income=.59))
        self.assertEqual(row["selected_sense"], 0)
        self.assertEqual(trace["capabilities"], ["burn", "field"])
        self.assertEqual(row["tower"][0]["delivery"], "field")
        self.assertEqual(row["upgrade"]["behaviors"][0]["effects"], ["burn"])
        self.assertEqual(row["upgrade"]["behaviors"][0]["delivery"], "field")

    def test_floor_and_independent_fallback(self):
        row, _ = self.classify(dict(burn=.45), dict(poison=.45))
        self.assertEqual((row["tower"], row["upgrade"]), ("generic", "generic"))
        self.assertEqual(row["selected_sense"], 0)
        row, _ = self.classify(dict(swarm=.8))
        self.assertEqual(row["upgrade"]["behaviors"][0]["delivery"], "swarm")
        role_specific = dict(CONFIG, capabilities={"legacy": dict(
            kind="upgrade_modifier", value="radius", group="scale")})
        catalog, _ = classify([record(dict(legacy=.8))], role_specific, .46)
        self.assertEqual(catalog["words"][0]["tower"], "generic")

    def test_ties_and_incompatibility_are_deterministic(self):
        scores = dict(field=.65, pierce=.65)
        a = self.classify(scores, dict(pull=.65))
        b = self.classify(dict(reversed(list(scores.items()))), dict(pull=.65))
        self.assertEqual(a, b)
        self.assertEqual(a[1]["capabilities"], ["field"])

    def test_utility_upgrade_is_weaker_and_score_scaled(self):
        for name, parameter in (("income", "coin_amount"), ("tempo_support", "intensity")):
            tower, upgrade, roles = adapt([name], CONFIG)
            base, slope = tower[0]["parameters"][parameter]
            extra, extra_slope = upgrade["behaviors"][0]["parameters"][parameter]
            self.assertGreater(extra_slope, 0)
            for score in (3, 30):
                self.assertGreater(base + slope * score, extra + extra_slope * score)
            self.assertEqual(roles["tower"], roles["upgrade"])

    def test_every_mapping_emits_valid_profiles(self):
        for name in CONFIG["capabilities"]:
            with self.subTest(name=name):
                self.classify({name: .95})

    def test_contagion_has_a_carrier_without_duplicate_poison(self):
        row, _ = self.classify(dict(contagion=.71, poison=.70))
        self.assertEqual(set(row["tower"][0]["effects"]), {"contagion", "poison"})
        self.assertEqual({item["effect"] for item in row["upgrade"]["effects"]}, {"contagion", "poison"})

    def test_area_and_projectile_leave_effectively_specialized_towers(self):
        from playable_v2 import role_signatures

        for name in ("projectile", "area"):
            with self.subTest(name=name):
                row, _ = self.classify({name: .95})
                self.assertIsNotNone(role_signatures(row)["tower"])

    def test_area_adapts_to_tower_centered_attacks(self):
        row, trace = self.classify(dict(area=.85, aura=.8))
        self.assertEqual(trace["capabilities"], ["area", "aura"])
        self.assertIn("reach", row["tower"][0]["parameters"])
        self.assertIn("reach", row["upgrade"]["modifiers"])

    def test_contextual_upgrade_still_contributes_utility_power(self):
        row, _ = self.classify(dict(precision=.8))
        self.assertLess(row["upgrade"]["power"][0], CONFIG["strength"]["fallback_power"][0])
        self.assertIn("critical", row["upgrade"]["modifiers"])

    def test_forced_movement_is_a_slower_independent_attack(self):
        for name in ("pull", "rewind", "knockback"):
            with self.subTest(name=name):
                row, _ = self.classify({name: .95})
                self.assertNotIn("effects", row["upgrade"])
                secondary, = row["upgrade"]["behaviors"]
                self.assertEqual(secondary["effects"], row["tower"][0]["effects"])
                self.assertGreater(secondary["parameters"]["interval"], 0.95)

    def test_secondary_floor_requires_separate_support_but_no_winning_margin(self):
        config = dict(CONFIG, secondary_floor=.52)
        catalog, traces = classify([record(dict(burn=.505, pull=.502))], config, .46)
        validate(catalog)
        self.assertEqual(traces["FIRE"]["capabilities"], ["burn"])


class EvidenceTest(unittest.TestCase):
    def test_complementary_signals_and_contrasts(self):
        policy = dict(relative_weight=.15, contrast_weight=.4)
        bare = evidence_strength(.3, .2, .2, 0, policy)
        self.assertGreater(bare, .3)
        self.assertGreater(evidence_strength(.3, .2, .2, .25, policy), bare)
        self.assertLess(evidence_strength(.3, .4, .2, 0, policy), bare)
        self.assertEqual(evidence_strength(.3, .4, .2, .25, None), .3)


@unittest.skipUnless(importlib.util.find_spec("numpy"), "embedding cache requires NumPy")
class EmbeddingCacheTest(unittest.TestCase):
    def test_reuses_sense_vectors_when_prototypes_change(self):
        from pipeline_v2 import embeddings

        calls = []

        def factory(model, offline):
            def encode(texts):
                calls.append(texts)
                return [[1.0, 0.0] for _ in texts]
            return encode

        model = {"id": "synthetic", "revision": "a"}
        with tempfile.TemporaryDirectory() as directory:
            cache = Path(directory) / "vectors.sqlite3"
            embeddings(["sense", "prototype"], model, True, cache, factory)
            embeddings(["sense", "prototype edited"], model, True, cache, factory)
            embeddings(["sense"], dict(model, revision="b"), True, cache, factory)
        self.assertEqual(calls, [["sense", "prototype"], ["prototype edited"], ["sense"]])


if __name__ == "__main__":
    unittest.main()
