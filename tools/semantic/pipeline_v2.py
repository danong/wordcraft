"""Offline resource access, cached embeddings, and V2 CLI."""
import hashlib
import json
import sqlite3
from collections import Counter
from time import monotonic

from classifier_v2 import classify, metrics, plausibility_floor
from generate import (ASCII_WORD, DICTIONARY_PATH, OUTPUT_PATH, RANKS_PATH, ROOT, dump,
                      lexical_senses, scrabble_score, validate, validate_dictionary)
from playable_v2 import playable_choices, playable_metrics, role_signatures


def embeddings(texts, model_config, offline, cache_path, encoder_factory=None):
    import numpy as np

    identity = json.dumps([model_config["id"], model_config["revision"], "normalized-f32-v1"])
    keys = {text: hashlib.sha256((identity + "\0" + text).encode()).hexdigest()
            for text in dict.fromkeys(texts)}
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    from contextlib import closing
    with closing(sqlite3.connect(cache_path, timeout=60)) as db, db:
        db.execute("CREATE TABLE IF NOT EXISTS embeddings (key TEXT PRIMARY KEY, vector BLOB)")
        hits = {}
        for text, key in keys.items():
            row = db.execute("SELECT vector FROM embeddings WHERE key = ?", (key,)).fetchone()
            if row is not None:
                hits[text] = np.frombuffer(row[0], dtype="<f4")
        missing = [text for text in keys if text not in hits]
        if missing:
            encode = (encoder_factory or make_encoder)(model_config, offline)
            for text, vector in zip(missing, encode(missing), strict=True):
                hits[text] = np.asarray(vector, dtype="<f4")
            db.executemany("INSERT OR IGNORE INTO embeddings VALUES (?, ?)",
                           ((keys[text], hits[text].tobytes()) for text in missing))
    return np.stack([hits[text] for text in texts])


def make_encoder(config, offline):
    import torch
    from sentence_transformers import SentenceTransformer

    torch.set_num_threads(config["cpu_threads"])
    model = SentenceTransformer(config["id"], revision=config["revision"],
                                local_files_only=offline, device="cpu")
    return lambda texts: model.encode(texts, batch_size=64, normalize_embeddings=True,
                                      convert_to_numpy=True, show_progress_bar=False)


def lexical_records(words, lexical_config, offline, *, excluded=None, eligible=None):
    from importlib.metadata import version

    from nltk.corpus import wordnet
    from wordfreq import zipf_frequency

    from esdb import load_words

    sources = lexical_config["sources"]
    if (wordnet.get_version() != sources["wordnet_version"]
            or version("wordfreq") != sources["wordfreq_version"]):
        raise ValueError("WordNet or wordfreq does not match the configured version")
    if eligible is None:
        eligible = load_words(60, offline=offline)
    invalid = sorted(word for word in words if not ASCII_WORD.fullmatch(word) or word not in eligible)
    if invalid and excluded is None:
        raise ValueError(f"Invalid or absent from ESDB tier 60 ({len(invalid)}): {', '.join(invalid[:12])}")
    if excluded is not None:
        excluded.update(dict.fromkeys(invalid, "outside_esdb_tier_60"))
    invalid = set(invalid)
    records = []
    for word in words:
        if word in invalid:
            continue
        senses = lexical_senses(word.lower(), wordnet, None)
        if not senses:
            if excluded is not None:
                excluded[word] = "no_ordinary_wordnet_sense"
                continue
            raise ValueError(f"No ordinary WordNet sense for {word}")
        for sense in senses:
            synset = wordnet.synset(sense["synset"])
            sense["lemmas"] = sorted(lemma.name().replace("_", " ") for lemma in synset.lemmas()
                                     if lemma.name().islower())
            related = (synset.hypernyms() + synset.instance_hypernyms()
                       + synset.similar_tos() + synset.also_sees() + synset.attributes()
                       + [form.synset() for lemma in synset.lemmas()
                          for form in lemma.derivationally_related_forms()])
            sense["related"] = sorted({item.name() for item in related})
        records.append(dict(word=word, score=scrabble_score(word),
                            zipf=round(zipf_frequency(word.lower(), "en"), 3), senses=senses))
    return records


def evidence_strength(similarity, contrast, baseline, lexical, policy):
    if not policy:
        return max(lexical, similarity)
    # Reward local distinction, without making the gap to the runner-up a gate.
    distinction = max(0.0, similarity - baseline) * policy["relative_weight"]
    penalty = max(0.0, contrast - similarity) * policy["contrast_weight"]
    embedding = max(0.0, min(1.0, similarity + distinction - penalty))
    # Treat lexical evidence as another signal, with diminishing returns.
    return round(embedding + lexical * (1.0 - embedding), 6)


def gather_evidence(records, config, encode):
    from statistics import median

    senses = [sense for record in records for sense in record["senses"]]
    texts = [f"{', '.join(sense['lemmas'])}: {sense['definition']}" for sense in senses]
    prototypes = [(name, prompt) for name, item in config["capabilities"].items()
                  for prompt in item["prototypes"]]
    contrasts = [(name, prompt) for name, item in config["capabilities"].items()
                 for prompt in item.get("contrasts", [])]
    vectors = encode(texts + [prompt for _, prompt in prototypes + contrasts])
    scores = vectors[:len(texts)] @ vectors[len(texts):].T
    for sense, row in zip(senses, scores, strict=True):
        evidence = {}
        for index, (name, prompt) in enumerate(prototypes):
            similarity = round(float(row[index]), 6)
            if name not in evidence or similarity > evidence[name]["similarity"]:
                evidence[name] = dict(similarity=similarity, prototype=prompt)
        negatives = {}
        for index, (name, prompt) in enumerate(contrasts, start=len(prototypes)):
            similarity = round(float(row[index]), 6)
            if name not in negatives or similarity > negatives[name][0]:
                negatives[name] = (similarity, prompt)
        baseline = median(item["similarity"] for item in evidence.values())
        policy = config.get("evidence")
        for name, item in evidence.items():
            anchors = set(config["capabilities"][name].get("anchors", []))
            direct = [sense["synset"]] if sense["synset"] in anchors else []
            related = sorted(anchors.intersection(sense["related"]))
            lexical = config["direct_anchor"] if direct else config["related_anchor"] if related else 0
            contrast, contrast_prototype = negatives.get(name, (-1, None))
            item.update(direct=direct, related=related, lexical=lexical, relative_baseline=baseline,
                        strength=evidence_strength(item["similarity"], contrast, baseline, lexical, policy))
            if contrast_prototype is not None:
                item.update(contrast_similarity=contrast, contrast_prototype=contrast_prototype)
        sense["evidence"] = evidence


def read_words(path):
    return [line for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def evaluations(records, expectations, config):
    result = {}
    details = {}
    by_word = {record["word"]: record for record in records}
    for split, cases in expectations.items():
        catalog, traces = classify([by_word[word] for word in cases], config, config["floor"])
        validate(catalog)
        outcomes = {}
        for word, options in cases.items():
            trace = traces[word]
            selected = trace["candidates"][trace["selected_sense"]]
            chosen = set(trace["capabilities"])
            outcomes[word] = dict(
                accepted=any((not option.get("senses") or selected["synset"] in option["senses"])
                             and set(option["required"]) <= chosen
                             and chosen <= set(option.get("allowed", option["required"]))
                             for option in options),
                sense=selected["synset"], capabilities=trace["capabilities"],
                coherent=all(selected["evidence"][name]["strength"] >= plausibility_floor(
                    config["capabilities"][name], config, config["floor"], secondary=index > 0)
                    for index, name in enumerate(trace["capabilities"])))
        result[split] = dict(metrics(catalog, traces),
                             accepted=sum(case["accepted"] for case in outcomes.values()),
                             coherent=sum(case["coherent"] for case in outcomes.values()),
                             examples={str(ok): [word for word, case in outcomes.items()
                                                 if case["accepted"] == ok][:5]
                                       for ok in (True, False)})
        details[split] = outcomes
    return result, details


def run(args, parser):
    production = {RANKS_PATH.resolve(), DICTIONARY_PATH.resolve()}
    generating = args.generate_v2 or args.production_v2
    if args.production_v2:
        production.add(args.dictionary_output.resolve())
    if generating and args.output.resolve() in production:
        parser.error("V2 generation requires an explicit alternate --output")
    if args.report and (args.report.resolve() in production or
                        generating and args.report.resolve() == args.output.resolve()):
        parser.error("V2 report requires a separate alternate path")
    config = json.loads(args.v2_config.read_text(encoding="utf-8"))
    lexical_config = json.loads(args.config.read_text(encoding="utf-8"))
    if args.production_v2:
        generate_production(args, config, lexical_config)
        return
    expectations = None
    choices, excluded = None, None
    if args.sweep_playable_v2:
        choices = playable_choices(DICTIONARY_PATH)
        words = [word for rack in choices.values() for word in rack]
        excluded = {}
    elif args.evaluate_v2:
        expectations = json.loads(args.evaluate_v2.read_text(encoding="utf-8"))
        if set(expectations["development"]) & set(expectations["held_out"]):
            raise ValueError("Evaluation splits overlap")
        words = [word for cases in expectations.values() for word in cases]
    elif args.inspect_v2 is not None:
        words = [args.inspect_v2]
    else:
        words = read_words(args.generate_v2 or args.sweep_v2)
    words = sorted({word.strip().upper() for word in words})
    if not words:
        raise ValueError("V2 needs at least one word")
    records = lexical_records(words, lexical_config, args.offline, excluded=excluded)
    if not records:
        raise ValueError("No words eligible for V2 classification")
    gather_evidence(records, config, lambda texts: embeddings(
        texts, lexical_config["model"], args.offline, ROOT / ".cache/semantic-v2/embeddings.sqlite3"))
    if args.sweep_v2 or args.sweep_playable_v2:
        report = {}
        for floor in config["sweep_floors"]:
            catalog, traces = classify(records, config, floor)
            validate(catalog)
            report[str(floor)] = metrics(catalog, traces)
            if choices is not None:
                report[str(floor)]["playable"] = playable_metrics(
                    choices, catalog, excluded, OUTPUT_PATH)
    elif expectations is not None:
        report, details = evaluations(records, expectations, config)
        if args.report:
            args.report.write_text(dump(dict(summary=report, outcomes=details)), encoding="utf-8")
    else:
        catalog, traces = classify(records, config, config["floor"])
        validate(catalog)
        if args.inspect_v2 is not None:
            row = catalog["words"][0]
            report = dict(profile=row, interpretation=traces[row["word"]])
        else:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(dump(catalog), encoding="utf-8")
            report = dict(words=len(words), output=str(args.output))
    if args.report and expectations is None:
        args.report.write_text(dump(report), encoding="utf-8")
    if args.inspect_v2 is not None:
        candidates = report["interpretation"]["candidates"]
        limit = 12
        selected = report["interpretation"]["selected_sense"]
        indices = sorted(set(range(min(limit, len(candidates)))) | {selected})
        report["interpretation"]["candidate_count"] = len(candidates)
        report["interpretation"]["candidates"] = [
            compact_candidate(index, candidates[index]) for index in indices
        ]
    if choices is not None:
        report = {floor: dict(
            tower=row["playable"]["unique"]["roles"]["tower"]["effective_rate"],
            upgrade=row["playable"]["unique"]["roles"]["upgrade"]["effective_rate"],
            mean_similarity=row["mean_similarity"], capabilities=row["capability_diversity"],
        ) for floor, row in report.items()}
    print(dump(report), end="")


def generate_production(args, config, lexical_config):
    from esdb import load_words

    start = monotonic()
    dictionary = args.dictionary_output
    words = sorted(set(read_words(dictionary)), key=lambda word: (len(word), word))
    eligible = load_words(60, offline=args.offline)
    cache = ROOT / ".cache/semantic-v2/embeddings.sqlite3"
    encoder = None

    def reuse_encoder(model, offline):
        nonlocal encoder
        if args.cached_embeddings_only:
            raise ValueError("Embedding cache is incomplete. Run production generation to populate it.")
        if encoder is None:
            encoder = make_encoder(model, offline)
        return encoder

    def encode(texts):
        return embeddings(texts, lexical_config["model"], args.offline, cache, reuse_encoder)

    excluded = {}
    rows = []
    capabilities = Counter()
    for offset in range(0, len(words), 512):
        records = lexical_records(words[offset:offset + 512], lexical_config, args.offline,
                                  excluded=excluded, eligible=eligible)
        if records:
            gather_evidence(records, config, encode)
            batch, traces = classify(records, config, config["floor"])
            for row in batch["words"]:
                capabilities.update(traces[row["word"]]["capabilities"])
                row["definitions"] = [row["definitions"][row["selected_sense"]]]
                row["selected_sense"] = 0
                rows.append(row)
        if offset % 4096 == 0:
            print(f"Processed {min(offset + 512, len(words)):,}/{len(words):,} words", flush=True)

    rows.sort(key=lambda row: row["word"])
    catalog = dict(version=2, fallback_power=config["strength"]["fallback_power"], words=rows)
    validate(catalog)
    validate_dictionary(catalog, dictionary)
    write_production_catalog(catalog, args.output)
    signatures = [role_signatures(row) for row in rows]
    playable = playable_metrics(playable_choices(dictionary), catalog, excluded, None)["unique"]
    report = dict(
        floor=config["floor"], dictionary_words=len(words), classified=len(rows),
        excluded=dict(sorted(Counter(excluded.values()).items())),
        capabilities=dict(sorted(capabilities.items())),
        roles={role: dict(
            classifier_abstained=sum(row[role] == "generic" for row in rows),
            effective_specialized=sum(bool(item[role]) for item in signatures),
            signatures=len({item[role] for item in signatures if item[role]}),
        ) for role in ("tower", "upgrade")},
        playable=playable, asset_bytes=args.output.stat().st_size,
        generation_seconds=round(monotonic() - start, 1),
    )
    if args.report:
        args.report.write_text(dump(report), encoding="utf-8")
    print(dump(report), end="")


def write_production_catalog(catalog, path):
    def compact(value):
        return json.dumps(value, ensure_ascii=False, separators=(",", ":"), allow_nan=False)

    path.parent.mkdir(parents=True, exist_ok=True)
    header = compact({key: value for key, value in catalog.items() if key != "words"})
    with path.open("w", encoding="utf-8", newline="\n") as output:
        output.write(header[:-1] + ',"words":[\n')
        for index, row in enumerate(catalog["words"]):
            if index:
                output.write(",\n")
            output.write(compact(row))
        output.write("\n]}\n")


def compact_candidate(index, candidate):
    ranked = sorted(candidate["evidence"], key=lambda name: -candidate["evidence"][name]["strength"])
    names = dict.fromkeys(candidate["capabilities"] + ranked[:4])
    return dict(index=index, synset=candidate["synset"], definition=candidate["definition"],
                rank=candidate["rank"], capabilities=candidate["capabilities"],
                evidence={name: candidate["evidence"][name] for name in names},
                rejected={name: candidate["rejected"][name] for name in names
                          if name in candidate["rejected"]})
