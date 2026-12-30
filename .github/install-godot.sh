#!/usr/bin/env bash
# Downloads the Godot release named by GODOT_VERSION, checks it against
# GODOT_SHA512 and hands its path to the next steps as GODOT.
set -euo pipefail
dir="$RUNNER_TEMP/godot"
name="Godot_v${GODOT_VERSION}_linux.x86_64"
mkdir -p "$dir"
cd "$dir"
curl -fsSL --retry 3 -o godot.zip "https://github.com/godotengine/godot/releases/download/$GODOT_VERSION/$name.zip"
echo "$GODOT_SHA512  godot.zip" | sha512sum -c
unzip -q godot.zip
rm godot.zip
echo "GODOT=$dir/$name" >>"$GITHUB_ENV"
