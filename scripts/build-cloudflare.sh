#!/usr/bin/env bash
set -euo pipefail

VERSION=4.7.1
TAG="${VERSION}-stable"
BASE="https://github.com/godotengine/godot-builds/releases/download/${TAG}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

GODOT="Godot_v${TAG}_linux.x86_64"
export XDG_DATA_HOME="$TMP/data"
TEMPLATES="$XDG_DATA_HOME/godot/export_templates/${VERSION}.stable"

# Install Godot.
curl -fL --retry 3 \
    "$BASE/$GODOT.zip" \
    -o "$TMP/godot.zip"

unzip -q "$TMP/godot.zip" -d "$TMP"
chmod +x "$TMP/$GODOT"

# Install matching Web export templates.
mkdir -p "$TEMPLATES"

curl -fL --retry 3 \
    "$BASE/Godot_v${TAG}_export_templates.tpz" \
    -o "$TMP/templates.tpz"

unzip -qjo "$TMP/templates.tpz" \
    'templates/web_nothreads_release.zip' \
    -d "$TEMPLATES"

# Verify and build.
make -j1 test web TEST_GAME_LINT_DEP= GODOT="$TMP/$GODOT"
