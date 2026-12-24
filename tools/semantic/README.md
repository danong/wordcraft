# Offline semantic catalog

## Regenerate production

From the repository root, run `make corpus`. The target uses the existing
`tools/semantic/.venv` CPU environment and reads `data/dictionary.txt`.
For first-time setup, run `make semantic-sync`, then
`tools/semantic/.venv/bin/python -m nltk.downloader wordnet`, and populate the
pinned ESDB and model caches by running the V2 inspection command below
without `--offline`.

Production evaluates every tier-60 dictionary word with an ordinary WordNet
sense at floor 0.30, starting with the shortest spellings. It leaves the
playable dictionary intact. Exclusions use the generic projectile and
power upgrade. Generation handles 512 words at a time, commits embeddings
to SQLite after each batch, and reuses them after interruption. The candidate
retains selected glosses and mechanics for offline research. Game builds use
only the spelling-to-Zipf-frequency projection in `data/word_ranks.json`.
`make corpus` keeps the full candidate and report under `.cache/semantic-v2/`,
validates the dictionary, and publishes the rank projection. Use
`--check-ranks` to validate the shipped asset without inference.

Run `make verify` before committing a regenerated catalog.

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
"$semantic" "$generator" --sweep-playable-v2 --offline --report /tmp/wordcraft-v2-playable.json
"$semantic" "$generator" --evaluate-v2 tools/semantic/evaluation_v2.json --offline --report /tmp/wordcraft-v2-evaluation.json
make test-catalog
make test-game TEST=catalog_v2_test
```

Generation accepts one word per line, checks pinned ESDB tier 60 membership,
and requires an alternate output path. Generation, inspection, and evaluation
use all ordinary WordNet senses. The classifier embeds each sense's synonyms
and gloss. For each capability it takes the best positive prototype match,
adds a bounded distinction bonus above that sense's median capability match,
and penalizes stronger matches to that capability's contrast concepts.
Direct synset anchors and one-hop lexical relationships then add evidence with
diminishing returns. The classifier ranks interpretations by their strongest
supported capability. WordNet order breaks ties. Additional capabilities need
their own evidence above the secondary floor and must be mechanically
compatible within the selected sense. Both roles adapt that same bundle.

All 39 capabilities have positive prototypes, contrasts, and pinned WordNet
anchors. Prototypes describe processes and associations as well as literal
attacks. For instance, precision includes calculation and careful workmanship,
pull includes convergence and attachment, and allied support includes coaching
and cooperation. Geometry rules exclude pierce with nonprojectile deliveries.
Setup, exposure and movement can combine across groups. Area changes the area
of an applicable delivery or supplies a pulse by itself. Selecting a projectile
capability changes reach, so it plays differently from the default projectile.

Use `--v2-config PATH` to configure evidence weights, leading and secondary
floors, capability offsets, sweep floors, adaptation, and score scaling in
[config_v2.json](config_v2.json). The SQLite cache under `.cache/semantic-v2`
keys normalized vectors by pinned model identity, encoding format and exact
input text. Changing thresholds or coefficients reuses every vector.
Changing a prototype encodes only the new text. Inspection displays the
positive match, relative baseline, contrast match, anchors, selected sense,
and reasons for rejecting competing capabilities.

### Upgrade adaptation

Delivery capabilities add a slower, lower-damage attack with the corresponding
geometry, so they can contribute on a tower that previously only produced coins
or support. Displacement adds a slower projectile. This limits how often the
effect moves enemies while preserving the force or rewind behavior itself.
Elemental and status capabilities add scaled effects to delivered attacks.
Parameters such as precision or cadence modify relevant host behaviors.
Support and income add smaller copies of their corresponding behaviors.
Contextual upgrades also include a small score-scaled power bonus, below
the generic upgrade's bonus, which can contribute to a utility recipient
when its existing behavior cannot use the main upgrade. Authored catalogs
can still attach a splash to a projectile impact using `on_hit`.

### Measured trade-offs

The playable sweep enumerates every constructible dictionary word on five
frozen Godot 4.7.1 rack snapshots. It covers the seed-42 opening and retained
rack after placing FIRE and refilling, exchanges at seeds 19 and 73, and two
slot purchases after the seed-73 exchange. Freezing the snapshots keeps the
specialist offer from changing the denominator across models. The sweep
counts 661 unique words across 1,011 rack choices. Of the 661 words, 533
were dictionary-only in V1 and 74 lack an ordinary WordNet sense. The report separates these exclusions from classifier abstention and
from emitted profiles that are mechanically generic.

Effective specialization requires a runtime distinction beyond the default
physical projectile or a power-only upgrade. Mechanical signatures count
ordered effects, targeting, delivery, triggers, parameter types, and
attachments. They do not count coefficients as separate mechanics. Mean
cosine uses the strongest positive prototype for each selected capability.
Mean evidence also incorporates lexical and relative signals and is therefore
calibrated differently between configurations.

| Policy and floor | Effective towers | Effective upgrades | Mean cosine | Mean evidence | Capabilities |
| --- | ---: | ---: | ---: | ---: | ---: |
| Previous 0.38 | 20.4% | 19.4% | .464 | .467 | 28 |
| Previous default 0.42 | 12.9% | 12.1% | .500 | .504 | 26 |
| Refined 0.29 | 73.7% | 73.7% | .412 | .470 | 39 |
| Refined 0.32 | 65.5% | 65.5% | .425 | .487 | 39 |
| Refined 0.34 | 62.5% | 62.5% | .430 | .493 | 39 |
| Refined 0.36 | 56.6% | 56.6% | .440 | .504 | 39 |
| Refined 0.39 | 49.9% | 49.9% | .450 | .517 | 39 |
| Refined 0.42 | 43.7% | 43.7% | .459 | .529 | 39 |

At floor 0.34, specialization is 70.4% of the 587 eligible words,
with 174 classifier abstentions per role and 74 vocabulary exclusions.
The two roles share at least one capability in all 413 dual-specialized
words. Distinct mechanical profiles increased from 29 to 75 for towers
and from 24 to 75 for upgrades. Effective specialization is 51.3% for three-letter choices, 65.8%
for four-letter choices, 64.3% for longer choices, and 56.8% for
dictionary-only choices, including exclusions in each denominator.
The earlier fixed 160-word sample independently moves from 16.9% / 16.2%
effective tower / upgrade specialization to 73.8% / 73.8%.

To reproduce the previous policy on the same racks, use the configuration
from the preceding classifier commit. The CLI retains its original evidence
and adaptation behavior when using those settings.

```sh
jj file show -r 806803f6 tools/semantic/config_v2.json > /tmp/wordcraft-v2-previous-config.json
"$semantic" "$generator" --sweep-playable-v2 --offline --v2-config /tmp/wordcraft-v2-previous-config.json --report /tmp/wordcraft-v2-previous.json
```

The unchanged fixed rubric accepted 5/9 development cases and 14/24 held-out
cases, down from 8/9 and 18/24. VENOM and TOXIN still share poison, FROST
and GLACIER still share chill, and QUICKSAND meets the rubric with the
broader policy. VOLCANO keeps a field and misses the burn expectation.
All four ordinary held-out controls now specialize, and some other rubric
misses include additional capabilities. The held-out set was not used to
select the floor or rewrite prototypes. Within-sense checks and alignment
measure structural properties of generated profiles. Cosine, signature counts,
and a small fixed rubric cannot measure player-perceived associations,
frequency of use, or gameplay balance. The five racks are a bounded sample,
with three-letter words and dictionary-only entries still below the aggregate
rate.

## Legacy V1 classification

The generator reads the pinned ESDB `rel-2026.02.25` American and British ordinary word lists, unions the frozen legacy vocabulary, and writes a sorted playable dictionary. `make corpus-v1` puts the legacy files in `.cache/semantic-v1/`. The default tier is size 60; size 70 expands only the playable dictionary. Semantic candidates always come from tier 60, so changing `DICTIONARY_SIZE` does not change generated mechanics. It emits 3,500 Zipf-ranked semantic rows plus 98 curated rows by default. The existing 598 rows are frozen in `baseline.json` and retain their mechanics and selected senses; the three explicit overrides take precedence.

Each semantic row uses up to three ordinary WordNet 3.0 senses, a wordfreq 3.1.1 Zipf frequency and CPU embeddings from the pinned `sentence-transformers/all-MiniLM-L6-v2` revision. New semantic candidates must be lowercase ordinary entries of 3–10 ASCII letters; legacy entries are retained as compatibility exceptions. The exact model revision is in `config.json`.

## Legacy V1 reproduction

Use Python 3.11.16 and uv 0.12.9. The project and `uv.lock` pin the Python dependency graph and CPU-only PyTorch source. With an existing `tools/semantic/.venv`, use its interpreter directly to reuse installed dependencies and cached assets.

```sh
make test-catalog
tools/semantic/.venv/bin/python tools/semantic/generate.py --inspect BLIZZARD --offline
make corpus-v1 CORPUS_FLAGS=--offline
```

For a first-time setup, run `make semantic-sync` and then `tools/semantic/.venv/bin/python -m nltk.downloader wordnet`. With mise-managed uv, use `make semantic-sync UV='mise exec uv@0.12.9 -- uv'`. The sync target defaults to the writable project cache `.cache/uv`. ESDB uses `.cache/esdb`, and WordNet and Hugging Face reuse their usual cache locations. Run the generator online once to fill missing ESDB and embedding caches.

Use `DICTIONARY_SIZE=70` for the broader ESDB dictionary. `SEMANTIC_WORDS` controls ranked semantic rows, excluding the curated set. Both variables have defaults in the Makefile; pass `CORPUS_FLAGS=--offline` to forbid model and ESDB downloads.

The NLTK WordNet 3.0 archive used here has SHA-256 `cbda5ea6eef7f36a97a43d4a75f85e07fccbb4f23657d27b4ccbc93e2646ab59`.

The inspector prints lexical senses and parts of speech, chosen sense, Zipf and Scrabble scores, cosine similarities by dimension, fallback and rejection decisions, and applied overrides. See [report.json](report.json) for aggregate results. Similarity scores are ranking signals. A word can have strong affinity for mechanics in different senses.

The prototype and threshold sweep used BLIZZARD, FART, POISON, SNIPER, TRAMPOLINE, LASER and common abstract words as checks. BLIZZARD, FART and POISON use explicit overrides to preserve intended delivery or effects where the model gave a poor fit. Frozen legacy rows preserve prior mechanics; overrides win over that baseline. New words use the configured classifier. HARPOON is a piercing projectile.

See [data notices](../../assets/DATA-NOTICES.txt) for attribution and terms.


## Compiled strength and runtime composition

`interpret` chooses one sense and a shared capability list. `adapt_tower` and `adapt_upgrade` map that list into their respective profiles. The `strength` section of `config_v2.json` supplies the numbers for both adaptations, including score-affine coefficients. Evidence gathering, thresholds, capability mappings, and the dictionary are independent of those strength values.

Use `make corpus CORPUS_FLAGS=--cached-embeddings-only` for a strength-only rebuild with the existing SQLite vectors. This recomputes evidence and adaptation with the same inputs and fails if any embedding is missing. It never instantiates the encoder. For a comparison before replacing the shipped file, use the same flag with the production generator and an alternate output path.

The catalog compiles triggers, coverage, conditions, effects, explicit parameter overrides, modifiers, attachment factors and fallback power. Godot evaluates the score-affine numbers on load, supplies score and delivery defaults, and resolves installed contributions, terrain, enchantments and incoming support per tower. The offline validator and runtime loader both check applicable parameters, required behavior geometry, finite evaluated values, probabilities and duplicate contributions. The production catalog has no intrinsic or upgrade on-hit behaviors in the current generation. Canonical authored catalogs exercise that format and execution path.
