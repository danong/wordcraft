# Development v7 · two-cycle review

**Selected the first cycle’s construction and upgrade comparison.** It gives the advanced planner 23 wins and construction alone nine on the same 30 seeds. The higher planner target arrived after the second sweep. I interpreted it as 70–85%. Both full patches fell short. No additional tuning followed.

## What changed

Four opening builds, then two per phase, cost letters alone. Extra placements cost one coin each. Each occupied upgrade slot adds 20% power on top of its semantic contribution. V6 enemies and two-coin clear rewards stay in production. [Rules](design.md#building-and-reviewing-a-wave) describe the last-wave display.

| Wins / 30 | Construction only | Expansion | Development | Planner |
|---|---:|---:|---:|---:|
| V6 | 21 | 21 | 5 | 25 |
| One coin per clear | 14 | 14 | 5 | — |
| Build fee only | 9 | 14 | 5 | — |
| Slot power only | 21 | 21 | 14 | — |
| Fee and slot power **selected** | 9 | 18 | 14 | 23 |
| Cycle 1 full | 4 | 7 | 5 | 12 |
| Cycle 2 full | 7 | 12 | 11 | 16 |

Cycle 1 full added a one-coin clear and multiplied enemy HP by 1 + 0.25 × normalized progress³. Cycle 2 retained one coin per clear, increased recurring free builds to three and reduced the extra cubic factor to 0.10. Short planner wins recovered from 1/11 to 3/11, still below the selected 7/11. Planner wins without tower payouts were 9 and 12 respectively. The fee alone gave the biggest construction change. Slot power lifted dedicated development from 5 to 14. Even with both changes, building until funds run out and then upgrading remains a strong simple strategy.

## Selected results

- **Differentiation.** Planner 77%, naive 30%. On 6–10 waves, 16/19 versus 9/19. The gaps exceed the 15 and 10 percentage point targets. Planner beat expansion by five wins. No planner defeat by wave two. Opening enemy parameters remain identical, though spending and upgrades can change wave one.
- **Development.** All 23 planner wins used upgrades, above the 70% goal. Median winning board fell from 29 to 21 towers, inside the 12–22 target. Across all runs, upgrades rose from 67 to 249 and build fees consumed 131 coins. Formations fell from 41 to 18 and perks from 13 to seven. The planner prioritizes immediate combat. Long-term saving and deliberately forming words remain underexplored.
- **Pressure still misses.** 14/16 long planner victories leaked nothing in the last half (rounded down), versus 15/17 on v6. Target below 60%. Median furthest final-wave progress in planner wins rose from 61% to 72% and median leading damage share from 14% to 19%. Enemies get farther, yet many long runs remain safe.
- **Income.** Disabling all tower payouts reduced wins to 19/30, a 13-point gap within the 20-point goal. Both won 16 long campaigns. Income remains particularly valuable on shorter maps.

## Human checks

AIRCRAFT was held out. The selected planner finished with 10 HP, 24 towers and 17 upgrades. Cycle 2 lost on wave eight. Compare against the original human 17-tower, zero-upgrade victory. On DIAMOND, inspect route pressure on a crowded board. Try FIRESTORMS under different buffs, JACKPOT with and without early income, QUIZ for the opening, ELEPHANT for late tension and AFTERIMAGE for enchantment placement. Ask when players felt safe enough to stop building.

## Reproduce

The [rows](development.tsv) extend [v6](opportunity.md) with construction spend, furthest normalized progress and leading tower share of effective damage in the last attempted wave. Only selected plans count. Each setup includes AIRCRAFT in addition to the original 30. The production planner replay duplicates the selected comparison for verification. Keep those rows separate.

Naive takes the top hint at maximum coverage and stops at an unaffordable placement. Expansion falls back to upgrading when blocked. Development upgrades high-coverage occupied cells once free builds run out. The planner includes development in place of the longest-word plan and allows upgrade fallback on blocked alternatives. It keeps the same one-wave HP and enemy-time objective and 12-plan ceiling. This change explains why the v6 planner benchmark differs from the previous report. All choose the first offered buff. The panel is small and the planner has perfect next-wave information.

Run in Bash with Godot 4.7.1. Both experimental settings are spelled out against the published preset.

```bash
make import
export OPPORTUNITY=1 DEVELOPMENT=1 XDG_DATA_HOME="$PWD/build/xdg/data"
v=opportunity-v6
a=development-v7:reward=1:late=0.25
b=development-v7:reward=1:free_builds=3:late=0.1
godot --headless --path . --script tests/balance.gd -- \
 {naive,expansion,development}/{$v,$v:reward=1,$v:fee=1,$v:slot_power=0.2,$v:fee=1:slot_power=0.2,$a,$b} \
 planner/{$v,$v:fee=1:slot_power=0.2,$a,$a:pool=0,$b,$b:pool=0,development-v7,development-v7:pool=0} >build/development.log
{ head -1 docs/development.tsv
  grep '^ROW,' build/development.log | cut -c5- | tr ',' '\t' | LC_ALL=C sort
} >build/development.tsv
diff docs/development.tsv build/development.tsv
```
