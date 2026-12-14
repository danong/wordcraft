# Current handoff

Production uses **opportunity-v6**. Start with [rules](design.md), [source map](architecture.md#source-map) and [balance controls](architecture.md#balance-selection). The [paired results](opportunity.md) cover 837 campaigns including AIRCRAFT.

## Next playtest

The two-coin clear likely overcorrects. Compare production against `opportunity-v6:reward=1` on AIRCRAFT, JACKPOT and QUIZ. Watch for habitual rerolls, whether saving for a perk feels worthwhile and whether income caps are clear. Keep experiments isolated from official runs.

## Compatibility and verification

Ruleset 6 retires earlier campaign checkpoints, retaining the v4 container for recovery, player profiles, past results and official registrations. The UTC seed schedule is unchanged. Browser storage after initialization remains asynchronous.

Run focused command and scene tests and `make verify`. Use the upgrades browser scenario with screenshots for the buff picker and shop. Check both mouse and keyboard.
