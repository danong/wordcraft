# Current handoff

Production uses **tiers-v10**. Ordinary v9 checkpoints retain their original draws. Daily attempts use the new ruleset. The existing tier report covers v8. See [rules](design.md), [architecture](architecture.md#application-lifecycle) and [tier results](tiers.md).
Cloudflare builds skip lint explicitly in `scripts/build-cloudflare.sh`. Local test targets still run lint.


## Fresh racks

Wave refills and rerolls require five usable tiles across the top 1,000 ranked words. Fixed openings and expansions draw freely. All 70,000 sampled racks passed (seeds 0–9,999 for each capacity 10–16). At ten tiles, 82.69% passed on the first draw and racks averaged 4.23 vowels. On the 64-seed tier panel the development policy won 33 runs under v10 and 34 under v9. Nine outcomes changed. Reproduce with `TIERS=1 godot --headless --path . --script tests/balance.gd -- development/tiers-v9 development/tiers-v10`.

## Elemental gameplay

The index includes 70,517 preview definitions and 37,384 elemental assignments with short explanations across 79,758 playable words. The inspector shows the selected sense before discovery. Construction reveals the association in the inspector and dictionary. Among the 10,000 most frequent playable words, 5,447 are elemental, including 736 Ice and 674 Nature. Tray messages temporarily replace the perk strip without resizing the tray. The tray shows Sell for eligible drafts and inline purchases in place of the wave recap.

Run `make test-game TEST=elemental_test` for delivery, reactions, resonance, Firestorm, word sales, inline purchases, wave recycling, restoration and mastery. The Web play scenario sells STORM after building FIRE. Rebuild the elemental index with `tools/semantic/.venv/bin/python tools/semantic/elements.py`.

## Earlier presentation notes

The static UI pass covers chapter focus, ruled registration fields, the shared battlefield and tray layout, and upgrade slips. Completion receives typed progression changes. Check a first mastery against a repeat win and a daily result. Discoveries expand from the count. Defeat uses a separate score record.

The librarian’s desk pass shares printed head rules, warm stock, filed perk tabs and ruled records. Compare a saved victory in Statistics with its latest qualifying Mastery entry. On phones the discovery stamp shares the Close row, clear of the map. Check tile-edge upgrade marks against the board-word underline and compare the graph ruling in Build and Defend.

Routes share a merged band. Hover and placement share coverage fills with matching auras while keeping a precise range outline. Check short drafts and scrolling upgrades on desktop and the tray-sized phone inspector.

Primary actions use type and a short rule. Compare the same effect across Dictionary, inspector and range previews. FIRE with STORM exercises multiple pigments. Check the warm Defend header and routes against the quieter rack, including the return to Build.

Checked the desk pass with play and upgrades at 1120×810 and touch at 393×852. The prior pass reviewed 800×600 upgrades, 1600×900 play and both phone sizes in both orientations during the pass. A two-second headless Chromium sample counted 22 animation frames in the opening AFTERMAGE wave while another browser check was running. This is not comparable to the earlier CAT sample. Check dense later waves on hardware before drawing performance conclusions.

## Phone checks

Run the touch scenario at 393×852 and 412×915 and with the dimensions reversed. The browser harness reads the random rack and routes from IndexedDB, plays through touch events and checks for a recorded outcome. The outcome varies with the seed.

The desktop browser checks occasionally timed out entering a replacement seed without screenshots. Both play and upgrades passed with screenshot capture enabled.

Chromium emulation cannot validate Safari’s software keyboard, device cutouts, toolbar resizing, thermal performance or OS eviction. Check those on hardware, including Continue after backgrounding. The fitted map has no zoom. Check precise targeting on later 16×12 maps. Browser writes remain asynchronous.

## Next playtest

Start with Enter twice on a fresh profile. Check whether players understand the opening word after their first victory, find the newly unlocked passive and recognize the difference between the persistent passive and purchased perks. Try returning to an earlier tier, cancelling setup mid-campaign, and restarting a daily as practice.

Compare human difficulty with the automated results, especially the first three waves, the transition to larger boards and the value of alternate openings. Continue reviewing tower coverage and last-wave feedback at both speeds.

## Compatibility

Ordinary v7 saves retain their balance and passive. Older daily checkpoints retire while registrations and results remain. Eligible victories in existing profiles count automatically. Browser persistence remains asynchronous. Use `make verify` and the upgrades scenario for shop and board input.
