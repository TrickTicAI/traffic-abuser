#!/usr/bin/env bash
# One-time, idempotent setup for tools/record.sh. Installs, without root, under
# ~/.local/opt/ta-capture (or $TA_CAPTURE_HOME):
#   xvfb-21.1.12-1ubuntu1.9/usr/bin/Xvfb             the virtual X server the game renders into
#   lavapipe-25.2.8-0ubuntu0.24.04.5/lvp_icd.json     Mesa's CPU Vulkan driver (libvulkan_lvp.so)
# Both come from the Ubuntu 24.04 (noble) archive packages xvfb and
# mesa-vulkan-drivers, are checked against pinned SHA-256 sums (the ones in
# noble's signed package index) and unpacked with dpkg-deb -x, not installed
# through dpkg. The user-local lavapipe lets recordings run where the system
# has no Vulkan driver (the validation-queue pods); on the host it is the same
# driver the system has.
#
#   tools/capture/setup.sh          # install or confirm; safe to run again
#
# It never installs system packages; it checks these and says what is missing:
# Godot 4.7 (godot on PATH, ~/.local/bin/godot or $GODOT), the Vulkan loader
# (libvulkan.so.1), LLVM 20 (libLLVM.so.20.1), ffmpeg/ffprobe with libx264,
# xauth, xkbcomp and the libraries Xvfb and lavapipe link to.
set -euo pipefail

root="${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"
POOL="http://archive.ubuntu.com/ubuntu/pool"
LP="https://launchpad.net/ubuntu/+archive/primary/+files"

say() { echo "setup: $*" >&2; }
die() { echo "setup: ERROR: $*" >&2; exit 1; }

[ "$(uname -m)" = "x86_64" ] || die "only x86_64 Linux is supported (this is $(uname -m))"
if [ -r /etc/os-release ]; then
  codename="$(. /etc/os-release && echo "${VERSION_CODENAME:-}")"
  [ "$codename" = "noble" ] || say "warning: the packages are built for Ubuntu 24.04 (noble); this host is '${codename:-unknown}'. Checking their libraries anyway."
fi

work=""
trap '[ -z "$work" ] || rm -rf "$work"' EXIT

# install_deb <dest dir> <deb file name> <sha256> <url...>: unpack a verified .deb into <dest dir>.
install_deb() {
  local dest="$1" deb="$2" sha="$3"
  shift 3
  if [ -d "$dest" ] && [ "$(cat "$dest/.sha256" 2>/dev/null)" = "$sha" ]; then
    say "$deb already installed in $dest"
    return
  fi
  command -v curl >/dev/null || die "curl is needed to download $deb"
  command -v dpkg-deb >/dev/null || die "dpkg-deb is needed to unpack $deb"
  mkdir -p "$root"
  work="$(mktemp -d "$root/.setup.XXXXXX")"
  local url got=""
  for url in "$@"; do
    say "downloading $url"
    if curl -fsSL --retry 2 -o "$work/$deb" "$url"; then got="$url"; break; fi
  done
  [ -n "$got" ] || die "could not download $deb"
  local sum
  sum="$(sha256sum "$work/$deb" | cut -d' ' -f1)"
  [ "$sum" = "$sha" ] || die "checksum mismatch for $deb: got $sum, expected $sha"
  say "checksum ok for $deb"
  mkdir "$work/x"
  dpkg-deb -x "$work/$deb" "$work/x"
  echo "$sha" >"$work/x/.sha256"
  rm -rf "$dest"
  mv "$work/x" "$dest"
  rm -rf "$work"
  work=""
  say "installed $dest"
}

# 1. Xvfb
XVFB_VERSION="21.1.12-1ubuntu1.9"
xvfb_deb="xvfb_${XVFB_VERSION}_amd64.deb"
xvfb_dir="$root/xvfb-$XVFB_VERSION"
install_deb "$xvfb_dir" "$xvfb_deb" 2011271eabcc2eb460e99995c5ef26e46633e87d04f570e305b62f178f7b452c \
  "$LP/$xvfb_deb" "$POOL/universe/x/xorg-server/$xvfb_deb"
xvfb="$xvfb_dir/usr/bin/Xvfb"
[ -x "$xvfb" ] || die "the xvfb package has no usr/bin/Xvfb"

# 2. lavapipe, with a driver manifest that names the library by absolute path
MESA_VERSION="25.2.8-0ubuntu0.24.04.5"
mesa_deb="mesa-vulkan-drivers_${MESA_VERSION}_amd64.deb"
lvp_dir="$root/lavapipe-$MESA_VERSION"
install_deb "$lvp_dir" "$mesa_deb" 899f3708357e1cec871de41f34ab62303ea003f1fff2a41999b792af5e09e065 \
  "$LP/$mesa_deb" "$POOL/main/m/mesa/$mesa_deb"
lvp_lib="$lvp_dir/usr/lib/x86_64-linux-gnu/libvulkan_lvp.so"
[ -f "$lvp_lib" ] || die "the mesa-vulkan-drivers package has no libvulkan_lvp.so"
api="$(sed -n 's/.*"api_version": *"\([0-9.]*\)".*/\1/p' "$lvp_dir/usr/share/vulkan/icd.d/lvp_icd.json")"
cat >"$lvp_dir/lvp_icd.json.tmp" <<EOF
{
    "ICD": {
        "api_version": "${api:-1.4.318}",
        "library_path": "$lvp_lib"
    },
    "file_format_version": "1.0.1"
}
EOF
mv -f "$lvp_dir/lvp_icd.json.tmp" "$lvp_dir/lvp_icd.json"

# 3. Host prerequisites (checked, never installed)
missing=()
for bin in "$xvfb" "$lvp_lib"; do
  libs="$(ldd "$bin" 2>/dev/null | grep 'not found' || true)"
  [ -z "$libs" ] || missing+=("libraries $(basename "$bin") needs: $(echo "$libs" | awk '{print $1}' | tr '\n' ' ')")
done
for tool in xauth xkbcomp ffmpeg ffprobe; do
  command -v "$tool" >/dev/null || missing+=("$tool")
done
if command -v ffmpeg >/dev/null && ! ffmpeg -hide_banner -encoders 2>/dev/null | grep libx264 >/dev/null; then
  missing+=("ffmpeg with libx264")
fi
loader=""
for d in /usr/lib/x86_64-linux-gnu /lib/x86_64-linux-gnu /usr/lib64 /usr/lib; do
  [ -e "$d/libvulkan.so.1" ] && { loader="$d/libvulkan.so.1"; break; }
done
[ -n "$loader" ] || missing+=("the Vulkan loader libvulkan.so.1 (package libvulkan1)")
godot="${GODOT:-$(command -v godot || echo "$HOME/.local/bin/godot")}"
[ -x "$godot" ] || missing+=("Godot 4.7 (godot on PATH, ~/.local/bin/godot or \$GODOT)")
[ ! -e /tmp/.X11-unix ] || [ -w /tmp/.X11-unix ] || missing+=("a writable /tmp/.X11-unix (X socket directory)")

if [ ${#missing[@]} -gt 0 ]; then
  for m in "${missing[@]}"; do say "missing: $m"; done
  die "the host lacks the items above; they need a system install (ask the host's owner)"
fi
say "ready: Xvfb $xvfb, Vulkan driver $lvp_dir/lvp_icd.json, Godot $godot"
