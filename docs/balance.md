# First balance patch (v4 archive)

This report records retired balance rules. Its commands require the historical code. For current runs, see [balance experiments](development.md#reproduce).

**Keep the two-coin patch as the playtest reference. Compare a one-coin first reroll before raising late difficulty again.** With the patch, half the naive runs died on wave two. Neither active policy won a 3–5 wave map. Letting the first clear fund a reroll raised strategic wins from 12 to 21 while naive wins rose from 8 to 10. Even then all three 3-wave maps beat lookahead.

## Paired results

Each cell gives wins out of 30 and mean remaining core including zeros. The same seeds span 3–10 waves and 3–38 points. The final column measures the strategic advantage in wins.

| Configuration | Minimalist | Naive | Strategic | Advantage |
|---|---:|---:|---:|---:|
| Original | 28 / 15.1 | 30 / 19.7 | 30 / 19.8 | 0 |
| Difficulty alone | 0 / 0 | 21 / 5.3 | 27 / 7.3 | +6 |
| Production | 0 / 0 | 8 / 1.3 | 12 / 2.6 | +4 |
| Cheaper first roll | — | 10 / 1.8 | 21 / 4.9 | +11 |

Difficulty alone ended the entrance strategy. Changing the economy then cost naive play 13 more wins and strategic play 15. Production wins fell by 28, 22 and 18 respectively from original. Strategic won every naive victory plus ORANGE, DIAMOND, ELEPHANT and BLACKBERRY. This measures a bundle of build and spending decisions. The low upgrade rate gives little evidence about optimal upgrade play.

| Production subset | Naive wins | Strategic wins |
|---|---:|---:|
| 3–5 waves | 0/11 | 0/11 |
| 6–8 waves | 5/12 | 8/12 |
| 9–10 waves | 3/7 | 4/7 |
| Score below 12 | 3/12 | 5/12 |
| Score 12+ | 5/18 | 7/18 |
| Branching | 3/13 | 4/13 |
| Converging | 3/7 | 4/7 |
| Independent | 2/10 | 4/10 |

Length stands out. Short maps reach peak scaling with few refills. Score and topology overlap with length and the groups are small.

| Wave | Naive reached / first leak / lost | Strategic reached / first leak / lost |
|---|---:|---:|
| 1 | 30 / 26 / 0 | 30 / 23 / 0 |
| 2 | 30 / 2 / 15 | 30 / 3 / 6 |
| 3 | 15 / 0 / 4 | 24 / 0 / 5 |
| 4 | 11 / 0 / 2 | 19 / 1 / 4 |
| 5 | 9 / 0 / 0 | 15 / 0 / 1 |
| 6 | 9 / 1 / 1 | 14 / 1 / 2 |
| 7 | 8 / 0 / 0 | 11 / 0 / 0 |

No survivor leaked on waves 8–10. Only seven strategic runs reached wave eight. Across lengths, five of the 17 strategic runs reaching their own finale died there. Test a gentler opening or length-dependent progression on short maps separately from late scaling on long maps.

## Spending

Production means per campaign, including early defeats.

| Policy | Towers | Upgrades | Letters | Clear coins | Tower coins | Spent | Left | Rolls |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Minimalist | 5.2 | 0 | 16.8 | 1.7 | 13.5 | 0 | 15.2 | 0 |
| Naive without purchases | 7.4 | 0 | 23.5 | 2.5 | 37.6 | 0 | 40.1 | 0 |
| Naive | 14.0 | 0 | 44.6 | 3.3 | 40.7 | 4.2 | 39.8 | 2.1 |
| Strategic | 18.1 | 0.4 | 66.2 | 4.6 | 49.7 | 9.8 | 44.5 | 3.6 |

Rerolls matter. Naive won 2/30 without buying and 8/30 with buying. Only 16 naive runs bought any roll. Without tower income the first affordable roll comes after wave two. Median unspent coins were just 1 naive and 1.5 strategic. Only 15 strategic runs earned semantic income, yet JOURNEY alone finished with 356 coins. Income words existed on 235/264 strategic hands but appeared among hints on only 52.

Strategic ended 42/157 builds able to reroll and 34 able to expand. It never selected expansion in production and selected it twice across the cheaper runs. A one-wave evaluation misses future rack value. Test a forced first affordable expansion against continued rerolls on matched rich runs before repricing slots.

## Human checks

- **CAT and GIZMO** — Try surviving to the first guaranteed purchase. Record whether an early leak feels avoidable. GIZMO lost eight HP immediately even with lookahead.
- **STONE and QUIZ** — Repeat with `escalation-v4:first=1`. Strategic flipped both losses to wins. Check whether the wave-two choice is understandable.
- **ORANGE** — Compare first hints with deliberate placement. Strategic survived with one HP while naive died in the finale.
- **JOURNEY and ADVENTURE** — Try expansion versus repeated rolls. Check whether excess income and quiet late waves remove tension.

## Rules and controls

For seed length L, Scrabble score S and wave w starting at 1, let p = (w−1)/(L−1) and d = (S−3)/(S+15). Original count C = 4 + round(2d + p(7 + 0.6L + 5d)). Original HP scale H = 0.90 + 0.28d + p(1.45 + 0.9d). Apply the multipliers below to C and H. Round the final count to nearest, halves up. Enemy types, intervals, routes, terrain, draws and tower rules are unchanged for a given command sequence.

| Case and exact selector | Count | HP | Core | First reroll | Clear reward |
|---|---:|---:|---:|---:|---:|
| Original `original-v3` | C | H | 20 | 0 | 0 |
| Difficulty alone `escalation-v4:first=0:reward=0` | 1.5C | 3H(1 + 0.5p²) | 10 | 0 | 0 |
| Production `escalation-v4` | 1.5C | 3H(1 + 0.5p²) | 10 | 2 | 1 |
| Cheaper first roll `escalation-v4:first=1` | 1.5C | 3H(1 + 0.5p²) | 10 | 1 | 1 |

The previous flat 3× HP trial with 1.5× counts and 10 core yielded 2, 25 and 29 wins with the original economy. The quadratic term preserves that opening and raises the multiplier to 3.375× midway and 4.5× at the end. This targets late surplus damage while staying below the earlier 10× endpoint. All runs start with zero coins. Subsequent rerolls cost five. Expansion costs twelve up to sixteen slots.

## Policies and measurement

- Minimalist takes up to two first hints per build and weights the first six cells per entrance from six down to one. No purchases.
- Naive spends first hints until exhausted, rerolls once if affordable and repeats. On original rules this reproduces the free reroll. The `save` control skips that roll. Both place by route cells within 2.5 tiles, counting shared cells per route.
- Strategic restores each build snapshot and runs one real wave per plan. Try naive, shortest, longest, terrain, board words and alternating upgrades. When affordable also try a second reroll with naive or shortest. With paid first rolls add a buy-expansion-and-build plan when affordable. Keep highest HP, then fewest enemy-ticks, then first plan. Each plan gets 12 actions and 36,000 ticks. This optimistic player knows the next wave and obscure words but ignores future savings. It cannot combine every placement and purchase. Losing plans can favor quick defeat on the enemy-tick tie break.

The [campaign rows](balance.tsv) count selected actions only. Damage is core HP lost per attempted wave, pipe-separated and capped at remaining HP. First leak and defeat are one-based, zero when absent. Guaranteed income counts cleared waves including victory times the reward. Semantic income is the rest of whole coins credited. Unused opportunities count build phases ending with an affordable legal action of each type, even after an earlier purchase. They can overlap. Income racks and visible racks count initial and rerolled hands with a coin behavior anywhere or among hints respectively. Early losses shorten exposure. The fixed panel is paired and deliberately varied, with no population weighting.

## Reproduce

Use Bash from the repository root with Godot 4.7.1. Run directly after import to avoid the test wrapper's 60-second cap. Each argument runs all 30 seeds.

```bash
make import
export XDG_DATA_HOME="$PWD/build/xdg/data"
godot --headless --path . --script tests/balance.gd -- \
  {minimal,naive,strategic}/{original-v3,escalation-v4:first=0:reward=0,escalation-v4} \
  save/escalation-v4 > build/panel.log
godot --headless --path . --script tests/balance.gd -- \
  naive/escalation-v4 {naive,strategic}/escalation-v4:first=1 > build/price.log
diff <(grep '^ROW,naive/escalation-v4,' build/panel.log) \
     <(grep '^ROW,naive/escalation-v4,' build/price.log)
{ head -1 docs/balance.tsv
  grep '^ROW,' build/panel.log
  grep '^ROW,.*:first=1,' build/price.log
} | sed 's/^ROW,//' | tr ',' '\t' | cut -f1-24 > build/balance.tsv
diff docs/balance.tsv build/balance.tsv
```
