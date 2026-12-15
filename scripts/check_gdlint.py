"""Run gdlint and reject findings above the checked-in per-file baseline."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path
from typing import Mapping


ROOT = Path(__file__).resolve().parents[1]
BASELINE_PATH = ROOT / ".gdlint-baseline.json"
EXPECTED_VERSION = "4.5.0"
FINDING_RE = re.compile(r"^(.*?):\d+: Error: .* \(([^()]+)\)$")


def baseline_regressions(
    current: Mapping[str, Mapping[str, int]], baseline: Mapping[str, Mapping[str, int]]
) -> list[str]:
    regressions: list[str] = []
    for path, rules in current.items():
        for rule, count in rules.items():
            allowed = int(baseline.get(path, {}).get(rule, 0))
            if count > allowed:
                regressions.append(f"{path}: {rule}: {count} findings (baseline {allowed})")
    return regressions


def main() -> int:
    version_result = subprocess.run(
        ["gdlint", "--version"], cwd=ROOT, text=True, capture_output=True
    )
    version = version_result.stdout.strip()
    if version_result.returncode or version != f"gdlint {EXPECTED_VERSION}":
        print(
            f"Expected gdlint {EXPECTED_VERSION}; install it with "
            f"'uv tool install gdtoolkit=={EXPECTED_VERSION}'.",
            file=sys.stderr,
        )
        return 2

    lint_result = subprocess.run(
        ["gdlint", "src", "tests"], cwd=ROOT, text=True, capture_output=True
    )
    output = lint_result.stdout + lint_result.stderr
    parser_failure_markers = (
        "No terminal matches",
        "Expected one of:",
        "Unexpected token",
        "UnexpectedCharacters",
        "UnexpectedInput",
        "Previous tokens:",
    )
    if any(marker in output for marker in parser_failure_markers):
        print("gdlint could not parse the project:", file=sys.stderr)
        print(output, file=sys.stderr)
        return 2

    current: dict[str, Counter[str]] = defaultdict(Counter)
    unparsed: list[str] = []
    for line in output.splitlines():
        match = FINDING_RE.match(line)
        if match:
            current[match.group(1)][match.group(2)] += 1
        elif ": Error:" in line:
            unparsed.append(line)

    baseline = json.loads(BASELINE_PATH.read_text(encoding="utf-8"))
    if baseline.get("tool_version") != EXPECTED_VERSION:
        print("gdlint baseline tool version does not match", file=sys.stderr)
        return 2

    regressions = baseline_regressions(current, baseline.get("findings", {}))

    if unparsed:
        print("Could not parse gdlint diagnostics:", file=sys.stderr)
        print("\n".join(unparsed), file=sys.stderr)
        return 2
    if regressions:
        print("gdlint findings exceed the baseline:", file=sys.stderr)
        print("\n".join(regressions), file=sys.stderr)
        return 1

    print("gdlint findings are within the per-file baseline")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
