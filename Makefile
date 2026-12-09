GODOT ?= godot
PYTHON ?= python3
PORT ?= 8060
DICTIONARY_SIZE ?= 60
SEMANTIC_WORDS ?= 3500
UV ?= uv

.PHONY: import run test web serve browser
import:
	mkdir -p build
	touch build/.gdignore
	$(GODOT) --headless --path . --editor --import

run: import
	$(GODOT) --path .

test: import
	$(PYTHON) tools/semantic/test_generate.py
	$(PYTHON) tools/semantic/generate.py --check
	$(GODOT) --headless --path . --script tests/session_test.gd
	$(GODOT) --headless --path . --script tests/combat_test.gd
	$(GODOT) --headless --path . --script tests/board_words_test.gd
	$(GODOT) --headless --path . --script tests/catalog_test.gd
	$(GODOT) --headless --path . --script tests/session_smoke.gd
	$(GODOT) --headless --path . --check-only --script src/main.gd
	$(GODOT) --headless --path . --quit-after 3

web: import
	mkdir -p build/web
	$(GODOT) --headless --path . --export-release Web
	$(PYTHON) scripts/package_web.py build/web
	cp assets/DejaVu-LICENSE.txt assets/DATA-NOTICES.txt build/web/

serve:
	$(PYTHON) -m http.server $(PORT) --bind 127.0.0.1 --directory build

browser:
	node scripts/browser-smoke.mjs http://127.0.0.1:$(PORT)/web/ --play

.PHONY: corpus
corpus:
	$(UV) run --project tools/semantic --locked python tools/semantic/generate.py --dictionary-size $(DICTIONARY_SIZE) --semantic-words $(SEMANTIC_WORDS) --report tools/semantic/report.json $(CORPUS_FLAGS)
