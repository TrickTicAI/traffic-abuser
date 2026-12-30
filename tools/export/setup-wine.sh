#!/usr/bin/env bash
# One-time, idempotent setup for tools/export/check-windows-run.sh, which starts
# the Windows download under Wine. Installs, without root, under
# ~/.local/opt/ta-wine (or $TA_WINE_HOME):
#   wine-11.0.0.0~noble-1/opt/wine-stable/bin/wine     WineHQ's Wine 11.0 for Ubuntu 24.04 (64-bit only)
#   xdotool-3.20160805.1-5build1/xdotool              real X keyboard input (a wrapper that finds libxdo,
#                                                      libXtst and libXinerama beside it)
# and runs tools/capture/setup.sh, which installs the private Xvfb and the
# lavapipe Vulkan driver the run uses.
#
#   tools/export/setup-wine.sh          # install or confirm; safe to run again
#
# Wine comes from WineHQ's noble repository (packages wine-stable and
# wine-stable-amd64), xdotool from the Ubuntu 24.04 archive (xdotool, libxdo3,
# libxtst6, libxinerama1).
# Each .deb is checked against a pinned SHA-256 (the one in its signed package
# index: WineHQ's is signed by key D43F 6401 4536 9C51 D786 DDEA 76F1 A20F F987
# 672F, Ubuntu's by the archive key) and unpacked with dpkg-deb -x, not
# installed through dpkg.
#
# Why WineHQ's Wine and not Ubuntu's own wine 9.0~repack-4build3: Ubuntu's
# kernelbase VirtualProtect writes through the old-protection pointer even when
# it is NULL. Godot's Windows template calls VirtualProtect(..., nullptr) when
# it hooks dinput8.dll (platform/windows/os_windows.cpp, install_iat_hook), so
# the game crashes at start there; on Windows and in upstream Wine the call
# just fails. Wine 11.0 starts the unmodified executable.
#
# It never installs system packages; it checks the libraries Wine and xdotool
# link to and says what is missing. Missing libraries of Wine parts the game
# does not use (cameras, scanners, GStreamer media, Wayland) are only noted.
set -euo pipefail

root="${TA_WINE_HOME:-$HOME/.local/opt/ta-wine}"
here="$(cd "$(dirname "$0")/../.." && pwd)"
WINEHQ="https://dl.winehq.org/wine-builds/ubuntu/pool/main/w/wine"
POOL="http://archive.ubuntu.com/ubuntu/pool"
LP="https://launchpad.net/ubuntu/+archive/primary/+files"

say() { echo "setup-wine: $*" >&2; }
die() { echo "setup-wine: ERROR: $*" >&2; exit 1; }

[ "$(uname -m)" = "x86_64" ] || die "only x86_64 Linux is supported (this is $(uname -m))"
if [ -r /etc/os-release ]; then
  codename="$(. /etc/os-release && echo "${VERSION_CODENAME:-}")"
  [ "$codename" = "noble" ] || say "warning: the packages are built for Ubuntu 24.04 (noble); this host is '${codename:-unknown}'. Checking their libraries anyway."
fi

# 0. The private screen and the software Vulkan driver (and ffmpeg, xauth).
"$here/tools/capture/setup.sh"

work=""
trap '[ -z "$work" ] || rm -rf "$work"' EXIT

# install_debs <dest dir> <deb> <sha256> <url...> [-- <deb> <sha256> <url...>]...
# Unpacks every verified .deb into one <dest dir>; the dir records their sums.
install_debs() {
  local dest="$1"
  shift
  local specs=() stamp=""
  local args=("$@") i=0
  # Collect "deb sha url..." groups split by --.
  local group=()
  for ((i = 0; i <= ${#args[@]}; i++)); do
    if [ $i -eq ${#args[@]} ] || [ "${args[$i]}" = "--" ]; then
      specs+=("${group[*]}")
      stamp+="${group[1]} "
      group=()
    else
      group+=("${args[$i]}")
    fi
  done
  if [ -d "$dest" ] && [ "$(cat "$dest/.sha256" 2>/dev/null)" = "$stamp" ]; then
    say "$(basename "$dest") already installed in $dest"
    return
  fi
  command -v curl >/dev/null || die "curl is needed to download the packages"
  command -v dpkg-deb >/dev/null || die "dpkg-deb is needed to unpack the packages"
  mkdir -p "$root"
  work="$(mktemp -d "$root/.setup.XXXXXX")"
  mkdir "$work/x"
  local spec deb sha url got sum
  for spec in "${specs[@]}"; do
    read -r -a group <<<"$spec"
    deb="${group[0]}" sha="${group[1]}"
    got=""
    for url in "${group[@]:2}"; do
      say "downloading $url"
      if curl -fsSL --retry 2 -o "$work/$deb" "$url"; then got="$url"; break; fi
    done
    [ -n "$got" ] || die "could not download $deb"
    sum="$(sha256sum "$work/$deb" | cut -d' ' -f1)"
    [ "$sum" = "$sha" ] || die "checksum mismatch for $deb: got $sum, expected $sha"
    say "checksum ok for $deb"
    dpkg-deb -x "$work/$deb" "$work/x"
    rm -f "$work/$deb"
  done
  echo "$stamp" >"$work/x/.sha256"
  rm -rf "$dest"
  mv "$work/x" "$dest"
  rm -rf "$work"
  work=""
  say "installed $dest"
}

# 1. Wine 11.0 (WineHQ, noble). wine-stable has bin/ (wine, wineserver),
# wine-stable-amd64 the 64-bit libraries; Wine finds ../lib/wine from bin/.
# The 32-bit half (wine-stable-i386) is left out: the game is 64-bit.
WINE_VERSION="11.0.0.0~noble-1"
wine_dir="$root/wine-$WINE_VERSION"
install_debs "$wine_dir" \
  "wine-stable_${WINE_VERSION}_amd64.deb" 04e7b4b995262c734019099d93277d8f219f7d180ebb65b5ccb3df7f97be1078 \
    "$WINEHQ/wine-stable_${WINE_VERSION}_amd64.deb" \
  -- "wine-stable-amd64_${WINE_VERSION}_amd64.deb" 6cb835e2171b5572b17f1c06729735c2c7e40178239d7fa6c29ef14bd9b40d16 \
    "$WINEHQ/wine-stable-amd64_${WINE_VERSION}_amd64.deb"
wine="$wine_dir/opt/wine-stable/bin/wine"
[ -x "$wine" ] && [ -x "$wine_dir/opt/wine-stable/bin/wineserver" ] || die "the wine packages have no opt/wine-stable/bin/wine and wineserver"

# 2. xdotool and libxdo3 (Ubuntu noble), with libxtst6 and libxinerama1 (which
# libxdo links to; the validation-queue pods lack them), and a wrapper that
# finds the libraries.
XDO_VERSION="3.20160805.1-5build1"
xdo_dir="$root/xdotool-$XDO_VERSION"
install_debs "$xdo_dir" \
  "xdotool_${XDO_VERSION}_amd64.deb" 58a202c74bce31ca2d72d4d514942a5ab6191932696adc5d21d909c9216b13cb \
    "$LP/xdotool_${XDO_VERSION}_amd64.deb" "$POOL/universe/x/xdotool/xdotool_${XDO_VERSION}_amd64.deb" \
  -- "libxdo3_${XDO_VERSION}_amd64.deb" 3506c2824a74255439813f824a1629387452d52c6efd6d7916b8b54e458175e8 \
    "$LP/libxdo3_${XDO_VERSION}_amd64.deb" "$POOL/universe/x/xdotool/libxdo3_${XDO_VERSION}_amd64.deb" \
  -- "libxtst6_1.2.3-1.1build1_amd64.deb" 632d74c760f0a4e844c499e7bc1eca4c709aa096fde783a7a6807604aef77545 \
    "$LP/libxtst6_1.2.3-1.1build1_amd64.deb" "$POOL/main/libx/libxtst/libxtst6_1.2.3-1.1build1_amd64.deb" \
  -- "libxinerama1_1.1.4-3build1_amd64.deb" c8c93a3efdbb06e314f41bf48af4ca3652e4a3826bab5b9e00887660e619f239 \
    "$LP/libxinerama1_1.1.4-3build1_amd64.deb" "$POOL/main/libx/libxinerama/libxinerama1_1.1.4-3build1_amd64.deb"
cat >"$xdo_dir/xdotool.tmp" <<EOF
#!/bin/sh
LD_LIBRARY_PATH="$xdo_dir/usr/lib/x86_64-linux-gnu\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}" exec "$xdo_dir/usr/bin/xdotool" "\$@"
EOF
chmod +x "$xdo_dir/xdotool.tmp"
mv -f "$xdo_dir/xdotool.tmp" "$xdo_dir/xdotool"

# 3. Host libraries (checked, never installed).
missing=()
notes=()
unix="$wine_dir/opt/wine-stable/lib/wine/x86_64-unix"
# not_found <binary> [LD_LIBRARY_PATH]: the libraries ldd cannot find, except
# Wine's own ntdll.so and win32u.so (Wine loads them itself).
not_found() {
  LD_LIBRARY_PATH="${2:-}" ldd "$1" 2>/dev/null | awk '/not found/ {print $1}' | grep -v -x -E 'ntdll\.so|win32u\.so' | tr '\n' ' ' || true
}
for bin in "$wine" "$wine_dir/opt/wine-stable/bin/wineserver" "$unix"/{ntdll,win32u,winex11,winevulkan,opengl32,dwrite,bcrypt,ws2_32,nsiproxy,mountmgr}.so; do
  [ -e "$bin" ] || { missing+=("$(basename "$bin") (not in the wine packages)"); continue; }
  libs="$(not_found "$bin")"
  [ -z "$libs" ] || missing+=("libraries $(basename "$bin") needs: $libs")
done
for so in "$unix"/*.so; do
  case "$(basename "$so")" in ntdll.so|win32u.so|winex11.so|winevulkan.so|opengl32.so|dwrite.so|bcrypt.so|ws2_32.so|nsiproxy.so|mountmgr.so) continue ;; esac
  libs="$(not_found "$so")"
  [ -z "$libs" ] || notes+=("$(basename "$so") (unused by the game) lacks: $libs")
done
libs="$(not_found "$xdo_dir/usr/bin/xdotool" "$xdo_dir/usr/lib/x86_64-linux-gnu")"
[ -z "$libs" ] || missing+=("libraries xdotool needs: $libs")
for tool in unzip python3 sha256sum; do command -v "$tool" >/dev/null || missing+=("$tool"); done
if ! ffmpeg -hide_banner -devices 2>/dev/null | grep -q x11grab; then missing+=("ffmpeg with x11grab (screenshots)"); fi

for n in "${notes[@]}"; do say "note: $n"; done
if [ ${#missing[@]} -gt 0 ]; then
  for m in "${missing[@]}"; do say "missing: $m"; done
  die "the host lacks the items above; they need a system install (ask the host's owner)"
fi
say "ready: Wine $("$wine" --version 2>/dev/null) at $wine, xdotool $xdo_dir/xdotool"
