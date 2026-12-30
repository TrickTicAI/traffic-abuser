#!/usr/bin/env python3
"""Compare a Windows game executable with the Godot release template it was
exported from, allowing only the resource section (icon, version text) to
differ:

    pe_sections.py GAME_EXE TEMPLATE_EXE [ICON]

Prints one line per section and exits non-zero when any section other than
.rsrc differs, when the section lists differ, or (with ICON) when the game
executable's resources do not contain the icon (ICON: an .ico, whose every
image must be there, or a PNG).
Godot 4.7 writes the icon and version resources itself on export
(application/modify_resources); the program code must stay the template's.
"""
import struct
import sys


def sections(path):
    data = open(path, "rb").read()
    if data[:2] != b"MZ":
        raise SystemExit(f"{path}: not an MZ executable")
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    if data[pe:pe + 4] != b"PE\0\0":
        raise SystemExit(f"{path}: no PE header")
    count = struct.unpack_from("<H", data, pe + 6)[0]
    optional = struct.unpack_from("<H", data, pe + 20)[0]
    table = pe + 24 + optional
    out = {}
    for i in range(count):
        entry = table + 40 * i
        name = data[entry:entry + 8].rstrip(b"\0").decode("ascii", "replace")
        size, offset = struct.unpack_from("<II", data, entry + 16)
        out[name] = data[offset:offset + size]
    return data, out


def icon_images(data):
    """The images of an .ico file, or the file itself when it is a PNG."""
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return [data]
    reserved, kind, count = struct.unpack_from("<HHH", data, 0)
    if reserved != 0 or kind != 1 or count == 0:
        return []
    images = []
    for i in range(count):
        size, offset = struct.unpack_from("<II", data, 6 + 16 * i + 8)
        images.append(data[offset:offset + size])
    return images


def check_icon(path, rsrc):
    """Each image of the icon (an .ico: every size) must be in the resources;
    a PNG icon only needs some PNG image there (Godot resizes it)."""
    data = open(path, "rb").read()
    images = icon_images(data)
    if not images:
        print(f"FAILED: {path} is neither an .ico nor a PNG")
        return 1
    if len(images) == 1 and images[0] is data:
        if b"\x89PNG\r\n\x1a\n" not in rsrc:
            print("FAILED: the executable's resources hold no PNG icon image")
            return 1
        print("   .rsrc: holds a PNG icon image")
        return 0
    missing = [i for i, image in enumerate(images) if image not in rsrc]
    if missing:
        print(f"FAILED: {len(missing)} of the {len(images)} images of {path} are not in the executable's resources")
        return 1
    print(f"   .rsrc: holds all {len(images)} images of the icon")
    return 0


def main():
    if len(sys.argv) not in (3, 4):
        raise SystemExit(__doc__)
    game_data, game = sections(sys.argv[1])
    _, template = sections(sys.argv[2])
    status = 0
    if list(game) != list(template):
        print(f"FAILED: section lists differ: {list(game)} vs {list(template)}")
        return 1
    for name in game:
        same = game[name] == template[name]
        if name == ".rsrc":
            print(f"   {name}: {'same as template' if same else 'rewritten (icon and version)'}")
        elif same:
            print(f"   {name}: identical to template")
        else:
            print(f"FAILED: {name} differs from the template")
            status = 1
    if len(sys.argv) == 4:
        status |= check_icon(sys.argv[3], game.get(".rsrc", b""))
    return status


if __name__ == "__main__":
    sys.exit(main())
