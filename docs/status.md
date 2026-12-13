# Project status

Wordcraft ships the production V2 semantic catalog and a 79,758-word playable dictionary. The offline classifier uses a 0.30 plausibility floor and selects one WordNet sense for both the tower and its weaker or adapted upgrade. Words without an eligible sense and roles that fall back still play with a standard projectile or power upgrade. See the [rules](design.md) and [offline generation instructions](../tools/semantic/README.md).

## Level configuration

The authored campaign remains a validated regression fixture and can be launched with `make run AUTHORED=1`. A level defines dimensions, routes, per-wave spawn timing and enemy tuning, starting core HP, opening letters, and the seed. Multiple exits share one core health pool. Restart reuses the same definition and loaded corpus.

The alternate fixture covers an 8×13 board with three distinct exits and a two-wave campaign. The rendered desktop capture is at `build/alternate-level.png`. Regenerate it with `WORDCRAFT_ALT_SCREENSHOT=build/alternate-level.png godot --path . --resolution 1120x810 --script tests/scene_test.gd`.

## UI refinement

The inspector shows current values and compares fully discovered configurations inline. It lists each selected tower’s board-word bonuses. Clicking a tower applies a valid draft to its first open slot; selection can be cleared with Escape or by clicking the board. Fixture screenshots cover selection, upgrade previews, occupancy, and enchantments.


Tower names now appear on the board, completed word connections are subdued, and the inspector presents compact stats and upgrade slots with contextual mechanic details. Further playtesting should assess dense multi-behavior configurations and long tower names.

## Playtest

Run `make run` for the desktop game. For the Web build, run `make web`, then `make serve` and open `http://127.0.0.1:8060/web/`. Run `make verify` for headless tests, export, and Chromium with a temporary server. Run `make corpus` to regenerate the catalog with cached offline resources.

## Application lifecycle

Standard launch opens a panel-free main menu with a spaced wordmark and Scrabble letter scores, a prominent New run action, and a separate Settings group. Daily Challenge, Dictionary, and Statistics open dedicated screens. Continue retains the in-memory campaign during the same launch. After a reload, Continue opens the last build checkpoint and rewinds an in-progress wave. New run opens seed selection and confirms replacement on Begin. Restart confirms before resetting an unfinished campaign to the same level. Victory and defeat offer replay and navigation. The shared corpus loads once. Default speed and reduced motion persist independently of campaigns. Active defense pauses on browser focus loss or when the tab becomes hidden.

## Word-seeded generation

The seed screen generates deterministic 3–10 letter campaigns. Seeded routes, terrain, waves, rack draws, and combat each have their own stream. Enhanced tiles apply permanent cell bonuses. Known placement and upgrade previews show the configuration after terrain, board words and incoming support. See the [gameplay rules](design.md#word-seeded-campaigns) and [generation formulas](architecture.md#word-seeded-levels).

## Production corpus

- 70,517 semantic rows. The 9,241 words without an ordinary WordNet sense remain playable. Each role specializes for 54,546 words, with 15,971 classifier fallbacks and 25,212 total generic words per role.
- 39 capabilities produce 617 distinct tower signatures and 585 upgrade signatures. The fixed playable racks yield specialization for 477 of 661 choices (72.2%) in each role, with 110 classifier fallbacks and 74 vocabulary exclusions.
- Generation took 183 seconds in the existing CPU environment with a partially populated cache. The catalog is 24.3 MiB and the compressed Web game pack is 2.9 MiB.

## Verification

- Local persistence passed `make test-game TEST=persistence_test` and `make verify` on Godot 4.7.1. The focused suite compares resumed and uninterrupted fixed-tick traces and covers recovery, autosave boundaries, settings independence, and fixture isolation. Chromium verifies durable records and campaign recovery on the single-thread Web export.

- `make verify` passed all headless suites, the Web export, and Chromium startup, placement, and wave start at 1120×810. The alternate desktop capture showed all entrances and exits and fit above the rack.

- `make verify SCENARIO=upgrades` passed all headless suites and the Chromium startup, placement, and upgrade scenario at 1120×810. The largest Web asset is 9.7 MiB, within the 25 MiB limit. [Cloudflare Pages limits](https://developers.cloudflare.com/pages/platform/limits/#file-size)

- Authored fixtures cover catalog validation, generic and specialized upgrades, multi-behavior combat, income, support, purchases, previews, and restart. Production coverage exercises catalog loading, placement, upgrades, rack rescue, and seeded replay. The ten-wave victory replay uses the authored opening.
- Known upgrade previews group changes by behavior. Restart resets the campaign, coins, and rack capacity and retains profile discoveries.

The campaign browser smoke covers the main menu, seed entry, placement, upgrade, pause, settings, and Continue. Chromium checks the committed IndexedDB files, reloads the same origin to restore a tower with an upgrade and both settings, reloads during defense to recover the pre-wave build, and verifies that a confirmed replacement persists. The default scenario also switches tabs during defense and checks that returning requires explicit resumption. The main menu, pause overlay, and settings captures were reviewed at 1120×810. Use `make verify SCREENSHOT=build/lifecycle-review/final.png` to capture these screens. The scene suite checks phase and navigation separately, including fixed ticks, confirmation, and retention across repeated transitions.

### Milestone 9b generation report

`make verify` passed the headless suites, single-thread Web export, and Chromium startup, placement, and wave start on the authored campaign. The focused generator and scene suites cover deterministic definitions, route and terrain constraints, development seed selection, placement, round-robin spawning, fixed ticks, and restart. The generation sweep sampled 64 playable words per length across each length’s Scrabble score distribution.

| Metric | Result |
| --- | --- |
| Topologies | 159 independent (31.1%), 153 converging (29.9%), 200 branching (39.1%) |
| Complete route transitions, min / mean / max | 12 / 18.4 / 32 |
| Road coverage, min / mean / max | 9.9% / 26.4% / 45.0% of board |
| Blocked coverage, min / mean / max | 4.5% / 7.6% / 15.4% of non-road cells |
| Enhanced tiles, min / mean / max | 2 / 5.3 / 9 |
| Maps retried | 131 of 512 (25.6%), 189 additional attempts |
| Fallbacks | 0 of 512 (0.0%) |

`make generation-report` writes `build/generation-report.txt` and `build/generated-maps.png`. The 12-map contact sheet covers each board size and topology at varied scores. The 1120×810 desktop capture from `make generation-screenshot` shows GIZMO’s single entrance, split marker, two core exits, blocks, and enhanced tile labels in `build/generated-main.png`.

### Procedural campaign playtest follow-up

The 512-word generation sweep reused the same length and score sample as Milestone 9b. Counts use unique undirected route edges, so a shared trunk counts once. Intervening sites are unique buildable cells one tile from each of two parallel road edges. The regenerated contact sheet covers 12 representative boards across the four size tiers and three topologies.

| Metric | Before | After |
| --- | --- | --- |
| Adjacent parallel edge pairs per map, mean / max | 1.6 / 13 | 0.5 / 4 |
| Longest adjacent stretch per map, mean / max | 1.0 / 7 | 0.4 / 2 |
| Buildable intervening cells per map, mean / max | 3.9 / 18 | 4.1 / 20 |
| Complete route transitions, min / mean / max | 12 / 18.4 / 32 | 12 / 18.1 / 31 |
| Independent / converging / branching | 159 / 153 / 200 | 175 / 169 / 168 |
| Retried maps and additional attempts | 131 maps, 189 attempts | 118 maps, 153 attempts |
| Fallbacks | 0 | 0 |

The rack probe used the production corpus with FIRE, GIZMO, FIRESTORMS, TRAMPOLINE, ASSESSMENT, RAT, QUIZZICAL, and STONE. For each seed it spent one playable word per refill for 20 refills, selecting zero-based index `(step × 17) % word_count` from the rack-signature search results, with specialist eligibility on alternating refills. It then performed 20 exchanges per seed. The counts record rescues and specialist offers that actually inserted letters.

| Event | Before | After |
| --- | --- | --- |
| Refills requiring rescue | 13 / 160 | 1 / 160 |
| Eligible refills with specialist insertion | 80 / 80 | 80 / 80 |
| Exchanges requiring rescue | 0 / 160 | 0 / 160 |
| Exchanges with specialist insertion | 160 / 160 | 160 / 160 |

The focused tests cover spacing within and between routes, protected build sites, natural refill before rescue, specialist placement, preview additions and removals, and confirmation in build, defense, victory, and defeat. The authored replay wins with 18 core HP after the refill change. `make verify SCREENSHOT=build/campaign-review/final.png` passed the headless suites, single-thread Web export, and Chromium campaign flow. The map contact sheet and rendered upgrade preview, range tooltip, and confirmation dialog were reviewed.

## Player profile and progression

Construction discovers tower and upgrade roles together. Installation can discover the upgrade first, and forming a board word discovers its separate role. Existing tower discoveries unlock their upgrades on load. Undiscovered drafts retain eligibility cues and withhold mechanics. Unknown board enchantments suppress the prospective configuration and range while keeping the formation visible. Installation and construction immediately reveal the effective configuration. Dictionary shows discovered roles and their mechanics with search, filters and paging. Tooltip text explains direct effects and leaves cross-effect interactions to combat observation. Statistics derives campaign totals and recent results from the profile. The campaign outcome screen shows newly discovered roles for the attempt.

Compatible upgrades such as AIR on AIR or LEE on AIR strengthen the base effect in combat and show one stat group.

The scene and persistence suites cover withheld terrain, support and range, slot replacement, role isolation, immediate reveal, and identical fixed-tick outcomes and RNG across knowledge states. Chromium discovery captures show unknown composition and placement, known placement after reload, upgrade preview and installation, and an undiscovered board-word formation. Regenerate them with `make verify SCENARIO=upgrades SCREENSHOT=build/discovery-review/final.png`.

Checkpoint v2 includes a stable attempt ID. The v1 reader preserves the original build payload. Independent completion recovery files protect staged results when a later campaign replaces the active checkpoint. Web recovery still depends on asynchronous IndexedDB sync. Statistics offers a confirmed reset for an unreadable or unsupported profile.

`make verify SCREENSHOT=build/profile-review/final.png` passed. Chromium placed towers, installed an upgrade, completed a campaign, and checked the persisted collection and history after reload. The empty and populated Dictionary and Statistics screens and the outcome overlay were reviewed.

## Known limitations

The floor favors discovery, so some associations will feel loose. The fixed rack sample measures opportunities for specialization. Campaign balance with generated mechanics and phone layouts still need playtesting.


Daily Challenge uses the UTC date, a fixed playable seed pool, and ruleset 3. Historical results retain their original ruleset identifiers. Official starts require a saved checkpoint and profile registration, with an IndexedDB readback on the web. A later reload can still rewind unsynced gameplay or campaign replacement. Campaign completion shares the result and daily identity through the clipboard or selectable text. Chromium exercises official start, reload, resume, completion, and practice using the same exported application as ordinary campaign verification.

## Pre-balance mechanical consolidation

Production and authored catalog fixtures use one V2 loader and one upgrade definition. The resolver applies modifiers, composes matching behaviors, derives direct and on-hit attachments, applies terrain, then calculates nonrecursive incoming support. Compatible contributions strengthen the retained activation without cadence normalization. Distinct triggers, targeting, delivery, conditions, persistent fields and fixed-distance displacement keep independent execution. See [upgrade composition](design.md#upgrade-composition).

Save schema 4 keys cooldowns by behavior identity. Gameplay ruleset 3 replaces earlier stacking semantics. Ordinary schema 1–3 checkpoints without installed upgrades can migrate. Upgraded ordinary checkpoints and prior-ruleset dailies retain their files and show new-run feedback. Settings, results and registrations retain their versions and history. Startup fills missing role discoveries from validated committed builds, including builds retired from play. Recovered records use a null discovery time when the profile has no timestamp. A failed checkpoint replacement keeps the current run available.

### Production composition audit

`make composition-audit` writes `build/composition-audit.txt` with representative words and context counts. The audit read 70,517 production profiles, grouped 630 shapes, and sampled 1,608 profiles across low, middle and high Scrabble scores. It resolved over 32,000 configurations and checked 278 equivalent different-word contributions, self-upgrades, mixed sets, slot permutations, effect values and shared definitions. Session commands exercise preview/commit agreement, replacement, support, cooldown identity and checkpoint restoration. Combat probes verify reinforced AIR, control impact with lightning, and one poison application per launch up to the runtime cap. The terrain and authored combat suites cover conditional secondaries, displacement, status caps, income and support.

All sampled upgrades changed an observable mechanic in the representative single-upgrade contexts. Some changed only contextual power on a given recipient. For example, NUN's Pierce has no recipient on AIR, ENS's radius bonus has no radius parameter on an aura, and TEE's critical bonus has no physical roll on ICE. On the MINT, COACH and THIEF contexts, 530, 581 and 581 contextual profiles respectively matched power alone. Those are context limitations to consider during balance. Production has no on-hit contributions in this generation, so that path is covered by canonical authored fixtures.

The desktop inspector was reviewed at 1120×810. AIR on AIR showed one damage change from 2.7 to 4.1 at 0.8 s, and STONE on AIR showed a separate field. The captures are in `build/composition-review/`.

The audit is a mechanical regression probe. It samples signatures and compares effects and parameters. It does not estimate campaign win rate, damage over intermittent target windows, the impact of more concentrated damage on armor and overkill, or how often control-duration caps flatten upgrades. Those remain balance questions. A cache-only production rebuild emitted a byte-identical catalog with the existing vocabulary, classifier thresholds and semantic associations.

`make verify SCREENSHOT=build/composition-review/final.png` passed the headless suites, Web export and Chromium campaign flow, including durable build recovery, replacement, completion and official daily participation.

Physical attachments on control attacks now show both the direct hit and retained control impact in the inspector. The focused combat test verifies both values against an armored target.

## Initial balance experiments

The [balance report](balance.md) compares fixed-seed headless campaigns using production commands and combat. The [results](balance.tsv) include per-campaign economy and income visibility. Run `godot --headless --path . --script tests/balance.gd -- minimal/base naive/base` for a baseline. The proposed human test uses the experimental mix case. Production balance and saved levels are unchanged.
