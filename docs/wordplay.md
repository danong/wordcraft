# Wordplay v5 playtest (archive)

This report records retired balance rules. Its commands require the historical code. For current runs, see [balance experiments](development.md#reproduce).

Keep the escalation enemies for human testing. **The planner won 15/30, up from 12/30 on v4.** Most of the gain was already present with the first offered buff and semantic boards. Adding shop plans flipped three wins in and two out. Only one of the eleven 3–5 wave seeds survived under each of the three strongest v5 policies, and each policy won a different short seed.

## Paired campaigns

Each row uses the same 30 seeds. Core is mean final HP including defeats. Early losses occurred by the end of wave two. Actions and coins are totals across campaigns, so longer survival increases exposure.

| Rules and policy | Wins | Core | Early losses | Towers | Words formed | Upgrades | Coins spent |
|---|---:|---:|---:|---:|---:|---:|---:|
| v4 naive | 8 | 1.27 | 15 | 419 | 10 | 0 | 126 |
| v4 strategic | 12 | 2.63 | 6 | 544 | 25 | 12 | 295 |
| v5 naive | 9 | 1.77 | 12 | 450 | 10 | 0 | 140 |
| v5 strategic | 14 | 3.17 | 7 | 540 | 7 | 12 | 292 |
| v5 shop | 10 | 2.37 | 7 | 520 | 38 | 0 | 553 |
| v5 planner | 15 | 3.30 | 6 | 603 | 21 | 18 | 587 |

- **Differentiation** grew modestly. Lookahead led construction by four wins on v4 and five on v5 with or without shop access. Shop beat planner on BOX and ORANGE. The planner preferred immediate kills and sometimes left a worse next rack.
- **Word formation** fell under unchanged lookahead. The planner recovered to 21 formations on 11 seeds, still below 25 on v4. Deliberately chasing words yielded 38 on 17 seeds. Upgrade use rose to 18 on eight planner seeds. These counts offer little evidence yet that players should prioritize enchantments over lane coverage.
- **Spending** roughly doubled between v5 strategic and planner. Planner selected 52 swaps across 20 runs, 13 wildcards across four and 26 perks across twelve. Shop selected 95 swaps, two wildcards and 31 perks. The first clear can pay for a swap. Wildcards compete with a cheaper reroll and require space. Planner still ended with a median nine coins and 1,490 total. Income remains uneven and surplus coins remain common.

## Conditions and limitations

Both presets use rounded 1.5× enemy counts, 3× original HP multiplied by (1 + 0.5 × progress²), 10 core, 2 then 5 per reroll, 12 per expansion and one coin per clear. No overrides. V4 uses the [old bonuses and policies](balance.md). V5 uses [semantic contributions and passives](design.md#board-enchantments), 1 per swap, 3 per wildcard and perks at 5/10/15/20.

Naive and strategic retain the [original heuristics](balance.md). All v5 runs take the first seeded buff. Shop follows naive with a preference for forming a word within the top 12 free cells. Each phase it buys at most one perk in Tempo, Focus, Edge, Fortune order. When stuck it tries a swap to complete a three-letter word or a wildcard on two tiles before rerolling. Planner adds up to three plans to strategic when funded, covering shop, wildcard rescue and perk-first construction. All plans stop at 12 actions. Lookahead maximizes next-wave core then minimizes cumulative live enemies over fixed ticks. It sees actual combat and cannot value future options. No policy deliberately engineers a particular semantic word. The shop comparison bundles placement, purchases and changing rack draws. Buff selection and board potency need separate controls.

## Human checks

1. **AFTERIMAGE** with Crosswords. Place AGE, FIRE, TAM across the top left. Inspect FIRE's extra beam from AFT. After wave one, try swapping the first A to B and compare saving for a reroll.
2. **AIR** with Patron. Planner won with three wildcards. Test whether players can find income and recognize when to spend into an empty slot.
3. **ORANGE** with Workshop. Shop won while planner lost. Compare using the first coin to finish a tower against saving letters for an upgrade.
4. **FIRESTORMS** offers Crosswords, Shorthand and Workshop. Compare the same opening under each, then repeat on a short seed. Next automated test should pair all three offers per seed and isolate swapping from board preference before repricing anything.

## Reproduce

Use Bash and Godot 4.7.1. The [180 rows](wordplay.tsv) extend the [previous columns](balance.md#reproduce) with buff, formations, swaps, wildcards and perk count. Formations count newly completed axes at placement, including words later displaced. Only chosen plans count. All 60 v4 rows match their historical columns.

```bash
make import
export XDG_DATA_HOME="$PWD/build/xdg/data"
godot --headless --path . --script tests/balance.gd -- \
  {naive,strategic}/escalation-v4 {naive,strategic,shop,planner}/wordplay-v5 > build/wordplay.log
{ head -1 docs/wordplay.tsv
  grep '^ROW,' build/wordplay.log | cut -c5- | tr ',' '\t'
} > build/wordplay.tsv
diff docs/wordplay.tsv build/wordplay.tsv
```
