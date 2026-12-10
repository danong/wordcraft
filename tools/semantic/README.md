# Offline semantic catalog

## V2 authoring and validation

V2 profiles can be generated or authored. The Python CLI emits authored data
and checks either source with the standard library and no model inference.

```sh
python3 tools/semantic/generate.py --emit-v2 tests/fixtures/catalog_v2.json --output /tmp/wordcraft-v2.json
python3 tools/semantic/generate.py --check --output /tmp/wordcraft-v2.json --dictionary-output tests/fixtures/dictionary_v2.txt
```

The root contains `version: 2`, `fallback_power`, and a nonempty `words` array.
Each row has a unique uppercase ASCII `word` of at least three letters,
its exact Scrabble `score`, nonempty `definitions`, a zero-based
`selected_sense` index, and both `tower` and `upgrade`. The optional `zipf`
rank in 0–8 is for rack suggestions. Both profiles describe the same selected
sense. Supply a sorted playable dictionary that includes every semantic
row when running `--check`.

`tower` is an array of behaviors or `"generic"` for the standard
physical projectile. `upgrade` is an object or `"generic"` for the
catalog's fallback power. Choose generic independently for either role.
Words in the dictionary without a row get both generic profiles.

### Behaviors

A behavior requires `trigger`, `targeting`, and an ordered `effects` array
with unique entries. Fields depend on the combination below. The
`parameters` object holds the listed values.

| Trigger | Targeting | Effects and fields |
| --- | --- | --- |
| `periodic` | `nearest_enemy` | Combat effects. Requires `delivery` from `projectile`, `aura`, `beam`, `pulse`, `field`, `swarm`, and `chain`. |
| `periodic` | `none` | `coins`. Requires `coin_amount` and `interval`. |
| `on_attack`, `on_kill`, `on_wave_clear` | `none` | `coins`. Requires `coin_amount`. Attack pays per launch and kill pays for source credit. |
| `on_kill` | `nearby_death` | `coins`. Requires `coin_amount` and `radius`. Pays for deaths in range, regardless of source. |
| `passive` | `nearby_allies` | Any of `attack_rate`, `damage_boost`, `range_boost`, `behavior_rate`. Requires `radius` and `intensity`. |
| `on_hit` | `hit_target`, `nearby_enemies`, `impact_area` | Combat effects except `knockback`, `pull`, and `rewind`. Physical is only supported in `impact_area`. |

Combat effects are `physical`, `lightning`, `poison`, `burn`, `bleed`,
`volatile`, `slow`, `stun`, `chill`, `wet`, `oil`, `vulnerability`,
`sunder`, `root`, `contagion`, `pull`, `rewind`, and `knockback`.
Projectiles can set `pierce: true` and define a single nested `on_hit`
behavior. Upgrades can also list `on_hit` behaviors. Secondaries run once
per matching projectile batch. `hit_target` affects surviving direct
targets, `nearby_enemies` excludes the primary target, and `impact_area`
includes any survivors around the primary impact. Either area targeting
requires `radius`. The optional `condition` is `always` by default or
`primary_already_poisoned`, tested before the primary hit. A base profile
with an attack or credited-kill listener must include an attack.

### Parameters and upgrades

Numbers may be written as `[base, per_point]` to evaluate
`base + per_point × score` at load time. Values must be finite and positive
after evaluation, except `critical` is a probability in 0–1 and power
can be zero. Both fallback power coefficients must be nonnegative.
Omitted attack parameters use the delivery and score defaults.

| Parameter | Meaning and applicability |
| --- | --- |
| `damage` | Direct impact, knockback strength, or the reduced impact of a control-only attack. On hit, the multiplier of parent damage, required for physical or lightning. |
| `interval` | Seconds between periodic executions. Faster rates stop shortening the interval at 0.12 seconds. |
| `reach` | Attack targeting distance in cells, also the extent of aura attacks. |
| `radius` | Area radius or chain jump distance in cells for pulse, field, chain, allied support, nearby kills, and area secondaries. |
| `duration` | Status duration in seconds before effect-specific adjustments. On hit, a multiplier of the parent duration. |
| `intensity` | Base rate for poison, burn and bleed, blast strength input for volatile, or fractional allied support bonus. On hit, a multiplier of parent intensity. |
| `critical` | Physical attack critical chance. |
| `coin_amount` | Coins per event before fractional earnings accumulate. |

A specialized upgrade has one or more contributions from these fields.

- `power` is an optional fractional bonus, defaulting to zero. Power
  adds across slots and scales attack damage and intensity, income, and
  support strength. `fallback_power` supplies the same bonus for generic
  upgrades. Both values are authored in the catalog.
- `modifiers` maps parameter names to positive bonuses. Sum each bonus
  across upgrades. Multiply by 1 plus the sum, divide intervals by that
  factor, and add critical bonuses as percentage points before clamping
  to 100%. `pierce: true` applies to every projectile.
- `effects` contains objects with an `effect` and optional `parameters`.
  These attach to all delivered attacks. Factors multiply the parent
  attack's stats and default to 1. Set `damage` for lightning, `duration`
  for statuses, and `intensity` for poison, burn, bleed, or volatile.
  Repeated effects on one attack execute once with the highest resolved
  damage, duration, and intensity independently.
- `behaviors` adds independent attacks, coin, or support behaviors or
  attaches on-hit behaviors to compatible projectiles. Added attacks
  derive their defaults from the upgrade word's score.

Modifiers apply across all compatible base and added behaviors. Upgrade
contributions are resolved in spelling order, so changing slots does
not change execution order. A projectile executes its base attachment
before attachments from upgrades. Attachments with identical targeting,
condition, ordered effects, and resolved parameters execute once per
projectile batch.

See the [V2 fixture](../../tests/fixtures/catalog_v2.json) for SNIPER's
range modifier, VOLCANO's field and on-hit splash, MINT's periodic income,
COACH's support, and independent generic profiles.

## V2 generation and evaluation

Run these commands from the repository root with the existing CPU environment
and cached resources. The sample input doubles as its sorted playable dictionary.

```sh
semantic=tools/semantic/.venv/bin/python
generator=tools/semantic/generate.py
sample=tests/fixtures/catalog_v2_generated.json
word_list=tests/fixtures/dictionary_v2_generated.txt
"$semantic" "$generator" --generate-v2 "$word_list" --output "$sample" --offline
python3 "$generator" --check --output "$sample" --dictionary-output "$word_list"
"$semantic" "$generator" --inspect-v2 VOLCANO --offline --report /tmp/wordcraft-v2-trace.json
"$semantic" "$generator" --sweep-v2 tools/semantic/sweep_words_v2.txt --offline --report /tmp/wordcraft-v2-sweep.json
"$semantic" "$generator" --evaluate-v2 tools/semantic/evaluation_v2.json --offline --report /tmp/wordcraft-v2-evaluation.json
make test-catalog
make test-game TEST=catalog_v2_test
```

Generation accepts one word per line, checks pinned ESDB tier 60 membership,
and requires an alternate output path. Generation, inspection, and evaluation
use all ordinary WordNet senses. The classifier embeds each sense's synonyms
and gloss and compares them with reusable gameplay prototypes. Direct synset
anchors and one-hop WordNet relationships can contribute separate lexical
evidence. Each capability uses the strongest of its lexical and embedding
signals. The classifier keeps compatible capabilities above the plausibility
floor within one sense, then ranks the resulting interpretations by strongest
evidence. WordNet order breaks ties. Both roles adapt the same bundle, with
independent fallback when a role cannot express a contribution.

Use `--v2-config PATH` to change the plausibility floor, capability-specific
floor offsets, sweep floors, mapping, and strength coefficients in
[config_v2.json](config_v2.json). The SQLite cache under `.cache/semantic-v2`
keys normalized vectors by pinned model identity, encoding format and exact
input text. Changing thresholds or coefficients reuses every vector.
Changing a prototype encodes only the new text. Inspection prints the top
evidence per displayed candidate and writes the full trace with `--report`.

### Measured trade-offs

The sweep uses a fixed 160-word sample drawn with seed 42 from shipped playable,
tier-60 words of at most ten letters with ordinary WordNet senses and Zipf ≥ 3.
It excludes both evaluation splits. These rates describe that sample.
Specialization means the role emitted a custom profile. Tower signatures count
distinct trigger, delivery, effects, piercing and parameter shapes.
Mean evidence averages the selected capability scores. Alignment counts
dual-specialized rows whose two roles express a shared capability.

| Floor | Tower specialized / fallback | Upgrade specialized / fallback | Capabilities | Tower signatures | Mean evidence | Aligned / dual |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| 0.38 | 26.9% / 73.1% | 26.2% / 73.8% | 27 | 27 | 0.455 | 42 / 42 |
| 0.42 | 16.9% / 83.1% | 16.2% / 83.8% | 20 | 19 | 0.479 | 26 / 26 |
| 0.46 | 8.8% / 91.2% | 8.1% / 91.9% | 12 | 11 | 0.526 | 13 / 13 |
| 0.50 | 5.0% / 95.0% | 5.0% / 95.0% | 7 | 7 | 0.562 | 8 / 8 |
| 0.54 | 3.1% / 96.9% | 3.1% / 96.9% | 5 | 5 | 0.590 | 5 / 5 |

The default of 0.42 uses the sweep trade-off. It retains 20 capabilities
at a higher mean evidence strength than 0.38. Increasing it to 0.46
roughly halves specialization in this sample.

The fixed rubric accepted 8/9 development words and 18/24 held-out words.
Development fallback was 0/9 per role and held-out fallback was 9/24 per
role. The selected sense supplied above-floor evidence for all emitted
capabilities, and all 24 dual-specialized rows in the combined evaluation
shared a capability across roles. This structural check is separate from
rubric acceptance. The pipeline gave both VENOM and TOXIN poison, and both
FROST and GLACIER chill. All four ordinary controls stayed generic.
FURNACE, QUICKSAND, WAGES, SWIFT and CURRENT fell back where the rubric
expected specialization. EXPLOSIVE and DETONATION picked up an additional
impact capability outside their allowed bundles.

## V1 classification

The generator reads the pinned ESDB `rel-2026.02.25` American and British ordinary word lists, unions the frozen legacy vocabulary, and writes sorted `data/dictionary.txt`. The default tier is size 60; size 70 expands only the playable dictionary. Semantic candidates always come from tier 60, so changing `DICTIONARY_SIZE` does not change generated mechanics. It emits 3,500 Zipf-ranked semantic rows plus 98 curated rows by default. The existing 598 rows are frozen in `baseline.json` and retain their mechanics and selected senses; the three explicit overrides take precedence.

Each semantic row uses up to three ordinary WordNet 3.0 senses, a wordfreq 3.1.1 Zipf frequency and CPU embeddings from the pinned `sentence-transformers/all-MiniLM-L6-v2` revision. New semantic candidates must be lowercase ordinary entries of 3–10 ASCII letters; legacy entries are retained as compatibility exceptions. The exact model revision is in `config.json`.

## Reproduce

Use Python 3.11.16 and uv 0.12.9. The project and `uv.lock` pin the Python dependency graph and CPU-only PyTorch source. With an existing `tools/semantic/.venv`, use its interpreter directly to reuse installed dependencies and cached assets.

```sh
make test-catalog
tools/semantic/.venv/bin/python tools/semantic/generate.py --inspect BLIZZARD --offline
make corpus CORPUS_FLAGS=--offline
```

For a first-time setup, run `make semantic-sync` and then `tools/semantic/.venv/bin/python -m nltk.downloader wordnet`. With mise-managed uv, use `make semantic-sync UV='mise exec uv@0.12.9 -- uv'`. The sync target defaults to the writable project cache `.cache/uv`. ESDB uses `.cache/esdb`, and WordNet and Hugging Face reuse their usual cache locations. Run the generator online once to fill missing ESDB and embedding caches.

Use `DICTIONARY_SIZE=70` for the broader ESDB dictionary. `SEMANTIC_WORDS` controls ranked semantic rows, excluding the curated set. Both variables have defaults in the Makefile; pass `CORPUS_FLAGS=--offline` to forbid model and ESDB downloads.

The NLTK WordNet 3.0 archive used here has SHA-256 `cbda5ea6eef7f36a97a43d4a75f85e07fccbb4f23657d27b4ccbc93e2646ab59`.

The inspector prints lexical senses and parts of speech, chosen sense, Zipf and Scrabble scores, cosine similarities by dimension, fallback and rejection decisions, and applied overrides. See [report.json](report.json) for aggregate results. Similarity scores are ranking signals. A word can have strong affinity for mechanics in different senses.

The prototype and threshold sweep used BLIZZARD, FART, POISON, SNIPER, TRAMPOLINE, LASER and common abstract words as checks. BLIZZARD, FART and POISON use explicit overrides to preserve intended delivery or effects where the model gave a poor fit. Frozen legacy rows preserve prior mechanics; overrides win over that baseline. New words use the configured classifier. HARPOON is a piercing projectile.

See [data notices](../../assets/DATA-NOTICES.txt) for attribution and terms.

## Tune a demo build

1. Try `make corpus DICTIONARY_SIZE=70 CORPUS_FLAGS=--offline` to increase acceptance while keeping the default semantic catalog. Tier 70 currently adds 45,556 playable words.
2. Try `make corpus SEMANTIC_WORDS=1500 CORPUS_FLAGS=--offline` to keep the default dictionary with fewer classified words. A budget of zero keeps the curated set.
3. Adjust the thresholds in `config.json` and regenerate to change how readily new words get special mechanics. Add a targeted entry to `overrides.json` to change a frozen legacy word. Inspect an affected word to compare the classifier's suggestion with the shipped result.
4. Review the counts and examples in `report.json`, inspect the generated diff, then run `make test` and `make web`. Check the size of `build/web/` before committing the three generated outputs. Run plain `make corpus` to return to the default coverage settings.
