# Current handoff

Production runs **escalation-v4**. Start with the [rules](design.md), [source map](architecture.md#source-map) and [balance controls](architecture.md#balance-selection). The [first patch report](balance.md) contains the formulas, policies, paired results, human scenarios and reproduction commands. The [TSV](balance.tsv) contains 360 campaigns. Earlier experiments remain in revision `776545a4`.

## Next playtest

1. Compare the released two-coin first reroll with the one-coin experiment on STONE and QUIZ. Track the first leak and whether the player can buy before defeat. Give special attention to short campaigns.
2. Check whether players can recognize income opportunities and find useful purchases on rich runs. Compare early expansion with repeated rolls on JOURNEY.
3. Test late pressure separately on longer maps. The one-wave benchmark sees future combat and undervalues saving. Results on this panel are hypotheses for human testing.

Keep temporary comparisons isolated from production and official runs. No additional tuning has been applied from this sweep. Phone layouts still need human review.

## Compatibility and checks

Gameplay ruleset 4 retires earlier ordinary and daily checkpoints, including ruleset 3 saves using the current campaign file format. They remain on disk until replacement. Validated builds can still recover discoveries. Profiles, completed results, official registrations and the UTC seed schedule are unchanged. An already registered date remains used. Web saves after official initialization still depend on asynchronous browser storage.

Focused session, generator, persistence and scene suites passed. `make verify` passed headless tests, single-thread Web export and Chromium play at 1120×810. All 30 repeated naive production rows matched exactly. All 90 original campaigns reproduced prior outcomes, core, construction, upgrades, letters and coin totals.

Use `make composition-audit` for mechanic interactions, `make generation-report` for map coverage and the [campaign sweep](balance.md#reproduce) for balance. The audit measures changes to resolved mechanics. It cannot predict campaign outcomes.
