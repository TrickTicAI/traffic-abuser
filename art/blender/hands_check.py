"""Blender entry for hands_try.py: build the runner's hands, measure every clip
against the rules the game holds them to, and optionally export a trial GLB
and draw every frame from the eye (fast Workbench pictures, not the review
sheet).

    blender -b --python-exit-code 1 -P hands_check.py -- --report out.json
        [--clips run,jog] [--glb trial.glb] [--frames DIR --fov 90 --size 640 --every 1]

Camera space is the armature's: x right, y forward, z up, the eye at the
origin. The screen is 16:9; positions on it are in units of its height: x
across from the centre line, y down from the top (the units of
Hands.screen_outline and src/hud_layout.gd). The mount drops the hands by
0.20 * (tan(fov / 2) - 1) m, as the game does.

Rules, at fields of view 70, 90 and 110, on every frame of every clip:
  crosshair  no vertex inside the HUD's centre box: |x| < 0.27, 0.38 < y < 0.59
  near       a vertex nearer than 0.10 m to the eye plane is outside the view
             (2 cm clear of it), so the near plane never cuts a visible hole
  cuff       the open elbow end of each sleeve is outside the view
  band       SUSTAINED loops only: nothing above y = 0.62 within |x| < 0.80
             (the HUD's hands line)
  loop       LOOPS and ADDITIVE clips end on their first frame
  stride     STRIDE loops: an even frame count; the right hand furthest
             forward within a frame of t = 0; the left hand at t the mirror
             of the right at t + 0.5
  anchors    STARTS / ENDS: how far a one-shot's first or last frame is from
             the pose it names (reported; over 1 cm or 5 degrees is a warning:
             the game crossfades, so it is not a failure)
Reported for each clip as well: the top of the hands on screen, how far each
wrist travels on screen and in space, its peak speed, and how much of the
clip each hand is in view.
"""
import argparse
import importlib.util
import json
import math
from pathlib import Path
import sys

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))

FOVS = (70, 90, 110)
ASPECT = 16 / 9
CENTRE_HALF_WIDTH, CENTRE_TOP, CENTRE_BOTTOM = 0.27, 0.38, 0.59
HANDS_TOP, HANDS_HALF_WIDTH = 0.62, 0.80
NEAR_MIN = 0.10
CLEAR = 0.02
MOUNT_DROP = 0.20

parser = argparse.ArgumentParser()
parser.add_argument("--report", type=Path, required=True)
parser.add_argument("--clips", default="")
parser.add_argument("--glb", type=Path)
parser.add_argument("--frames", type=Path)
parser.add_argument("--fov", default="90")
parser.add_argument("--size", type=int, default=640)
parser.add_argument("--every", type=int, default=1)
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])

bpy.ops.wm.read_factory_settings(use_empty=True)
import kit  # noqa: E402,F401  (after the factory reset)

spec = importlib.util.spec_from_file_location("model", HERE / "models" / "hands.py")
model = importlib.util.module_from_spec(spec)
spec.loader.exec_module(model)
model.build()
import hands_motion  # noqa: E402

rig = model.skeleton
gloves_obj = rig.children[0]
scene = bpy.context.scene
scene.render.fps = 30
wanted = [c for c in args.clips.split(",") if c] or list(model.CLIPS)
unknown = [c for c in wanted if c not in model.CLIPS]
if unknown:
    raise SystemExit(f"no such clip: {unknown} (there are {list(model.CLIPS)})")

if args.glb:
    from hands_review import export_glb
    export_glb(model, args.glb)

# --- The mesh, per side, and each sleeve's open end -----------------------------
mesh = gloves_obj.data
count = len(mesh.vertices)
group_names = [g.name for g in gloves_obj.vertex_groups]
side_of = np.zeros(count, dtype=np.int8)          # -1 left, +1 right
for v in mesh.vertices:
    top = max(v.groups, key=lambda g: g.weight)
    side_of[v.index] = 1 if group_names[top.group].endswith("_r") else -1
rest = np.empty(count * 3)
mesh.vertices.foreach_get("co", rest)
rest = rest.reshape(count, 3)
cuff = np.zeros(count, dtype=bool)
for side, name in ((-1, "arm_l"), (1, "arm_r")):
    bone = rig.data.bones[name]
    head = np.array(bone.head_local)
    axis = np.array(bone.tail_local) - head
    axis /= np.linalg.norm(axis)
    along = (rest - head) @ axis
    cuff |= (side_of == side) & (along < 0.012)
assert cuff.sum() > 20, cuff.sum()


def sample(clip):
    """Vertices (frames+1, count, 3) and the pose of every bone on each frame."""
    rig.animation_data.action = model.actions[clip]
    frames = model.CLIPS[clip]
    verts = np.empty((frames + 1, count, 3))
    poses = []
    for f in range(frames + 1):
        scene.frame_set(f)
        deps = bpy.context.evaluated_depsgraph_get()
        data = gloves_obj.evaluated_get(deps).data
        flat = np.empty(count * 3)
        data.vertices.foreach_get("co", flat)
        verts[f] = flat.reshape(count, 3)
        poses.append({b.name: b.matrix.copy() for b in rig.pose.bones})
    return verts, poses


def screen(verts, fov):
    """x across and y down in height units, the depth, and whether each vertex is in view."""
    t = math.tan(math.radians(fov / 2))
    depth = verts[..., 1]
    z = verts[..., 2] - MOUNT_DROP * (t - 1)
    safe = np.maximum(depth, 1e-6)
    x = verts[..., 0] / (safe * t) * 0.5
    y = (1 - z / (safe * t)) * 0.5
    seen = (depth > 0.01) & (np.abs(x) < ASPECT / 2) & (y > 0) & (y < 1)
    # Clear of the view by CLEAR metres, measured at the vertex's depth (not nearer than the game's near plane).
    d = np.maximum(depth, 0.05)
    outside = (np.abs(verts[..., 0]) > d * t * ASPECT + CLEAR) | (z < -d * t - CLEAR) | (z > d * t + CLEAR)
    return x, y, depth, seen, outside


def pose_gap(a, b, names):
    """Largest distance (m) and angle (degrees) between two poses over the named bones."""
    far, turn = 0.0, 0.0
    for n in names:
        far = max(far, (a[n].translation - b[n].translation).length)
        turn = max(turn, math.degrees(a[n].to_quaternion().rotation_difference(b[n].to_quaternion()).angle))
    return far, turn


bone_names = [b.name for b in rig.pose.bones if b.name != "root" and not b.name.startswith("attach_")]
loops = set(model.LOOPS)
stride = set(hands_motion.listed("STRIDE"))
sustained = set(hands_motion.listed("SUSTAINED"))
additive = set(hands_motion.listed("ADDITIVE"))
starts = hands_motion.listed("STARTS") or {}
ends = hands_motion.listed("ENDS") or {}
placeholder = set(hands_motion.listed("PLACEHOLDER"))
report = {"clips": {}, "failures": [], "warnings": [], "placeholder": sorted(placeholder & set(model.CLIPS))}
anchor_cache = {}


def anchor_pose(clip, t):
    key = (clip, t)
    if key not in anchor_cache:
        rig.animation_data.action = model.actions[clip]
        scene.frame_set(round(t * model.CLIPS[clip]))
        bpy.context.view_layer.update()
        anchor_cache[key] = {b.name: b.matrix.copy() for b in rig.pose.bones}
    return anchor_cache[key]


def fail(clip, text):
    report["failures"].append(f"{clip}: {text}")


def warn(clip, text):
    report["warnings"].append(f"{clip}: {text}")


for clip in wanted:
    verts, poses = sample(clip)
    frames = model.CLIPS[clip]
    entry = {"frames": frames, "seconds": round(frames / 30, 3), "loop": clip in loops, "fov": {}}
    for fov in FOVS:
        x, y, depth, seen, outside = screen(verts, fov)
        inside = (depth > 0.01) & (np.abs(x) < CENTRE_HALF_WIDTH) & (y > CENTRE_TOP) & (y < CENTRE_BOTTOM)
        if inside.any():
            f = int(np.argmax(inside.any(axis=1)))
            fail(clip, f"fov {fov}: {int(inside.sum(axis=1).max())} vertices inside the crosshair box (first at frame {f})")
        near = (depth < NEAR_MIN) & ~outside
        if near.any():
            f = int(np.argmax(near.any(axis=1)))
            fail(clip, f"fov {fov}: a vertex in view nearer than {NEAR_MIN} m to the eye plane (first at frame {f}, depth {float(depth[near].min()):.3f})")
        shown = cuff[None, :] & ~outside
        if shown.any():
            f = int(np.argmax(shown.any(axis=1)))
            fail(clip, f"fov {fov}: the open end of a sleeve is in view (first at frame {f})")
        column = (depth > 0.01) & (np.abs(x) < HANDS_HALF_WIDTH)
        tops = np.where(column, y, 9.0).min(axis=1)
        top = float(tops.min())
        if clip in sustained and top < HANDS_TOP:
            fail(clip, f"fov {fov}: rises to y = {top:.3f}, above the hands line {HANDS_TOP} (frame {int(np.argmin(tops))})")
        entry["fov"][str(fov)] = {"top": round(top, 3), "top_frame": int(np.argmin(tops)),
                                  "in_view": {name: round(float((seen & (side_of == s)[None, :]).any(axis=1).mean()), 2)
                                              for s, name in ((-1, "l"), (1, "r"))}}
    # Wrists: travel in space and on screen at 90 degrees, and speed.
    for s, name in ((-1, "l"), (1, "r")):
        path = np.array([p[f"hand_{name}"].translation for p in poses])
        x, y, depth, _, _ = screen(path, 90)
        step = np.linalg.norm(np.diff(path, axis=0), axis=1) * 30
        entry[f"wrist_{name}"] = {
            "forward_m": [round(float(path[:, 1].min()), 3), round(float(path[:, 1].max()), 3)],
            "up_m": [round(float(path[:, 2].min()), 3), round(float(path[:, 2].max()), 3)],
            "out_m": [round(float(path[:, 0].min()), 3), round(float(path[:, 0].max()), 3)],
            "screen_x": [round(float(x.min()), 3), round(float(x.max()), 3)],
            "screen_y": [round(float(y.min()), 3), round(float(y.max()), 3)],
            "peak_speed_m_s": round(float(step.max()), 2) if len(step) else 0.0}
        if len(step) and step.max() > 7.0:
            warn(clip, f"the {name} wrist peaks at {step.max():.1f} m/s (frame {int(np.argmax(step))}): a pop at 30 fps?")
    if clip in loops or clip in additive:
        far, turn = pose_gap(poses[0], poses[-1], bone_names)
        entry["closes"] = [round(far, 4), round(turn, 2)]
        if far > 0.0005 or turn > 0.2:
            fail(clip, f"does not end on its first frame ({far * 1000:.1f} mm, {turn:.1f} degrees)")
    if clip in stride:
        if frames % 2:
            fail(clip, "a stride loop needs an even frame count")
        else:
            half = frames // 2
            right = np.array([p["hand_r"].translation for p in poses[:-1]])
            left = np.array([p["hand_l"].translation for p in poses[:-1]])
            peak = int(np.argmax(right[:, 1]))
            entry["right_forward_peak_frame"] = peak
            if min(peak, frames - peak) > 1:
                fail(clip, f"the right hand is furthest forward at frame {peak}, not at t = 0")
            mirrored = np.roll(right, -half, axis=0) * np.array([-1, 1, 1])
            gap = float(np.linalg.norm(left - mirrored, axis=1).max())
            entry["mirror_gap_m"] = round(gap, 4)
            if gap > 0.003:
                fail(clip, f"the left hand is not the right half a cycle later ({gap * 1000:.1f} mm apart)")
            for s, name in ((-1, "l"), (1, "r")):
                if entry["fov"]["90"]["in_view"][name] > 0.999:
                    entry.setdefault("notes", []).append(f"hand {name} never leaves the view at 90 degrees")
    for table, which, frame in ((starts, "starts", 0), (ends, "ends", -1)):
        if clip in table:
            other, t = table[clip]
            if other in model.CLIPS:
                far, turn = pose_gap(poses[frame], anchor_pose(other, t), bone_names)
                entry[which] = {"on": [other, t], "gap_m": round(far, 4), "gap_degrees": round(turn, 1)}
                if far > 0.01 or turn > 5:
                    warn(clip, f"{which} {far * 100:.1f} cm and {turn:.0f} degrees from {other} at t = {t}")
            else:
                warn(clip, f"{which} on {other}, which no group has")
    if clip in placeholder:
        entry["placeholder"] = True
    report["clips"][clip] = entry

args.report.write_text(json.dumps(report, indent=1) + "\n")

# --- Pictures from the eye --------------------------------------------------------------
if args.frames:
    from mathutils import Vector
    args.frames.mkdir(parents=True, exist_ok=True)
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True
    scene.display.shading.show_shadows = False
    scene.render.film_transparent = True
    scene.render.resolution_percentage = 100
    scene.render.resolution_x = args.size
    scene.render.resolution_y = round(args.size * 9 / 16)
    cam = bpy.data.objects.new("PlayerEye", bpy.data.cameras.new("Eye"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.clip_start, cam.data.clip_end = .05, 10
    cam.data.sensor_fit = "VERTICAL"
    cam.location = (0, 0, 0)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    for clip in wanted:
        rig.animation_data.action = model.actions[clip]
        for fov in [float(f) for f in args.fov.split(",")]:
            tangent = math.tan(math.radians(fov / 2))
            cam.data.lens = cam.data.sensor_height / (2 * tangent)
            rig.location = Vector((0, 0, -MOUNT_DROP * (tangent - 1)))
            for f in range(0, model.CLIPS[clip] + 1, max(1, args.every)):
                scene.frame_set(f)
                scene.render.filepath = str(args.frames / f"{clip}-{fov:g}-{f:03d}.png")
                bpy.ops.render.render(write_still=True)
    rig.location = Vector((0, 0, 0))
