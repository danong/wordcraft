# Tier balance · v8

The opening is winnable with sparse construction. The development policy wins all 24 runs at lengths 3–5 and 11 of 24 at lengths 8–10. Longer openings still vary in value. These are deterministic bot comparisons on a small panel used for tuning. Human win rates remain unknown.

## Paired results

Each cell counts victories on eight identical challenge seeds per length. The [64-seed panel](tiers.tsv) contains final core HP including zeros. It extends the [v7 benchmark](development.md) with 34 dictionary samples. V7 takes the first seeded buff. V8 equips Shorthand with challenge letters unless specified.

| Policy | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | Wins / 64 | Mean HP |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Minimal v7 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0% | 0.0 |
| Minimal v8 | 6 | 5 | 1 | 1 | 1 | 0 | 0 | 0 | 22% | 1.5 |
| Naive v7 | 1 | 0 | 0 | 1 | 5 | 4 | 6 | 5 | 34% | 2.9 |
| Naive v8 | 8 | 8 | 6 | 6 | 7 | 4 | 3 | 1 | 67% | 6.2 |
| Development v7 | 3 | 2 | 0 | 5 | 6 | 4 | 6 | 7 | 52% | 3.9 |
| Development v8 | 8 | 8 | 8 | 7 | 6 | 4 | 4 | 3 | 75% | 6.5 |
| V8 Workshop | 8 | 8 | 6 | 7 | 6 | 2 | 3 | 4 | 69% | 5.8 |
| V8 Ballistics | 8 | 8 | 5 | 7 | 5 | 2 | 2 | 2 | 61% | 5.0 |
| V8 fixed opening | 8 | 8 | 8 | 7 | 7 | 3 | 4 | 2 | 73% | 6.6 |

Minimal builds at most twice per phase near entrances without rerolls. Naive builds at high coverage using hints. Development upgrades after free placements. The last three rows change one loadout choice for development. Workshop gained one victory and lost five against Shorthand. Ballistics lost nine. Fixing the opening to the first panel word of each length gained one and lost two, with eight unchanged controls. The policy favors short words and does not adapt placement to extra range. These results compare specific strategies, without ranking the passives for all players.

## Calibration

Let tier fraction `t = (length − 3) / 7` and wave progress `p = index / (length − 1)`. The [original schedule](architecture.md#word-seeded-levels) now uses `0.48t + 0.16d` in place of score difficulty `d`. Multiply v7 health scaling by `0.26 + 1.36t + 0.38t²p + 0.21 max(0, length − 8)`. Board generation, rack and combat streams are unchanged. The final term reduced development wins on lengths 9–10 from 10 to 7 of 16. Monitor the larger board transition and the advantage of short-word builds.

## Reproduce

After `make import`, run in Bash with Godot 4.7.1. The command takes several minutes. Match the seed and policy to the table and compare field seven of each ROW line.

```bash
XDG_DATA_HOME="$PWD/build/xdg/data" TIERS=1 godot --headless --path . --script tests/balance.gd -- \
  {minimal,naive,development}/{development-v7,tiers-v8} \
  development/tiers-v8@{Workshop,Ballistics,Shorthand@first} >build/tiers.log
```
