"""Render either burst comparison with identical roof cameras and labelled detail crops.

Run with system Python and BLENDER set, e.g. python3 burst_roof_sheet.py dump_rear_scene.
"""
import importlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ART = HERE.parents[1]
SCENES = ("dump_rear_scene", "w2_gust_band_approach_scene")


def render(name, frames):
    import bpy

    sys.path[:0] = [str(HERE.parent), str(HERE)]
    import kit
    bpy.ops.wm.read_factory_settings(use_empty=True)
    script = importlib.import_module(name)
    script.build()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "Medium High Contrast"
    scene.world = bpy.data.worlds.new("Dawn")
    script.review_context()
    cam = bpy.data.objects.new("Roof eye", bpy.data.cameras.new("Roof eye"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.lens, cam.data.sensor_width, cam.data.clip_end = 18,36,750
    cam.data.sensor_fit = "HORIZONTAL"
    scene.render.resolution_x, scene.render.resolution_y = 1920,1080
    scene.render.resolution_percentage = 100
    for i, (label, eye, look) in enumerate(script.VIEWS):
        cam.location = kit.g(*eye)
        cam.rotation_euler = (kit.g(*look)-cam.location).to_track_quat("-Z","Y").to_euler()
        scene.render.filepath = str(frames / f"{i}.png")
        bpy.ops.render.render(write_still=True)
    (frames/"labels.json").write_text(json.dumps([view[0] for view in script.VIEWS]))


def compose(name, frames, output):
    from PIL import Image, ImageDraw, ImageFont, ImageOps

    dump = name == "dump_rear_scene"
    ref_width = 520 if dump else 0
    width, height, gap = 920, 518, 18
    title = "Lowered tipper" if dump else "Sand crossing the highway"
    canvas = Image.new("RGB", (ref_width+2*width+4*gap, 1080), "#272A30")
    draw = ImageDraw.Draw(canvas)
    heading, label = (ImageFont.load_default(size=s) for s in (31,20))
    def caption(x, y, text, font=label):
        draw.text((x,y),text,font=font,fill="#F1EEE9")
    caption(gap,12,title,heading)
    caption(gap,57,"Trailer roof   /   eye 4.8 m   /   horizontal field of view 90°")
    if dump:
        ref = Image.open(ART/"inputs/ref-dump.png").convert("RGB")
        caption(gap,106,"Reference   /   raised bed")
        canvas.paste(ImageOps.contain(ref,(ref_width-gap,height)),(gap,143))
        caption(gap,664,"Reference   /   tail and guard")
        rear = ref.crop((round(.69*ref.width),round(.54*ref.height),
                         round(.97*ref.width),round(.96*ref.height)))
        canvas.paste(ImageOps.contain(rear,(ref_width-gap,358)),(gap,699))
    for i, view in enumerate(json.loads((frames/"labels.json").read_text())):
        x = gap+ref_width+i*(width+gap)
        caption(x,106,view)
        source = Image.open(frames/f"{i}.png").convert("RGB")
        canvas.paste(source.resize((width,height),Image.Resampling.LANCZOS),(x,138))
        zoom = 3 if i == 0 else 2
        caption(x,666,f"Centre detail   /   {zoom}x")
        crop_w, crop_h = source.width/zoom, source.width/width*360/zoom
        cx,cy = source.width/2,source.height/2
        detail = source.crop((round(cx-crop_w/2),round(cy-crop_h/2),
                              round(cx+crop_w/2),round(cy+crop_h/2)))
        canvas.paste(detail.resize((width,360),Image.Resampling.LANCZOS),(x,702))
    canvas.save(output,quality=92)


if __name__ == "__main__":
    if "--" in sys.argv:
        name, directory = sys.argv[sys.argv.index("--")+1:]
        render(name, Path(directory))
    else:
        import argparse
        parser = argparse.ArgumentParser(description=__doc__)
        parser.add_argument("scene",choices=SCENES)
        parser.add_argument("--sheet",type=Path)
        args = parser.parse_args()
        blender = os.environ.get("BLENDER") or shutil.which("blender")
        if not blender:
            parser.error("Set BLENDER to the Blender executable")
        with tempfile.TemporaryDirectory() as tmp:
            subprocess.run([blender,"-b","-t","8","--python-exit-code","1","-P",
                            str(Path(__file__).resolve()),"--",args.scene,tmp],
                           check=True,stdout=subprocess.DEVNULL)
            compose(args.scene,Path(tmp),args.sheet or ART/"review/final"/(args.scene+".jpg"))
