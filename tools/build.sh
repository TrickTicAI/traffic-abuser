#!/usr/bin/env bash
# Builds the Windows and Linux downloads of Traffic Abuser:
#   <out-dir>/traffic-abuser-linux-x86_64.zip
#   <out-dir>/traffic-abuser-windows-x86_64.zip
# Each zip holds one folder, traffic-abuser/, with the executable, its data
# pack (traffic-abuser.pck), README.txt (from tools/export/README.txt),
# VERSION.txt (project version and git commit) and LICENSES.txt (Godot's and
# the font's licences, tools/export/licenses.gd; the project's own LICENSE,
# LICENSE-ASSETS and NOTICE go in too when the project has them).
#
#   tools/build.sh [out-dir]           # default: build/ in this project
#   GODOT=/path/to/godot tools/build.sh
#
# Installs the desktop export templates first if they are missing
# (tools/export/install-templates.sh; a ~1.3 GB download the first time).
# Exits non-zero if the import or either export fails, or a zip lacks its
# executable or pack. Prints each zip's size and SHA-256 and writes them to
# <out-dir>/SHA256SUMS.txt.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
godot="${GODOT:-godot}"
out="${1:-$here/build}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
cd "$here"
# Keep Godot's file scan out of a build folder inside the project.
case "$out/" in "$here"/*) touch "$out/.gdignore" ;; esac

"$here/tools/export/install-templates.sh"

version="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)"
[ -n "$version" ] || { echo "no config/version in project.godot" >&2; exit 1; }
commit="$(git rev-parse HEAD)"
dirty=""
# Files the import step writes beside models that were committed without them
# (*.import, extracted textures) are not source changes.
if [ -n "$(git status --porcelain -- . 2>/dev/null | grep -v -E '^\?\? .*(\.import|assets/models/[^/]*\.png)$')" ]; then dirty=" (with uncommitted changes)"; fi
godot_version="$("$godot" --version | tail -1)"

work="$out/.work"
rm -rf "$work"
mkdir -p "$work"

echo "== import"
if ! timeout 900 "$godot" --headless --import >"$work/import.log" 2>&1; then
  tail -40 "$work/import.log"
  exit 1
fi
if grep -E "SCRIPT ERROR|Parse Error|Failed to load" "$work/import.log"; then exit 1; fi

echo "== licences"
if ! timeout 120 "$godot" --headless --script res://tools/export/licenses.gd -- "$work/LICENSES.txt" >"$work/licenses.log" 2>&1; then
  tail -40 "$work/licenses.log"
  exit 1
fi

# build <preset> <platform tag> <executable name> <line ending: lf|crlf>
build() {
  local preset="$1" tag="$2" exe="$3" eol="$4"
  local dir="$work/$tag/traffic-abuser"
  local zip="$out/traffic-abuser-$tag.zip"
  mkdir -p "$dir"
  rm -f "$zip"
  echo "== export $preset"
  if ! timeout 900 "$godot" --headless --path "$here" --export-release "$preset" "$dir/$exe" >"$work/export-$tag.log" 2>&1; then
    sed 's/\x1b\[[0-9;]*m//g' "$work/export-$tag.log" | tail -40
    echo "export of $preset failed" >&2
    return 1
  fi
  for f in "$exe" traffic-abuser.pck; do
    if [ ! -s "$dir/$f" ]; then
      sed 's/\x1b\[[0-9;]*m//g' "$work/export-$tag.log" | tail -40
      echo "export of $preset produced no $f" >&2
      return 1
    fi
  done
  {
    echo "Traffic Abuser $version"
    echo "Build: $tag, release"
    echo "Source commit: $commit$dirty"
    echo "Built: $(date -u +%Y-%m-%dT%H:%MZ) with Godot $godot_version"
  } >"$dir/VERSION.txt"
  cp "$here/tools/export/README.txt" "$dir/README.txt"
  cp "$work/LICENSES.txt" "$dir/LICENSES.txt"
  local own
  for own in LICENSE LICENSE-ASSETS NOTICE; do
    if [ -f "$here/$own" ]; then cp "$here/$own" "$dir/$own.txt"; fi
  done
  if [ "$eol" = crlf ]; then
    sed -i 's/\r\?$/\r/' "$dir"/*.txt
  fi
  # Zip the folder (python's zipfile keeps the Linux executable's x bit).
  python3 -I - "$work/$tag" "$zip" <<'EOF'
import os, sys, zipfile
root, dest = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for base, dirs, files in os.walk(root):
        dirs.sort()
        for name in sorted(files):
            path = os.path.join(base, name)
            z.write(path, os.path.relpath(path, root))
EOF
  # The zip must hold the executable and the pack under traffic-abuser/.
  local listing
  listing="$(unzip -Z1 "$zip")"
  for f in "$exe" traffic-abuser.pck README.txt VERSION.txt LICENSES.txt; do
    if ! grep -qx "traffic-abuser/$f" <<<"$listing"; then
      echo "$zip lacks traffic-abuser/$f" >&2
      return 1
    fi
  done
}

build "Linux" linux-x86_64 traffic-abuser.x86_64 lf
build "Windows Desktop" windows-x86_64 traffic-abuser.exe crlf

echo "== result"
(cd "$out" && sha256sum traffic-abuser-linux-x86_64.zip traffic-abuser-windows-x86_64.zip) >"$out/SHA256SUMS.txt"
while read -r sum name; do
  printf '%s  %s bytes (%s)  sha256 %s\n' "$out/$name" "$(stat -c %s "$out/$name")" "$(du -h "$out/$name" | cut -f1)" "$sum"
done <"$out/SHA256SUMS.txt"
rm -rf "$work/linux-x86_64" "$work/windows-x86_64"
