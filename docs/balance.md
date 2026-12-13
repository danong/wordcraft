# Initial campaign balance experiment

**Try mix in the next human playtest** alongside production on matched seeds. Multiply each generated wave's enemy count by 1.5 (round to nearest) and HP by 3, keep spawn intervals and speeds, and start with 10 core HP. This broke the two-tower-per-phase strategy on 28 maps while leaving 29 winnable by lookahead. Naive still won 25, so this is a first human calibration point. Use ramp as a harder comparison for experienced players. No production values changed.

## Paired campaign results

Each entry shows **wins out of 30 / mean HP remaining**, counting losses as zero. Subtract mean HP from starting core for mean leaks up to defeat. Arrows interpolate multipliers linearly across wave indices on top of generated HP. Dashes mark untested combinations.

| Case | Count × | HP × | Core | Minimalist | Naive | Strategic |
|---|---:|---:|---:|---:|---:|---:|
| base | 1 | 1 | 20 | 28 / 15.1 | 30 / 19.7 | 30 / 19.8 |
| core | 1 | 1 | 8 | 22 / 4.6 | 30 / 7.7 | — |
| count | 2 | 1 | 20 | 18 / 9.7 | 30 / 19.4 | — |
| hp | 1 | 2 | 20 | 19 / 6.8 | 30 / 19.5 | — |
| hard | 1 | 4 | 10 | 2 / 0.1 | 25 / 7.6 | 29 / 8.9 |
| mix | 1.5 | 3 | 10 | 2 / 0.2 | 25 / 7.2 | 29 / 8.9 |
| curve | 1 | 1.5 → 6 | 15 | 0 / 0 | 26 / 10.3 | — |
| middle | 1 | 1 → 8 | 15 | 0 / 0 | 24 / 7.7 | 25 / 9.6 |
| ramp | 1 | 2 → 10 | 12 | 0 / 0 | 13 / 3.2 | 18 / 5.2 |
| steep | 1 | 2 → 16 | 12 | 0 / 0 | 3 / 0.8 | — |

The baseline reproduces low pressure. Minimalist averaged 12 towers and 38 letters across a campaign, losing only GIZMO and PUZZLE. It keeps building, so this does not test stopping after two towers total. Naive averaged 30 towers and 96 letters and took **zero leaks on 28 maps**. None of the three isolated changes cost naive a win. More enemies at fixed spacing also give towers more firing time.

Both hard and mix turned four naive losses into strategic wins without reversing any wins. Mix produced slightly more naive leaks and uses less HP inflation. Strategic on mix averaged 29.2 towers, 0.6 upgrades and 106 letters versus naive's 28.3 towers, zero upgrades and 91 letters. Extra construction and purchases confound attribution to tactics.

## Economy

On naive baseline racks, a base tower with a direct `coins` effect was spellable on **368/392 (94%)** but appeared in the first four hints on **84/392 (21%)**. These are build starts and post-exchange racks, excluding partial racks after placements. This measures availability, including obscure words, without requiring the trigger to pay or the player to recognize it. Naive earned 28.6 coins per campaign on average, seven runs earned none, and all won without spending. Test surfacing one familiar income option before increasing supply.

On ramp, strategic won 18 versus naive’s 13 (seven gains, two reversals). With the two paid plans disabled, strategic still won 16, averaging 25 towers and 1.3 upgrades. Enabling spending rescued two seeds and lost none, with 40 purchases across 18 campaigns. Strategic earned 48.5 coins and spent 6.7 on average. This suggests some value under pressure, with substantial surplus. Test rack expansion separately.

## Next human checks

Compare mix on GIZMO and QUEEN (branching, rescued by lookahead), TRAMPOLINE (both lost) and TREE (both won). Check whether first-wave losses or long fights feel unfair. On ramp, naive won 3/13 branching versus 6/7 converging campaigns. Repeat on a fresh panel matched by score and length before tuning topology. Test a gentler late ramp between middle and ramp with core fixed to isolate the HP effect.

## Method and limits

The fixed panel covers 3–10 waves, scores 3–38, 10 independent, 7 converging and 13 branching maps. It deliberately includes difficult spellings and is too small to estimate population win rates. Same seeds start each comparison. Commands change subsequent draws. Totals include only selected plans and stop at defeat, so shorter runs have fewer earning opportunities.

- Minimalist uses the first frequency-ranked hint up to twice per build. It weights the first six cells of each route from six down to one. No rerolls.
- Naive takes first hints to exhaustion, exchanges once for free and repeats. Both policies place on the highest scoring open site within a nominal 2.5-cell radius of route cells. Naive counts every route cell equally, including shared segments per route. Neither upgrades.
- Strategic restores the same build checkpoint for six plans, plus two when affordable. Try naive, shortest, longest, enhanced terrain, completing a board word, or alternating placements with upgrades on high-coverage towers. Terrain and word previews scan up to 12 ranked sites. Two variants add one paid reroll to naive or shortest. Each plan gets at most 12 actions and one production wave at 60 Hz with a 36,000-tick safety cap. Keep most core HP, then fewest accumulated enemy-ticks to favor faster kills, then first plan. This optimistic player sees outcomes and obscure words. It cannot plan savings, expand racks or guarantee future wins.

## Reproduction

Run from the repository root with the production corpus and Godot 4.7.1. Use direct Godot for the long sweep because the local test wrapper limits scripts to 60 seconds.

```bash
make test
godot --headless --path . --script tests/balance.gd -- \
  {minimal,naive}/{base,core,count,hp,hard,mix,curve,middle,ramp,steep} \
  strategic/{base,hard,mix,middle,ramp} free/ramp > build/balance.log
```

Each `ROW,` line after the prefix follows the [per-campaign TSV](balance.tsv) column order with commas. Pass fewer policy/case arguments for a focused comparison. Purchases count paid exchanges. The free variant disables paid plans.
