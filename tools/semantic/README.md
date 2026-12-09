# Offline semantic catalog

The catalog uses NLTK WordNet 3.0 senses, wordfreq 3.1.1 English frequencies and CPU embeddings from `sentence-transformers/all-MiniLM-L6-v2`. The exact model revision is in `config.json`. The generator takes the 500 highest-ranked eligible entries outside the 98 plain curated seeds. It requires ordinary lowercase WordNet lemmas and also checks WordNet morphology for inflections.

## Reproduce

Use Python 3.11.16 and uv 0.12.9. The project and `uv.lock` pin the Python dependency graph and CPU-only PyTorch source.

```sh
uv sync --project tools/semantic --locked --python 3.11.16
uv run --project tools/semantic python -m nltk.downloader wordnet
uv run --project tools/semantic python tools/semantic/generate.py --report tools/semantic/report.json
uv run --project tools/semantic python tools/semantic/generate.py --check
uv run --project tools/semantic python tools/semantic/generate.py --inspect BLIZZARD
```

The first run caches the pinned model. Add `--offline` to the generator or inspector to require cached assets. The NLTK WordNet 3.0 archive used here has SHA-256 `cbda5ea6eef7f36a97a43d4a75f85e07fccbb4f23657d27b4ccbc93e2646ab59`.

The inspector prints lexical senses and parts of speech, chosen sense, Zipf and Scrabble scores, cosine similarities by dimension, fallback and rejection decisions, and applied overrides. See [report.json](report.json) for aggregate results. Similarity scores are ranking signals. A word can have strong affinity for mechanics in different senses.

The prototype and threshold sweep used BLIZZARD, FART, POISON, SNIPER, TRAMPOLINE, LASER and common abstract words as checks. BLIZZARD, FART and POISON use explicit overrides to preserve intended delivery or effects where the model gave a poor fit. Other examples use the classifier. HARPOON is a piercing projectile, and the current rules have no separate pull mechanic.

See [data notices](../../assets/DATA-NOTICES.txt) for attribution and terms.
