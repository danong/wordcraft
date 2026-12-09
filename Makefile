GODOT ?= godot
PYTHON ?= python3
PORT ?= 8060

.PHONY: run test web serve
run:
	$(GODOT) --path .

test:
	$(GODOT) --headless --path . --script tests/session_test.gd
	$(GODOT) --headless --path . --script tests/combat_test.gd
	$(GODOT) --headless --path . --script tests/board_words_test.gd
	$(GODOT) --headless --path . --script tests/session_smoke.gd
	$(GODOT) --headless --path . --quit-after 3

web:
	mkdir -p build/web
	$(GODOT) --headless --path . --editor --import
	$(GODOT) --headless --path . --export-release Web

serve:
	$(PYTHON) -m http.server $(PORT) --bind 127.0.0.1 --directory build
