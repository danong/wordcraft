# Current handoff

Production uses **tiers-v12** and Daily ruleset 13. New towers cost letters only. Hints cost 0, 2, 4, … Ink per campaign. 0.3.0-alpha uses current-format checkpoints and the production balance only. The existing tier report covers v8. See [rules](design.md), [architecture](architecture.md#application-lifecycle) and [tier results](tiers.md).
The runtime catalog ships word frequencies. Elemental attacks and board words use the elemental index. Results record tower counts.

Cloudflare builds skip lint explicitly in `scripts/build-cloudflare.sh`. Local test targets still run lint.

Speed cycles through ×1, ×2 and ×4. Speed is the only saved preference.

## Library prototype

The library opens on a full-bleed illustration with room names printed over the bays. Narrow viewports adapt the scene vertically to keep all three rooms visible. The primary campaign action sits on the foreground rug. Each room has three tiers with one optional choice per tier. All choices are available from the start. Archives contains Collection. The profile stores selections and each new ordinary campaign copies them into its checkpoint. Continue and Replay Seed retain those choices. Daily and the HEY tutorial use their own loadouts.

Workshop can relocate one tower during Build when equipped. Laboratory can let a triggered Conduct reaction jump to nearby dry enemies. The usual Conduct trigger, radius and jump cap still apply. Check nine-choice stacking against the tier panel before tuning. Record whether relocation and Conduct feel worth giving up their competing upgrades.

Use `make browser-local SCENARIO=library VIEWPORT=1120x810` or `VIEWPORT=390x844` to exercise the hub and saved loadout.

## Battlefield print

The live battlefield uses a tilt-only view, rounded channels and one directional ink body in three sizes. Regenerate the paper and 32 headings with a graphical renderer using `godot --script scripts/bake_ink.gd`. Check a crowded wave at Fit and maximum zoom, especially one-cell bends, junctions and crossing words.

Colored tower initials use two baked plates for ink and debossed relief. Regenerate with `godot --script scripts/bake_initials.gd` after changing the display face. Board words share a raised surface at crossings. Neutral scorch marks blocked terrain. Watercolor shows elemental affinity and friendly influence. Aura attacks send a transient ink ripple.

## Influence playtest

Check how often players reach affinity 4 and 9, whether they can distinguish attack reach from influence, and how stacked bonuses affect late waves. Stacking is intentionally uncapped. The first tuning pass is pending. See [rules](design.md#elemental-influence) and [implementation](architecture.md#elemental-influence).

## First-time tutorial

Settings → Reset profile clears the profile and current run, then returns to the welcome offer. It preserves the saved speed preference.
The library offers the three-wave HEY tutorial on a fresh profile. Replay from Settings. Next Challenge opens ordinary setup. The title reads the SemVer prerelease from application/config/version in project.godot (initially 0.1.0-alpha). Tutorial cues use a light map tint, score and initial highlights, and small marks beside controls. The guided portion ends in the second build phase, and wins count toward mastery. Check lifecycle and progression with `make test-game TEST=scene_test`. Capture the desktop and phone setup and opening build with `make browser-local SCENARIO=tutorial VIEWPORT=390x844 SCREENSHOT=build/tutorial-phone/result.png` after Web export. Use `1120x810` for desktop.

## Map controls

Use the touch browser scenario in portrait and landscape to check preview and confirmation. Desktop Fit uses the full width between HUD and tray. Close the floating catalog card to target a covered cell with the same draft and camera. Zoom and pan are local to the board. Desktop click commits on release, and left or middle drag pans. The scene fixture checks camera bounds, anchor retention and Fit. The elemental phone fixture checks cancellation and Fit.

## Illustration review

Build-phase pennants number the entrances. Combat keeps direction arrows and the open-book Core seal. Earlier campaigns share the ink creatures and use the status sheet for their additional effects. The top row of each plate capture shows these marks at reference and combat sizes.

Reaction plates use open pen strokes with localized washes and four small satellite drops. Check the fine strokes in Shatter and Overload at play size and keep Steam distinct from the field wash.

Run `godot --path . --script tests/capture_ink.gd` after import with a graphical display. Inspect `build/almanac.png` and `build/plate-00.png` through `plate-23.png` for pose, pigment, scale and transparency. Run `godot --path . --script tests/capture_reactions.gd` for the crowded Steam fixture, sale and recycling frames. These captures use fixed presentation phases. For actual gameplay timing use the browser playthrough.

## Illustrated combat and Ink

The elemental board uses vector ink creatures, pigment marks and twelve reaction illustrations. First reactions persist across runs and appear in Collection → Reactions and the completion list. Start previews the entire unspent rack, including an uncommitted draft. Sell stays above the draft and shows Sold after use. Closing the phone inspector returns to composition.

Run `make test-game TEST=elemental_test` for reaction records, profile restoration, sell and recycling, and the expanded phone rack through orientation changes. Check real touch input with `make browser-local SCENARIO=touch VIEWPORT=390x844` or `VIEWPORT=844x390` after Web export. One-handed reach and reaction recognition still need player feedback.

## Fresh racks

Wave refills and rerolls require five usable tiles across the top 1,000 ranked words. Fixed openings and expansions draw freely. All 70,000 sampled racks passed (seeds 0–9,999 for each capacity 10–16). At ten tiles, 82.69% passed on the first draw and racks averaged 4.23 vowels.

## Elemental gameplay

The preview index includes 47 hand-written glosses for words without WordNet readings, including SIM. Maintain these in `tools/semantic/preview_glosses.json`. Generation adds them after classifying elements. Combat and passive coverage use feathered pigment without outlines. Inspect or preview a tower for its exact range.

The index includes 70,564 preview definitions and 37,384 elemental assignments with short explanations across 79,758 playable words. The inspector shows the selected sense before discovery. Construction reveals the association in the inspector and dictionary. Among the 10,000 most frequent playable words, 5,447 are elemental, including 736 Ice and 674 Nature. Tray messages temporarily replace the perk strip without resizing the tray. The tray shows inline purchases in place of the wave recap.

Run `make test-game TEST=elemental_test` for delivery, reactions, resonance, Firestorm, word sales, inline purchases, wave recycling, restoration and mastery. The Web play scenario sells STORM after building FIRE. Rebuild the elemental index with `tools/semantic/.venv/bin/python tools/semantic/elements.py`.

## Earlier presentation notes

The static UI pass covers chapter focus, ruled registration fields, the shared battlefield and tray layout, and inspector. Completion receives typed progression changes. Check a first mastery against a repeat win and a daily result. Discoveries expand from the count. Defeat uses a separate score record.

The librarian’s desk pass shares printed head rules, warm stock, filed perk tabs and ruled records. Compare a saved victory in Statistics with its latest qualifying Mastery entry. On phones the discovery stamp shares the Close row, clear of the map. Check tile-edge upgrade marks against the board-word underline and compare the graph ruling in Build and Defend.

Routes share a merged band. Hover and placement share coverage fills with matching auras while keeping a precise range outline. Check short drafts and the inspector on desktop and the tray-sized phone inspector.

Primary actions use type and a short rule. Compare the same effect across Dictionary, inspector and range previews. FIRE with STORM exercises multiple pigments. Check the warm Defend header and routes against the quieter rack, including the return to Build.

Checked the desk pass with play and upgrades at 1120×810 and touch at 393×852. The prior pass reviewed 800×600 upgrades, 1600×900 play and both phone sizes in both orientations during the pass. A two-second headless Chromium sample counted 22 animation frames in the opening AFTERMAGE wave while another browser check was running. This is not comparable to the earlier CAT sample. Check dense later waves on hardware before drawing performance conclusions.

## Phone checks

Run the touch scenario at 393×852 and 412×915 and with the dimensions reversed. The browser harness reads the random rack and routes from IndexedDB, plays through touch events and checks for a recorded outcome. The outcome varies with the seed.

The desktop browser checks occasionally timed out entering a replacement seed without screenshots. Both play and upgrades passed with screenshot capture enabled.

Chromium emulation cannot validate Safari’s software keyboard, device cutouts, toolbar resizing, thermal performance or OS eviction. Check those on hardware, including Continue after backgrounding. The fitted map has no zoom. Check precise targeting on later 16×12 maps. Browser writes remain asynchronous.

## Next playtest

Start with Enter twice on a fresh profile. Check whether players understand the opening word after their first victory, find the newly unlocked passive and recognize the difference between the persistent passive and purchased perks. Try returning to an earlier tier, cancelling setup mid-campaign, and restarting a daily as practice.

Compare human difficulty with the automated results, especially the first three waves, the transition to larger boards and the value of alternate openings. Continue reviewing tower coverage and last-wave feedback at both speeds.

## Checkpoints and Ink

Continue requires campaign record version 6 and gameplay ruleset 13. Ink is earned by selling words and recycling unused letters. Completion receipts still reconcile results after interrupted writes. Browser persistence remains asynchronous.
