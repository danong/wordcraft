GODOT ?= godot
PYTHON ?= python3
NODE ?= node
PORT ?= 8060
SCENARIO ?= play
VIEWPORT ?= 1120x810
DICTIONARY_SIZE ?= 60
SEMANTIC_WORDS ?= 3500
UV ?= uv
UV_CACHE_DIR ?= $(CURDIR)/.cache/uv
SEMANTIC_PYTHON ?= tools/semantic/.venv/bin/python

GODOT_LOCAL = bash scripts/godot-local.sh "$(GODOT)"
BROWSER_ARGS = --scenario=$(SCENARIO) --viewport=$(VIEWPORT) $(if $(SCREENSHOT),--screenshot="$(SCREENSHOT)")
TEST_SUITES = session_test combat_test board_words_test catalog_test catalog_v2_test session_smoke scene_test generator_test terrain_test persistence_test composition_audit

.PHONY: composition-audit generation-report generation-screenshot import run test test-game test-catalog web serve browser browser-local verify corpus corpus-v1 semantic-sync lint

# Cloudflare Pages sets CF_PAGES in its build environment. Keep lint in local
# test runs, but don't make Pages builds depend on developer lint tooling.
ifneq ($(strip $(CF_PAGES)),)
TEST_GAME_LINT_DEP =
else
TEST_GAME_LINT_DEP = lint
endif

ifneq ($(strip $(CF_PAGES)),)
lint:
	@echo 'Skipping lint on Cloudflare Pages'
else
lint:
	@$(PYTHON) -m unittest discover -s scripts -p 'test_*.py'
	@$(PYTHON) scripts/check_gdlint.py
endif

import:
	@$(GODOT_LOCAL) --headless --path . --editor --import

run: import
	@$(GODOT_LOCAL) --path . $(if $(AUTHORED),-- --authored,$(if $(SEED_WORD),-- --seed-word="$(SEED_WORD)"))

test: test-catalog test-game

composition-audit: import
	@$(GODOT_LOCAL) --headless --path . --script tests/composition_audit.gd -- --report
	@cat build/composition-audit.txt

generation-report: import
	@$(GODOT_LOCAL) --headless --path . --script tests/generator_test.gd -- --report
	@cat build/generation-report.txt

generation-screenshot: import
	@$(GODOT_LOCAL) --path . --script tests/capture_main.gd -- --seed-word="$(or $(SEED_WORD),GIZMO)"

test-catalog:
	@$(PYTHON) tools/semantic/test_generate.py
	@$(PYTHON) tools/semantic/test_classifier_v2.py
	@$(PYTHON) tools/semantic/test_vocabulary_v2.py
	@$(PYTHON) tools/semantic/test_playable_v2.py
	@$(PYTHON) tools/semantic/generate.py --check

test-game: $(TEST_GAME_LINT_DEP) import
	@set -e; for suite in $(if $(TEST),$(TEST),$(TEST_SUITES)); do \
		echo "Running $$suite"; \
		$(GODOT_LOCAL) --headless --path . --script "tests/$$suite.gd"; \
	done
ifeq ($(strip $(TEST)),)
	@$(GODOT_LOCAL) --headless --path . --quit-after 3
endif

web: import
	@mkdir -p build/web
	@$(GODOT_LOCAL) --headless --path . --export-release Web
	@$(PYTHON) scripts/package_web.py build/web
	@cp assets/DejaVu-LICENSE.txt assets/DATA-NOTICES.txt build/web/

serve:
	@$(PYTHON) -m http.server $(PORT) --bind 127.0.0.1 --directory build

browser:
	@$(NODE) scripts/browser-smoke.mjs http://127.0.0.1:$(PORT)/web/ $(BROWSER_ARGS)

browser-local:
	@$(PYTHON) scripts/verify_web.py "$(NODE)" $(BROWSER_ARGS)

verify:
	@$(MAKE) --no-print-directory -j1 test web browser-local TEST=

semantic-sync:
	@UV_CACHE_DIR="$(UV_CACHE_DIR)" $(UV) sync --project tools/semantic --locked --python 3.11.16

corpus:
	@test -x "$(SEMANTIC_PYTHON)" || { echo 'Semantic environment missing. Run make semantic-sync.' >&2; exit 1; }
	@OPENBLAS_NUM_THREADS=1 "$(SEMANTIC_PYTHON)" tools/semantic/generate.py --production-v2 --offline $(CORPUS_FLAGS) --output .cache/semantic-v2/words.json --report .cache/semantic-v2/production.json
	@mv .cache/semantic-v2/words.json data/words.json

corpus-v1:
	@mkdir -p .cache/semantic-v1
	@test -x "$(SEMANTIC_PYTHON)" || { echo 'Semantic environment missing. Run make semantic-sync.' >&2; exit 1; }
	@"$(SEMANTIC_PYTHON)" tools/semantic/generate.py --dictionary-size $(DICTIONARY_SIZE) --semantic-words $(SEMANTIC_WORDS) --output .cache/semantic-v1/words.json --dictionary-output .cache/semantic-v1/dictionary.txt --report .cache/semantic-v1/report.json $(CORPUS_FLAGS)
