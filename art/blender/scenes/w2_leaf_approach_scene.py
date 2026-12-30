"""Matched roof views of Dam Run at d 740, exactly 100 m upstream of the hinge.

Build the paired sheet with system Python (BLENDER is the kit's executable):
  python3 w2_leaf_approach_scene.py --sheet <output.jpg>
Both detail panels are centre crops, sampled again at full resolution. No
camera translation, model scaling, added lamp flares or pose-dependent light.
"""
import math
from pathlib import Path
import sys

PLAYER_EYE = (-1.8, 4.8, 40)
PLAYER_LOOK = (0, 3.7, -60)
CROP = 8


def build():
    import w2_dam as dam
    return dam.dam_scene(scale_van=False)


def backdrop():
    import kit
    import w2_dam as dam

    dam.roof_view_context(roof_top=3.2, player_only=False, sky_offset=-.23)
    # The crest road continues after the moving span.
    far_concrete = kit.mat("distant_shoulder","A89E8F")
    far_asphalt = kit.mat("distant_pavement","756F72")
    far_paint = kit.mat("distant_stripes","D1C7B3")
    dam.box("far_crest", (10.2,1.4,144), (0,-.71,-148), far_concrete, .03)
    dam.box("far_pavement", (9,.08,144), (0,-.04,-148), far_asphalt, .01)
    marks = []
    for x in (-4.3,4.3):
        marks.append([(x-.08,-76),(x+.08,-76),(x+.08,-220),(x-.08,-220)])
    for z in range(-80,-219,-12):
        marks.append([(-.08,z),(.08,z),(.08,z-4),(-.08,z-4)])
    dam.paint("far_markings", marks, .002, far_paint)
    # Fade the distant review geometry into the photographed horizon.
    # Both poses use the same materials and the same range beyond the span.
    for material in (far_concrete, far_asphalt, far_paint, kit.mat("review_reservoir","487174")):
        tree = material.node_tree
        surface = tree.nodes.get("Material Output").inputs["Surface"]
        shader = surface.links[0].from_socket
        distance = tree.nodes.new("ShaderNodeCameraData").outputs["View Distance"]
        haze = tree.nodes.new("ShaderNodeMapRange")
        haze.inputs["From Min"].default_value = 126
        haze.inputs["From Max"].default_value = 230
        haze.interpolation_type = "SMOOTHSTEP"
        mix = tree.nodes.new("ShaderNodeMixShader")
        tree.links.new(distance,haze.inputs["Value"])
        tree.links.new(haze.outputs[0],mix.inputs[0])
        tree.links.new(shader,mix.inputs[1])
        tree.links.new(tree.nodes.new("ShaderNodeBsdfTransparent").outputs[0],mix.inputs[2])
        tree.links.new(mix.outputs[0],surface)


def pose(pier, leaf, angle):
    leaf.rotation_euler.x = math.radians(angle)
    for obj in pier.children_recursive:
        if obj.name.startswith("light_stop_"):
            obj.hide_render = angle == 0
        elif obj.name.startswith("light_go_"):
            obj.hide_render = angle != 0


def aim_from_roof(camera):
    import kit
    camera.location = kit.g(*PLAYER_EYE)
    camera.rotation_euler = (kit.g(*PLAYER_LOOK)-camera.location).to_track_quat("-Z","Y").to_euler()
    camera.data.clip_end = 900
    camera.data.sensor_fit = "HORIZONTAL"
    camera.data.sensor_width = 36
    camera.data.lens = 18


def review_context():
    """Also support make.py --script: its eye and player panels show down and up."""
    import bpy
    backdrop()
    def choose_pose(scene, *args):
        if scene.camera.type == "CAMERA" and scene.camera.data.type == "PERSP":
            aim_from_roof(scene.camera)
            angle = 0 if Path(scene.render.filepath).stem == "eye" else 30
            pose(bpy.data.objects["w2_pier"], bpy.data.objects["w2_leaf"], angle)
    bpy.app.handlers.render_pre.append(choose_pose)


def render_frames(folder, width):
    import bpy
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    import kit

    bpy.ops.wm.read_factory_settings(use_empty=True)
    pier, leaf = build()
    backdrop()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.resolution_x = width
    scene.render.resolution_y = width*9//16
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Morning fill")
    scene.world.color = (.58,.63,.74)
    scene.view_settings.view_transform = "Standard"
    sun = bpy.data.lights.new("Crest sun", "SUN")
    sun.energy = 2.8
    sun.color = (1,.85,.70)
    sun.angle = math.radians(5)
    light = bpy.data.objects.new(sun.name, sun)
    scene.collection.objects.link(light)
    light.rotation_euler = kit.g(.60,-.70,-.28).to_track_quat("-Z","Y").to_euler()

    camera = bpy.data.objects.new("Trailer roof", bpy.data.cameras.new("Trailer roof"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    aim_from_roof(camera)
    for angle in (0,30):
        pose(pier, leaf, angle)
        for frame, magnification in (("roof",1), ("detail",CROP)):
            camera.data.lens = 18*magnification
            scene.render.filepath = str(folder / f"{frame}-{angle}.png")
            bpy.ops.render.render(write_still=True)


def sheet():
    import argparse
    import os
    import shutil
    import subprocess
    import tempfile
    from PIL import Image, ImageDraw, ImageFont

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sheet", type=Path, required=True)
    parser.add_argument("--width", type=int, default=1200, help="pixels per panel")
    args = parser.parse_args()
    blender = os.environ.get("BLENDER") or shutil.which("blender")
    if not blender:
        parser.error("Set BLENDER to the Blender executable")
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        subprocess.run([blender,"-b","-t","8","--python-exit-code","1","-P",
                        str(Path(__file__).resolve()),"--",tmp,str(args.width)], check=True)
        w, h = args.width, args.width*9//16
        gap, label = 8, 44
        page = Image.new("RGB", (2*w+gap,2*(h+label)+gap), "#252830")
        draw = ImageDraw.Draw(page)
        font = ImageFont.load_default(size=21)
        for row, frame in enumerate(("roof","detail")):
            for col, angle in enumerate((0,30)):
                x, y = col*(w+gap), row*(h+label+gap)
                view = "Trailer roof   /   100 m to hinge   /   eye 4.8 m   /   90° horizontal" if row == 0 else f"Same viewpoint   /   {CROP}x centre crop"
                draw.text((x+12,y+8), f"{angle}°    {view}", fill="#F1EDE5", font=font)
                with Image.open(folder / f"{frame}-{angle}.png") as im:
                    page.paste(im, (x,y+label))
        args.sheet.parent.mkdir(parents=True,exist_ok=True)
        page.save(args.sheet, quality=94)


if __name__ == "__main__":
    if "--" in sys.argv:
        directory, panel_width = sys.argv[sys.argv.index("--")+1:]
        render_frames(Path(directory), int(panel_width))
    else:
        sheet()
