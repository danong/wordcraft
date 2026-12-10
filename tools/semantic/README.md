# Offline semantic catalog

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
