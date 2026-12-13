# Current handoff

Production uses **wordplay-v5** with escalation-v4 enemy pressure. Start with [rules](design.md), [source map](architecture.md#source-map) and [balance selection](architecture.md#balance-selection). See the [matched experiment and human checks](wordplay.md) and [180 campaigns](wordplay.tsv). Prices and strengths remain provisional.

## Next playtest

- Try AFTERIMAGE to test discovery, Crosswords and an early swap. Compare all three opening choices on FIRESTORMS.
- Investigate early losses on short maps, upgrade opportunity cost and whether players spend income on perks. Isolate buff choice and swap usage before tuning.
- Review smaller viewports. The Chromium checks use 1120×810. Run the upgrades scenario with screenshots to review buff selection, enchantment discovery and the tile shop.

## Compatibility

Gameplay ruleset 5 retires earlier ordinary and daily checkpoints. The v4 campaign container still supports reading older builds for discovery recovery. Profiles, completed results, official registrations and the UTC seed schedule remain intact. An already registered date remains used. Browser writes following initial registration are asynchronous.

Run focused command and scene suites, then `make verify`. Use `make composition-audit` for resolved mechanics and the [paired campaign sweep](wordplay.md#reproduce) for outcomes.
