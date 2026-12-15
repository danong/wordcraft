import unittest

from check_gdlint import baseline_regressions


class BaselineRegressionTests(unittest.TestCase):
    def test_unchanged_and_reduced_findings_pass(self) -> None:
        baseline = {"src/example.gd": {"max-line-length": 2}}
        current = {"src/example.gd": {"max-line-length": 1}}
        self.assertEqual(baseline_regressions(current, baseline), [])

    def test_increased_findings_fail(self) -> None:
        baseline = {"src/example.gd": {"max-line-length": 1}}
        current = {"src/example.gd": {"max-line-length": 2}}
        self.assertEqual(
            baseline_regressions(current, baseline),
            ["src/example.gd: max-line-length: 2 findings (baseline 1)"],
        )

    def test_findings_in_new_files_or_rules_fail(self) -> None:
        baseline = {"src/example.gd": {"max-line-length": 1}}
        current = {
            "src/example.gd": {"max-line-length": 1, "max-returns": 1},
            "src/new_file.gd": {"max-line-length": 1},
        }
        self.assertEqual(
            baseline_regressions(current, baseline),
            [
                "src/example.gd: max-returns: 1 findings (baseline 0)",
                "src/new_file.gd: max-line-length: 1 findings (baseline 0)",
            ],
        )


if __name__ == "__main__":
    unittest.main()
