"""Render a Traffic Abuser model's review sheet and optionally export its GLB,
its provenance record and its collision hull.

  export BLENDER=~/.local/opt/blender-5.3.0-linux-x64/blender
  python3 art/blender/make.py dump --sheet .local/art/dump-r1.jpg \
      --input art/inputs/ref-dump.json
  python3 art/blender/make.py dump --sheet art/review/final/dump.jpg \
      --input art/inputs/ref-dump.json --export assets/models/dump.glb

The sheet puts the reference picture beside an eye-level render and the
player's view from a truck roof, then four orthographic views, then the hull
drawn as a wireframe over the model with the hull check's result. --export
also writes <name>.json (record, with the hull check) and <name>.hull.json
(the collision hull, built by the same script as the model). It refuses to
export a model whose hull check fails unless --allow-hull-failure is given.
"""

import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def _text_panel(lines, size):
    panel = Image.new("RGBA", size, "#2C2F35")
    draw = ImageDraw.Draw(panel)
    font = ImageFont.load_default(size=16)
    y = 8
    for line in lines:
        draw.text((10, y), line, fill="#E8E4DE", font=font)
        y += 20
    return panel


def hull_lines(report):
    if not report.get("checked"):
        return ["Hull check: not checked (" + report.get("reason", "") + ")"]
    lines = ["Hull check: " + ("PASS" if report["ok"] else "FAIL")]
    for o in report["outside"]:
        lines.append(f"  outside hull by {o['by_m']} m: {o['part']} at {o['at']}")
    for o in report.get("thick", []):
        lines.append(f"  looks-only part thicker than 0.25 m: {o['part']} ({o['min_extent_m']} m)")
    for o in report["overreach"]:
        lines.append(f"  hull beyond the look by {o['by_m']} m: {o['shape']} at {o['at']}")
    for t in report["tops"]:
        lines.append(f"  top {t['top']}: worst {t['worst_m']} m" + ("" if t["ok"] else f" at x,z {t['at_xz']} (FAIL)"))
    h = report["hollow"]
    if h["points"]:
        lines.append(f"  hollow inside the look: {h['points']} points, {h['box_min']} .. {h['box_max']}")
    return lines


def sheet(frames, reference, dest, title, report, night=False):
    """Row 1: the reference beside an eye-level view and the player's view from
    a truck roof. Row 2: four orthographic views. Row 3: the hull wireframe over
    the model from the side and three-quarter rear, and the hull check."""
    renders = [Image.open(frames / f"{i}.png").convert("RGBA") for i in range(4)]
    eye = Image.open(frames / "eye.png").convert("RGBA")
    player = Image.open(frames / "player.png").convert("RGBA")
    hulls = [Image.open(frames / f"hull{i}.png").convert("RGBA") for i in range(2)]
    s = renders[0].width
    top_h = eye.height
    player = player.resize((round(player.width * top_h / player.height), top_h), Image.Resampling.LANCZOS)
    ref = None
    if reference:
        ref = Image.open(reference).convert("RGB")
        ref = ref.resize((round(ref.width * top_h / ref.height), top_h), Image.Resampling.LANCZOS)
    row1 = (ref.width + 12 if ref else 0) + eye.width + 12 + player.width
    width = max(row1, 4 * s)
    canvas = Image.new("RGB", (width, 30 + top_h + 30 + s + 30 + s), "#05060A" if night else "#3A3D44")
    draw = ImageDraw.Draw(canvas)
    x = 0
    if ref:
        canvas.paste(ref, (0, 30))
        draw.text((10, 8), "Reference", fill="#E8E4DE")
        x = ref.width + 12
    canvas.paste(eye, (x, 30), eye)
    draw.text((x + 10, 8), title + " - eye level", fill="#E8E4DE")
    x += eye.width + 12
    canvas.paste(player, (x, 30), player)
    draw.text((x + 10, 8), "player's view from a truck roof", fill="#E8E4DE")
    y = 30 + top_h + 30
    draw.text((10, y - 22), "three-quarter front, profile, rear, three-quarter rear", fill="#E8E4DE")
    for i, im in enumerate(renders):
        canvas.paste(im, (i * s, y), im)
    y += s + 30
    draw.text((10, y - 22), "collision hull (magenta wireframe)", fill="#E8E4DE")
    for i, im in enumerate(hulls):
        canvas.paste(im, (i * s, y), im)
    panel = _text_panel(hull_lines(report), (width - 2 * s, s))
    canvas.paste(panel, (2 * s, y), panel)
    dest.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(dest, quality=88)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("model")
    p.add_argument("--sheet", type=Path, help="review sheet (optional for a hands animation export)")
    p.add_argument("--export", type=Path)
    p.add_argument("--input", action="append", type=Path, default=[])
    p.add_argument("--reference", type=Path, help="picture shown beside the renders (default: first --input)")
    p.add_argument("--size", type=int, default=480)
    p.add_argument("--script", type=Path,
                   help="render this script instead of models/<model>.py (a review scene of several "
                        "pieces together; sheet only, never exported)")
    p.add_argument("--night", action="store_true",
                   help="render in the dark, so the model's own lights carry the picture (review only)")
    p.add_argument("--allow-hull-failure", action="store_true",
                   help="export even when the hull check fails (say why in the model's docstring)")
    a = p.parse_args()
    script = a.script.resolve() if a.script else HERE / "models" / (a.model + ".py")
    if not a.sheet and not (a.model == "hands" and a.export):
        p.error("--sheet is required unless exporting hands")
    if a.script and a.export:
        p.error("--script renders a review scene; only models/<name>.py scripts are exported")
    blender = os.environ.get("BLENDER") or shutil.which("blender")
    if not blender:
        p.error("Set BLENDER to the user-local Blender executable")
    reference = a.reference
    if not reference and a.input:
        reference = a.input[0].parent / json.loads(a.input[0].read_text())["file"]
    with tempfile.TemporaryDirectory() as tmp:
        frames = Path(tmp)
        cmd = [blender, "-b", "-t", "8", "--python-exit-code", "1", "-P", str(HERE / "render.py"), "--",
               str(script), str(frames), "--size", str(a.size)]
        if a.export:
            cmd += ["--glb", str(frames / "model.glb")]
        if not a.sheet:
            cmd += ["--skip-sheet"]
        if a.night:
            cmd += ["--night"]
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL)
        report = json.loads((frames / "hull_check.json").read_text())
        hull = json.loads((frames / "hull.json").read_text())
        clips = frames / "animations.json"
        if a.sheet:
            if clips.exists():
                from hands_sheet import sheets
                sheets(frames, reference, a.sheet, json.loads(clips.read_text()))
            else:
                sheet(frames, reference, a.sheet, a.model, report, a.night)
        dims = json.loads((frames / "dimensions.json").read_text())
        tris = int((frames / "triangles").read_text())
        print(f"{a.model}: {dims} m, {tris} triangles -> {a.sheet}")
        print("\n".join(hull_lines(report)))
        if a.export and report.get("checked") and not report["ok"] and not a.allow_hull_failure:
            raise SystemExit("hull check failed: fix the model or its hull (or pass --allow-hull-failure)")
        if a.export:
            data = (frames / "model.glb").read_bytes()
            inputs = []
            for path in a.input:
                info = json.loads(path.read_text())
                image = path.parent / info["file"]
                if hashlib.sha256(image.read_bytes()).hexdigest() != info["sha256"]:
                    raise ValueError(f"Input digest mismatch: {image}")
                inputs.append({**info, "file": str(image.resolve().relative_to(ROOT))})
            a.export.parent.mkdir(parents=True, exist_ok=True)
            a.export.write_bytes(data)
            record = {
                "file": a.export.name,
                "source": str(script.relative_to(ROOT)),
                "dimensions_m_xyz": dims,
                "bytes": len(data),
                "triangles": tris,
                "sha256": hashlib.sha256(data).hexdigest(),
                "date": datetime.now(timezone.utc).date().isoformat(),
                "inputs": inputs,
                "hull_check": report,
            }
            if clips.exists():
                record["animations"] = list(json.loads(clips.read_text()))
                record["loops"] = json.loads((frames / "loops.json").read_text())
            a.export.with_suffix(".json").write_text(json.dumps(record, indent=2) + "\n")
            hull["source"] = str(script.relative_to(ROOT))
            a.export.with_suffix(".hull.json").write_text(json.dumps(hull, indent=2) + "\n")
            print(f"exported {a.export} ({len(data)} bytes)")


if __name__ == "__main__":
    main()
