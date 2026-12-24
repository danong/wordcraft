# Opportunity v6 (archive)

This report records retired balance rules. Its commands require the historical code. For current runs, see [balance experiments](development.md#reproduce).

**Playtest the two-coin opening with a one-coin clear next.** The requested v6 default gives two for both. It eliminated early planner defeats and sharply reduced the impact of tower income, but even simple construction won 70%. Enemy schedules, core HP, reroll prices and other purchase prices are unchanged.

## Wins on the same 30 seeds

V5 starts at zero with one per clear, unlimited income and the full catalogue. V6 offers three unowned perks at a time. Limits are per tower and across the board per wave. Patron trades double yield for +1/+2 to positive limits in capped experiments. A dash means untested.

| Conditions | Naive | Shop | Planner | Income first | Alternating upgrades |
|---|---:|---:|---:|---:|---:|
| V5 | 9 | 10 | 15 | 9 | 2 |
| V5 with 2 opening and 2 per clear | 21 | 22 | — | — | — |
| V5 with limits 2/4 | 9 | 9 | — | — | — |
| Both changes, catalogue | 21 | 20 | — | — | — |
| V6 with limits 2/4 | 21 | 18 | 27 | 20 | 10 |
| V6 without tower payouts | 21 | 19 | 26 | 20 | 10 |
| V6 with limits 1/3 | 21 | 20 | 26 | — | — |
| V6 with one per clear | 14 | 17 | 23 | — | — |

- **Opening pressure.** Naive losses by wave two fell from 12 to zero. Planner losses by wave two fell from six to zero. Planner won nine of eleven short campaigns, up from one. Mean final core rose from 3.30 to 7.83 including defeats. Both 90% planner and 70% naive wins exceed the 50–70% and 25–45% targets. The 20 percentage point gap clears the 10 point differentiation goal.
- **Income dependence.** Only JACKPOT flipped to a planner defeat without tower payouts. The 3.3 point gain is within the 20 point goal. Planner hit a limit in 87 waves and its largest final balance fell from 317 to 11. Naive and income-first buy at most one reroll per build. Guaranteed funds alone cover that every wave, so their identical outcomes with payouts disabled are expected.
- **Choices.** Planner bought on the first build on every seed. Total spending fell from 587 to 532 coins, perks from 26 to 12. Seven purchases were Tempo, two each Edge and Orbit, one Focus. This reflects scripted preferences. Upgrades rose from 18 to 46 and formations from 21 to 32, with more surviving waves. Alternating upgrades still trails construction. Shop won two fewer with randomized offers than with the same capped economy and catalogue.
- **Next adjustment.** One per clear reduces naive wins to 47% and planner to 77%, still high. Compare saving versus immediately rerolling on QUIZ and JAZZ. Test whether Patron is appealing on JACKPOT. If repeated construction remains dominant, isolate first-reroll pricing before touching enemies.

## AIRCRAFT held out

The reported human win had 9 HP, 17 towers and no upgrades. The v5 planner won with 1 HP and earned 143 tower coins. V6 planner finished perfect with 37 towers, four upgrades and 12 tower coins. Disabling payouts still gave a perfect win with 33 towers and five upgrades. V6 naive also won with full HP and no upgrades. These are independent runs using Crosswords. The player’s exact rack decisions and buff are unknown. Replay this seed with both reward levels and record when another tower stops feeling necessary.

## Reproduce

[Campaign rows](opportunity.tsv) extend the [v5 metrics](wordplay.md) with first purchase build (one-based, zero if none), waves where any whole payout was clipped, and ordered perk IDs. Starting funds count toward spendable coins and stay outside earnings. All 90 comparable historical rows matched. Each of 27 policy/configuration pairs includes the 30 seeds and AIRCRAFT.

Use Bash and Godot 4.7.1. Policies take the first seeded buff. Naive, shop and one-wave planner retain the [v5 heuristics](wordplay.md). Purchases take the first available perk in Tempo, Focus, Edge, Fortune, Orbit, Embers, Echo, Script order. Income first substitutes the first available income word once for a naive hint. Alternating upgrades tries installation on odd zero-based actions. The no-payout control keeps semantic behaviors and allows future decisions to change with the balance.

```bash
make import
export XDG_DATA_HOME="$PWD/build/xdg/data" OPPORTUNITY=1
v=opportunity-v6
w=wordplay-v5
godot --headless --path . --script tests/balance.gd -- \
  {naive,shop}/{$w,$w:opening=2:reward=2,$w:producer=2:pool=4,$w:opening=2:reward=2:producer=2:pool=4,$v,$v:producer=0:pool=0,$v:producer=1:pool=3,$v:reward=1} \
  {income,upgrade}/{$w,$v,$v:producer=0:pool=0} \
  planner/{$w,$v,$v:producer=0:pool=0,$v:producer=1:pool=3,$v:reward=1} > build/opportunity.log
{ head -1 docs/opportunity.tsv
  grep '^ROW,' build/opportunity.log | cut -c5- | tr ',' '\t' | LC_ALL=C sort
} > build/opportunity.tsv
diff docs/opportunity.tsv build/opportunity.tsv
bash scripts/godot-local.sh godot --path . -- --seed-word=AIRCRAFT --balance=opportunity-v6:reward=1
```
