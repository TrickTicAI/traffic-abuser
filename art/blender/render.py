"""Blender entry: build one Traffic Abuser model, check its hull against the
mesh, render the review views, optionally export GLB.
Invoked by make.py: blender -b -P render.py -- <model.py> <frames dir> [--glb out.glb]
Writes into the frames dir: 0-3.png (orthographic), eye.png, player.png (from a
truck roof), hull0-1.png (hull wireframe over the model), dimensions.json,
triangles, hull.json and hull_check.json."""

import argparse
import importlib.util
import json
import math
from pathlib import Path
import sys
import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
parser = argparse.ArgumentParser()
parser.add_argument("script", type=Path)
parser.add_argument("frames", type=Path)
parser.add_argument("--glb", type=Path)
parser.add_argument("--skip-sheet", action="store_true")
parser.add_argument("--size", type=int, default=480)
parser.add_argument("--night", action="store_true",
                    help="dark world and dim studio lamps, so the model's own lights carry the picture")
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
bpy.ops.wm.read_factory_settings(use_empty=True)
import kit  # noqa: E402  (after the factory reset)

spec = importlib.util.spec_from_file_location("model", args.script)
model = importlib.util.module_from_spec(spec)
spec.loader.exec_module(model)
model.build()
import hullcheck  # noqa: E402
hull_record = kit.hull_record(args.script.stem)
(args.frames / "hull.json").write_text(json.dumps(hull_record, indent=2) + "\n")
hull_report = hullcheck.check(kit.parts, hull_record)
(args.frames / "hull_check.json").write_text(json.dumps(hull_report, indent=2, default=lambda v: v.item() if hasattr(v, "item") else str(v)) + "\n")
if getattr(model, "ANIMATED", False):
    from hands_review import render_animated
    render_animated(model, args)
    sys.exit(0)
root = kit.finish(args.script.stem)
objs = [o for o in bpy.data.objects if o.type == "MESH"]

if args.glb:
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    for o in root.children_recursive:  # meshes and moving-part empties
        o.select_set(True)
    # A model can set GLB_IMAGES = False when the game supplies its textures
    # (shared, compressed once) instead of each GLB carrying its own copy.
    image_format = "AUTO" if getattr(model, "GLB_IMAGES", True) else "NONE"
    bpy.ops.export_scene.gltf(filepath=str(args.glb), export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_animations=False,
                              export_image_format=image_format)

scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 24
scene.cycles.use_denoising = True
scene.render.resolution_x = scene.render.resolution_y = args.size
scene.render.film_transparent = True
world = bpy.data.worlds.new("Studio")
world.color = (0.012, 0.016, 0.03) if args.night else (0.75, 0.78, 0.84)
scene.world = world
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "Medium High Contrast"

low = Vector((1e9,) * 3)
high = Vector((-1e9,) * 3)
for o in objs:
    for c in o.bound_box:
        p = o.matrix_world @ Vector(c)
        low = Vector(map(min, low, p))
        high = Vector(map(max, high, p))
size = high - low
# Godot x, y, z extents (Blender x, z, y).
(args.frames / "dimensions.json").write_text(json.dumps([round(size.x, 3), round(size.z, 3), round(size.y, 3)]))
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
(args.frames / "triangles").write_text(str(tris))
target = (low + high) * 0.5
span = max(size.x, size.y, size.z)
# A model can define review_context(): it adds things that show scale in the
# sheet only (a van-sized box, a container beside a crane). It runs after the
# export, the size and the triangle count, so it is never part of the model.
if hasattr(model, "review_context"):
    model.review_context()


def aim(o):
    o.rotation_euler = (target - o.location).to_track_quat("-Z", "Y").to_euler()


for label, xyz, power in [("Key", (-2, 3, 4), 380), ("Fill", (3, 1, 2), 180), ("Rim", (1, -3, 3), 260), ("Back", (2, -3, 1.5), 160)]:
    lamp = bpy.data.lights.new(label, "AREA")
    lamp.energy, lamp.size = power * span**2 * 0.25 * (0.05 if args.night else 1.0), 1.2 * span
    o = bpy.data.objects.new(label, lamp)
    scene.collection.objects.link(o)
    o.location = target + Vector(xyz) * span
    aim(o)
camera = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(camera)
camera.data.type = "ORTHO"
# Large scenery (a 70 m crane, a 150 m review scene) stands farther than
# Blender's default 100 m far clip from a camera placed three spans away.
camera.data.clip_end = max(100.0, span * 8.0)
scene.camera = camera
# Front is Blender +Y (Godot -z). Views: three-quarter front-left, left profile, rear, three-quarter rear-right.
views = [(-38, 18), (-90, 2), (180, 4), (140, 24)]
for i, (yaw, pitch) in enumerate(views):
    a, p = math.radians(yaw), math.radians(pitch)
    d = Vector((math.sin(a) * math.cos(p), math.cos(a) * math.cos(p), math.sin(p)))
    camera.location = target + d * span * 3
    aim(camera)
    bpy.context.view_layer.update()
    # Fit the ortho frame to the projected extent.
    right = camera.matrix_world.to_3x3() @ Vector((1, 0, 0))
    up = camera.matrix_world.to_3x3() @ Vector((0, 1, 0))
    corners = [Vector((x, y, z)) for x in (low.x, high.x) for y in (low.y, high.y) for z in (low.z, high.z)]
    w = max(abs((c - target).dot(right)) for c in corners) * 2
    h = max(abs((c - target).dot(up)) for c in corners) * 2
    camera.data.ortho_scale = max(w, h) * 1.08
    scene.render.filepath = str(args.frames / f"{i}.png")
    bpy.ops.render.render(write_still=True)

# An eye-level perspective view, like the reference pictures' cameras: front
# three-quarter, from a little above the road, wide frame.
cam = bpy.data.objects.new("Eye", bpy.data.cameras.new("Eye"))
scene.collection.objects.link(cam)
cam.data.lens = 28
cam.data.clip_end = max(100.0, span * 8.0)
scene.camera = cam
scene.render.resolution_x = args.size * 2
scene.render.resolution_y = round(args.size * 1.33)
height = size.z
reach = max(size.x, size.y)
# A model can set EYE_YAW (degrees; the default looks at the front of a vehicle,
# which faces -z in the game) and EYE_HEIGHT (metres above the road).
a = math.radians(getattr(model, "EYE_YAW", -32))
eye_target = Vector((target.x, target.y, low.z + height * 0.45))
# EYE_TARGET = (x, y, z) in the Godot model frame aims the eye view at a point
# (for a small model with a long beam or effect that stretches the bounds).
if hasattr(model, "EYE_TARGET"):
    eye_target = kit.g(*model.EYE_TARGET)
eye_h = getattr(model, "EYE_HEIGHT", max(1.7, height * 0.35))
cam.location = eye_target + Vector((math.sin(a), math.cos(a), 0)) * reach * getattr(model, "EYE_DISTANCE", 1.25)
cam.location.z = low.z + eye_h
cam.rotation_euler = (eye_target - cam.location).to_track_quat("-Z", "Y").to_euler()
scene.render.filepath = str(args.frames / "eye.png")
bpy.ops.render.render(write_still=True)

# The player's view: eye height on a 3.2 m van roof one lane over, behind the
# model (traffic and the player travel toward -z). A model can set
# PLAYER_VIEW = (x, y, z) in its Godot frame, relative to the model's centre
# on the road.
cam.data.lens = 18  # about the game's 90 degree field of view
scene.render.resolution_x = args.size * 2
scene.render.resolution_y = round(args.size * 1.125)
centre = Vector((target.x, target.y, low.z))
px, py, pz = getattr(model, "PLAYER_VIEW", (3.6, 3.2 + 1.62, size.y / 2 + 10.0))
cam.location = centre + Vector((px, -pz, py))
look = Vector((target.x, target.y, low.z + max(height * 0.5, 1.0)))
# Scenery says where the player really is: PLAYER_EYE = (x, y, z) is the eye
# in the Godot model frame itself (not relative to the bounds), and
# PLAYER_LOOK = (x, y, z) the point it looks at (default: the bounds' centre).
if hasattr(model, "PLAYER_EYE"):
    cam.location = kit.g(*model.PLAYER_EYE)
if hasattr(model, "PLAYER_LOOK"):
    look = kit.g(*model.PLAYER_LOOK)
cam.rotation_euler = (look - cam.location).to_track_quat("-Z", "Y").to_euler()
scene.render.filepath = str(args.frames / "player.png")
bpy.ops.render.render(write_still=True)

# Hull wireframe over the model.
wire = bpy.data.materials.new("hull_wire")
bsdf = wire.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (1, 0.05, 0.3, 1)
bsdf.inputs["Emission Color"].default_value = (1, 0.05, 0.3, 1)
bsdf.inputs["Emission Strength"].default_value = 6
hullcheck.draw(hull_record, wire)
scene.camera = camera
scene.render.resolution_x = scene.render.resolution_y = args.size
for i, (yaw, pitch) in enumerate([(-90, 2), (140, 24)]):
    a, p = math.radians(yaw), math.radians(pitch)
    d = Vector((math.sin(a) * math.cos(p), math.cos(a) * math.cos(p), math.sin(p)))
    camera.location = target + d * span * 3
    aim(camera)
    bpy.context.view_layer.update()
    right = camera.matrix_world.to_3x3() @ Vector((1, 0, 0))
    up = camera.matrix_world.to_3x3() @ Vector((0, 1, 0))
    corners = [Vector((x, y, z)) for x in (low.x, high.x) for y in (low.y, high.y) for z in (low.z, high.z)]
    w = max(abs((c - target).dot(right)) for c in corners) * 2
    h = max(abs((c - target).dot(up)) for c in corners) * 2
    camera.data.ortho_scale = max(w, h) * 1.08
    scene.render.filepath = str(args.frames / f"hull{i}.png")
    bpy.ops.render.render(write_still=True)
