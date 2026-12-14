# Current handoff

Production uses **development-v7**. Start with [rules](design.md), [source map](architecture.md#source-map) and [balance controls](architecture.md#balance-selection). See [the two-cycle review](development.md) for measured tradeoffs and commands.

## Next playtest

Try New Run with Enter twice, then Change word and back out before choosing a buff. Check that Continue preserves the previous campaign.

Switch windows or tabs during a wave. Combat remains active and manual pause stays available.

The sidebar now shows a passive last-wave summary and compact action hints.
Check merged attack and support coverage, individual ranges on hover, swarm paths and critical hits during crowded waves at both speeds. Repeat with reduced motion.

Both authorized balance cycles are complete. Get human feedback before further tuning. Check whether players recognize the free builds, understand the next coin charge, choose upgrades and use last-wave feedback. Long campaigns can still become safe early. Test DIAMOND and AIRCRAFT against shorter seeds.

## Compatibility and verification

Ruleset 7 retires earlier campaigns. The v4 container still supports discovery recovery. Profiles, past results, official registrations and UTC seed scheduling are unchanged. Browser saves after initialization remain asynchronous.

Use focused command and scene tests, then `make verify`. Use the upgrades scenario with screenshots for route and tower review.
