#!/usr/bin/env bash
# Installs the official Godot 4.7.2-stable desktop export templates that
# Traffic Abuser's two presets need (Linux x86_64 and Windows x86_64, release
# and debug) next to whatever templates are already installed for 4.7.2 (the
# web ones other projects use). Existing files other than these four are never
# touched; version.txt is only written when the folder has none.
#
#   tools/export/install-templates.sh
#
# Idempotent: when the four files are present and match what the last run
# installed, it does nothing (and needs no network).
#
# The archive (~1.3 GB) comes from the godotengine/godot GitHub release and is
# checked against that release's SHA512-SUMS.txt, which is always fetched fresh
# from GitHub. An archive already on the machine is reused only if it matches:
#   GODOT_TEMPLATES_ARCHIVE=/path/to/Godot_v4.7.2-stable_export_templates.tpz
#   (also looked for in the cache folder and in ~/.local/opt/godot-4.7.2/dl/)
# Other overrides: GODOT_TEMPLATES_DIR (install folder), TA_TEMPLATES_CACHE
# (download cache, default ~/.cache/tricktic-godot-templates/4.7.2-stable).
set -euo pipefail

version="4.7.2"
tag="${version}-stable"
archive_name="Godot_v${tag}_export_templates.tpz"
release_url="https://github.com/godotengine/godot/releases/download/${tag}"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
dest="${GODOT_TEMPLATES_DIR:-$data_home/godot/export_templates/${version}.stable}"
cache="${TA_TEMPLATES_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/tricktic-godot-templates/$tag}"
manifest="$cache/installed.sha256"
files=(linux_release.x86_64 linux_debug.x86_64 windows_release_x86_64.exe windows_debug_x86_64.exe)

mkdir -p "$cache"

# Already installed by an earlier run, and unchanged since?
if [ -f "$manifest" ] && (cd "$dest" 2>/dev/null && sha256sum --quiet -c "$manifest" >/dev/null 2>&1); then
  echo "desktop templates already installed in $dest"
  exit 0
fi

echo "== fetching SHA512-SUMS.txt for $tag"
sums="$cache/SHA512-SUMS.txt"
curl -fsSL --retry 3 --max-time 120 "$release_url/SHA512-SUMS.txt" -o "$sums.part"
mv "$sums.part" "$sums"
expected="$(awk -v f="$archive_name" '$2 == f || $2 == "*" f {print $1}' "$sums")"
if ! [[ "$expected" =~ ^[0-9a-f]{128}$ ]]; then
  echo "no SHA512 for $archive_name in the release's SHA512-SUMS.txt" >&2
  exit 1
fi

matches() { [ -f "$1" ] && [ "$(sha512sum "$1" | cut -d' ' -f1)" = "$expected" ]; }

archive=""
for candidate in "${GODOT_TEMPLATES_ARCHIVE:-}" "$cache/$archive_name" "$HOME/.local/opt/godot-$version/dl/$archive_name"; do
  [ -n "$candidate" ] && [ -f "$candidate" ] || continue
  echo "== checking $candidate"
  if matches "$candidate"; then
    archive="$candidate"
    break
  fi
  echo "   SHA512 does not match the release; not using it"
done

if [ -z "$archive" ]; then
  echo "== downloading $archive_name (~1.3 GB)"
  rm -f "$cache/$archive_name"
  curl -fL --retry 3 --progress-bar "$release_url/$archive_name" -o "$cache/$archive_name.part"
  mv "$cache/$archive_name.part" "$cache/$archive_name"
  archive="$cache/$archive_name"
  if ! matches "$archive"; then
    rm -f "$archive"
    echo "downloaded archive fails the SHA512 check; removed it" >&2
    exit 1
  fi
fi
echo "   SHA512 ok: $archive"

# Unpack only the files the presets need into a fresh staging folder beside the
# destination, check the archive's version, then move them in.
mkdir -p "$dest"
stage="$(mktemp -d "$(dirname "$dest")/.ta-templates.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
members=(templates/version.txt)
for f in "${files[@]}"; do members+=("templates/$f"); done
unzip -q -j -o "$archive" "${members[@]}" -d "$stage"

archive_version="$(tr -d '[:space:]' <"$stage/version.txt")"
if [ "$archive_version" != "${version}.stable" ]; then
  echo "archive holds templates for '$archive_version', expected ${version}.stable" >&2
  exit 1
fi
if [ -f "$dest/version.txt" ]; then
  have="$(tr -d '[:space:]' <"$dest/version.txt")"
  if [ "$have" != "$archive_version" ]; then
    echo "$dest/version.txt says '$have', not $archive_version; not mixing templates" >&2
    exit 1
  fi
else
  mv "$stage/version.txt" "$dest/version.txt"
fi

for f in "${files[@]}"; do
  case "$f" in linux_*) chmod 755 "$stage/$f" ;; *) chmod 644 "$stage/$f" ;; esac
  mv -f "$stage/$f" "$dest/$f"
  echo "   installed $dest/$f"
done
(cd "$dest" && sha256sum "${files[@]}") >"$manifest.part"
mv "$manifest.part" "$manifest"
echo "desktop templates installed in $dest"
