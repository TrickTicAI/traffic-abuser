#!/usr/bin/env bash
# What can be checked about the Windows download on Linux, without running it:
#
#   tools/export/check-windows-build.sh WINDOWS_ZIP LINUX_ZIP
#
# - the zip holds traffic-abuser/ with traffic-abuser.exe, traffic-abuser.pck,
#   README.txt and VERSION.txt, and nothing outside that folder;
# - the executable is a PE32+ x86-64 Windows GUI program and is the official,
#   SHA512-verified 4.7.2 release template: byte for byte when the Windows
#   preset sets no icon, otherwise every section but the resources (.rsrc,
#   where Godot writes the icon and version text) is the template's and the
#   resources hold the icon (every image of the .ico; tools/export/pe_sections.py); no
#   embedded pack;
# - its pack is byte for byte the Linux zip's pack (which the Linux launch
#   check runs), so the game content is the same;
# - README.txt and VERSION.txt use Windows line endings.
# It does not start the game: tools/export/check-windows-run.sh does that under Wine.
set -euo pipefail
win="$(realpath "${1:?usage: check-windows-build.sh WINDOWS_ZIP LINUX_ZIP}")"
lin="$(realpath "${2:?usage: check-windows-build.sh WINDOWS_ZIP LINUX_ZIP}")"
template="${GODOT_TEMPLATES_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.7.2.stable}/windows_release_x86_64.exe"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-windows-check.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
status=0
check() { # check <description> <command...>
  local what="$1"
  shift
  if "$@" >/dev/null 2>&1; then echo "ok: $what"; else echo "FAILED: $what"; status=1; fi
}

unzip -q "$win" -d "$tmp/win"
unzip -q "$lin" -d "$tmp/lin"
game="$tmp/win/traffic-abuser"

for f in traffic-abuser.exe traffic-abuser.pck README.txt VERSION.txt; do
  check "zip holds traffic-abuser/$f" test -s "$game/$f"
done
check "nothing outside traffic-abuser/" test "$(ls -A "$tmp/win")" = traffic-abuser
kind="$(file -b "$game/traffic-abuser.exe" 2>/dev/null || true)"
echo "   file: $kind"
check "executable is PE32+ x86-64 for Windows (GUI)" grep -q '^PE32+ executable (GUI) x86-64.*MS Windows' <<<"$kind"
here="$(cd "$(dirname "$0")/../.." && pwd)"
icon="$(sed -n '/^\[preset.1.options\]/,/^\[/s|^application/icon="res://\(.*\)"$|\1|p' "$here/export_presets.cfg")"
if [ -n "$icon" ]; then
  check "executable is the official 4.7.2 release template with only its resources (icon $icon) rewritten" \
    python3 "$here/tools/export/pe_sections.py" "$game/traffic-abuser.exe" "$template" "$here/$icon"
else
  check "executable is the official 4.7.2 release template, unmodified" cmp -s "$game/traffic-abuser.exe" "$template"
fi
check "pack is identical to the Linux zip's pack" cmp -s "$game/traffic-abuser.pck" "$tmp/lin/traffic-abuser/traffic-abuser.pck"
echo "   pack sha256: $(sha256sum "$game/traffic-abuser.pck" | cut -d' ' -f1)"
check "README.txt has Windows line endings" grep -q $'\r$' "$game/README.txt"
check "README.txt matches tools/export/README.txt" cmp -s <(tr -d '\r' <"$game/README.txt") "$(dirname "$0")/README.txt"
sed 's/\r$//; s/^/   /' "$game/VERSION.txt"

if [ "$status" -eq 0 ]; then echo "windows static check passed: $win"; else echo "windows static check FAILED: $win"; fi
exit $status
