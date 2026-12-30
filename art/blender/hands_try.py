"""The quick loop for authoring the runner's hand clips: measure them against
the game's screen rules, and look at every frame from the eye.

  export BLENDER=~/.local/opt/blender-5.3.0-linux-x64/blender
  python3 art/blender/hands_try.py                    # every clip: the rules
  python3 art/blender/hands_try.py --clips jog,run --out .local/hands/try1
  python3 art/blender/hands_try.py --clips run --out .local/hands/try1 --fov 70,110 --video
  python3 art/blender/hands_try.py --glb .local/hands/trial.glb   # a GLB to try in the game

It prints the report of hands_check.py (rules in its docstring) and exits 1
when a rule fails. With --out it also writes, per clip and field of view,
<clip>-<fov>.jpg: every frame from the eye on the game's 16:9 view, in order,
with the frame number, the crosshair box (red), the HUD's hands line
(yellow, full width; solid where it binds, |x| < 0.80 of the height) and the
view's centre lines. --video adds <clip>-<fov>.mp4 at 30 frames a second
(loops repeated to about two seconds). The pictures are fast studio renders
on a flat night-blue ground, not the game's lighting: the final look is the
game's (tools/capture).

This is the working tool. The model's record and review sheet still come
from make.py (hands --export ...), which the lead runs once at integration.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
CENTRE_HALF_WIDTH, CENTRE_TOP, CENTRE_BOTTOM = 0.27, 0.38, 0.59
HANDS_TOP, HANDS_HALF_WIDTH = 0.62, 0.80
GROUND = "#141a26"


def guides(im):
    w, h = im.size
    d = ImageDraw.Draw(im)
    cx = w / 2
    d.line([(cx, 0), (cx, h)], fill="#33415c")
    d.line([(0, h / 2), (w, h / 2)], fill="#33415c")
    d.line([(0, HANDS_TOP * h), (w, HANDS_TOP * h)], fill="#7a6a1e")
    d.line([(cx - HANDS_HALF_WIDTH * h, HANDS_TOP * h), (cx + HANDS_HALF_WIDTH * h, HANDS_TOP * h)], fill="#f2d028", width=2)
    d.rectangle([cx - CENTRE_HALF_WIDTH * h, CENTRE_TOP * h, cx + CENTRE_HALF_WIDTH * h, CENTRE_BOTTOM * h], outline="#ff4a3d", width=2)


def framed(path, label):
    raw = Image.open(path).convert("RGBA")
    im = Image.new("RGBA", raw.size, GROUND)
    guides(im)
    im = Image.alpha_composite(im, raw).convert("RGB")
    ImageDraw.Draw(im).text((6, 4), label, fill="#f0ece6", font=ImageFont.load_default(size=max(12, raw.height // 16)))
    return im


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--clips", default="", help="comma-separated; every clip when empty")
    p.add_argument("--out", type=Path, help="folder for the frame sheets (and videos)")
    p.add_argument("--fov", default="90", help="fields of view to draw, comma-separated (the rules always use 70, 90 and 110)")
    p.add_argument("--size", type=int, default=640, help="width of one drawn frame")
    p.add_argument("--every", type=int, default=1, help="draw every n-th frame")
    p.add_argument("--columns", type=int, default=6)
    p.add_argument("--video", action="store_true")
    p.add_argument("--glb", type=Path, help="also export a trial GLB here (never the game's own file)")
    p.add_argument("--json", type=Path, help="also keep the full report here")
    a = p.parse_args()
    blender = os.environ.get("BLENDER") or shutil.which("blender") or str(Path.home() / ".local/opt/blender-5.3.0-linux-x64/blender")
    if not Path(blender).exists():
        p.error("Set BLENDER to the user-local Blender executable")
    if a.glb and a.glb.resolve() == (HERE.parents[1] / "assets/models/hands.glb").resolve():
        p.error("the game's hands.glb is exported with make.py at integration, not from here")
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        cmd = [blender, "-b", "-t", "8", "--python-exit-code", "1", "-P", str(HERE / "hands_check.py"), "--",
               "--report", str(tmp / "report.json"), "--clips", a.clips, "--fov", a.fov, "--size", str(a.size), "--every", str(a.every)]
        if a.glb:
            a.glb.parent.mkdir(parents=True, exist_ok=True)
            cmd += ["--glb", str(a.glb.resolve())]
        if a.out:
            cmd += ["--frames", str(tmp / "frames")]
        run = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if run.returncode != 0 or not (tmp / "report.json").exists():
            print(run.stdout[-6000:])
            raise SystemExit("hands_check.py failed in Blender (output above)")
        report = json.loads((tmp / "report.json").read_text())
        if a.json:
            a.json.parent.mkdir(parents=True, exist_ok=True)
            a.json.write_text(json.dumps(report, indent=1) + "\n")
        for clip, e in report["clips"].items():
            tops = " ".join(f"{fov}:{v['top']:.2f}" for fov, v in e["fov"].items())
            seen = e["fov"]["90"]["in_view"]
            line = f"{clip:17s}{e['frames']:3d} f  top y {tops}  in view l {seen['l']:.2f} r {seen['r']:.2f}"
            for side in ("l", "r"):
                w = e[f"wrist_{side}"]
                line += (f"  {side}: fwd {w['forward_m'][0]:.2f}..{w['forward_m'][1]:.2f} up {w['up_m'][0]:.2f}..{w['up_m'][1]:.2f}"
                         f" y {w['screen_y'][0]:.2f}..{w['screen_y'][1]:.2f} {w['peak_speed_m_s']:.1f} m/s")
            for which in ("starts", "ends"):
                if which in e:
                    line += f"  {which} {e[which]['on'][0]}: {e[which]['gap_m'] * 100:.1f} cm {e[which]['gap_degrees']:.0f} deg"
            if e.get("placeholder"):
                line += "  PLACEHOLDER"
            print(line)
            for note in e.get("notes", []):
                print(f"{'':17s}note: {note}")
        for w in report["warnings"]:
            print("warning:", w)
        for f in report["failures"]:
            print("FAIL:", f)
        if a.out:
            a.out.mkdir(parents=True, exist_ok=True)
            frames = tmp / "frames"
            for clip, e in report["clips"].items():
                for fov in [f"{float(f):g}" for f in a.fov.split(",")]:
                    files = sorted(frames.glob(f"{clip}-{fov}-*.png"))
                    if not files:
                        continue
                    tiles = [framed(f, f"{clip} {int(f.stem[-3:])}/{e['frames']}  fov {fov}") for f in files]
                    tw, th = tiles[0].size
                    cols = min(a.columns, len(tiles))
                    rows = (len(tiles) + cols - 1) // cols
                    sheet = Image.new("RGB", (cols * tw + (cols - 1) * 4, rows * th + (rows - 1) * 4), "#05060a")
                    for i, tile in enumerate(tiles):
                        sheet.paste(tile, ((i % cols) * (tw + 4), (i // cols) * (th + 4)))
                    dest = a.out / f"{clip}-{fov}.jpg"
                    sheet.save(dest, quality=88)
                    print("wrote", dest)
                    if a.video and shutil.which("ffmpeg"):
                        with tempfile.TemporaryDirectory() as vt:
                            order = tiles[:-1] if e["loop"] and len(tiles) > 1 else tiles
                            repeat = max(1, round(60 / max(1, len(order) * a.every))) if e["loop"] else 1
                            n = 0
                            for _ in range(repeat):
                                for tile in order:
                                    for _ in range(a.every):
                                        tile.save(Path(vt) / f"{n:05d}.png")
                                        n += 1
                            video = a.out / f"{clip}-{fov}.mp4"
                            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-framerate", "30", "-i", str(Path(vt) / "%05d.png"),
                                            "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", str(video)], check=True)
                            print("wrote", video)
        if report["placeholder"]:
            print("placeholder clips:", ", ".join(report["placeholder"]))
        if report["failures"]:
            raise SystemExit(1)


if __name__ == "__main__":
    main()
