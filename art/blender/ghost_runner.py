"""Traffic Abuser • best-run courier. From art/inputs/story-runner-b.png
and hands-runner.png. Blender 5.3, no external files besides those records.

blender -b -t 8 -P art/blender/ghost_runner.py -- --review /tmp/runner.png
blender -b -P art/blender/ghost_runner.py -- --export

Rigid panels, one vertex-painted mesh per pivot. In the neutral GLB the
soles are on the origin plane, facing +Y (Godot -Z). LevelGhost bends the
joints on the replay clock and gives the charcoal fabric a spectral rim.
There is deliberately no collision model.

Look-and-fix rounds, comparing rear, profile and both three-quarter angles:
1. Recess the visor-like face into a hollow storm hood, recover the strap
   from inside the jacket and gather the hems.
2. Catch the wind to the left like the picture, sew the piping onto the
   crown, bend the webbing around the body, pick out the case and gloves.
3. Ease the stiff waist join, tuck in the hard knee pads in flexion, break
   up the smooth back with folds and put more tread on the lifted sole.
"""
import argparse
from hashlib import sha256
import json
from math import cos, sin, tau, radians, copysign
from pathlib import Path
import sys

import bpy
from mathutils import Euler, Vector

GAME = Path(__file__).resolve().parents[2]
# Work in millimetres, convert to metres on output.
SHELL = "323945"
ASH = "495362"
SEAM = "677584"
WEB = "1c222d"
SOLE = "111721"
METAL = "8594a4"
SODIUM = "ff7710"
LAMP = "ffb132"


def signed_pow(v, p):
    return copysign(abs(v) ** p, v)


class Panel:
    """One moving piece of the suit, drawn in its joint's rest frame."""

    def __init__(self, name, parent=None, pivot=(0, 0, 0)):
        self.data = bpy.data.meshes.new(name)
        self.obj = bpy.data.objects.new(name, self.data)
        bpy.context.scene.collection.objects.link(self.obj)
        self.obj.parent = parent.obj if parent else None
        self.obj.location = Vector(pivot) * .001
        self.verts, self.faces, self.colors = [], [], []

    def loft(self, paint, profile, *, at=(0, 0, 0), angle=(0, 0, 0),
             power=1., folds=0., n=14):
        """Section = height, two radii, optional offsets. Rows bottom up.
        Vary both the cut and the height of a ring for slanting cloth folds.
        """
        base = len(self.verts)
        rot = Euler(tuple(map(radians, angle))).to_matrix()
        origin = Vector(at)
        for row, section in enumerate(profile):
            z, rx, ry, x, y = (*section, 0, 0)[:5]
            for i in range(n):
                a = tau * i / n
                wrinkle = folds * sin(3 * a + .032 * z)
                p = Vector((x + (rx + wrinkle) * signed_pow(cos(a), power),
                            y + (ry + wrinkle) * signed_pow(sin(a), power),
                            z + folds * (sin(2 * a + row) + 1.6 * cos(a + z * .017))))
                self.verts.append((origin + rot @ p) * .001)
                self.colors.append(paint)
                if row:
                    j = base + row * n
                    u, v = j + i, j + (i + 1) % n
                    self.faces.append((u - n, v - n, v, u))
        self.faces.append(tuple(reversed(range(base, base + n))))
        self.faces.append(tuple(range(len(self.verts) - n, len(self.verts))))

    def pad(self, paint, at, size, angle=(0, 0, 0), bevel=3):
        a, b, c = (v / 2 for v in size)
        r = min(a * .46, b * .46, c * .7, bevel)
        self.loft(paint, [(-c, a-r, b-r), (-c+r, a, b),
                          (c-r, a, b), (c, a-r, b-r)],
                  power=.32, at=at, angle=angle, n=12)

    def cord(self, paint, points, r=4):
        """Welt, seam or piping along a drawn line."""
        last = None
        for i, p in enumerate(points):
            axis = (Vector(points[min(i+1, len(points)-1)]) - Vector(points[max(i-1, 0)])).normalized()
            v = axis.cross(last or Vector((1, 0, 0))).normalized()
            last = v.cross(axis)
            start = len(self.verts)
            for j in range(6):
                a = tau * j / 6
                self.verts.append((Vector(p) + (last*cos(a) + v*sin(a))*r) * .001)
                self.colors.append(paint)
                if i:
                    u, w = start+j, start+(j+1)%6
                    self.faces.append((u-6, w-6, w, u))

    def finish(self):
        self.data.from_pydata(self.verts, [], self.faces)
        self.data.update()
        self.data.shade_smooth()
        inks = self.data.color_attributes.new(name="Ink", type="BYTE_COLOR", domain="POINT")
        palette = {name: [v / 255 for v in bytes.fromhex(name)] + [1] for name in set(self.colors)}
        for slot, value in zip(inks.data, self.colors):
            slot.color_srgb = palette[value]
        self.data.materials.append(fabric)


def jacket(hips):
    body = Panel("Jacket", hips, (0, 0, 55))
    body.loft(SHELL, [(-52, 183, 119), (-24, 177, 113), (15, 169, 107),
                      (44, 178, 113), (52, 164, 110),
                      (74, 172, 119), (96, 158, 107), (144, 174, 118),
                      (243, 194, 128), (322, 217, 141), (400, 224, 121),
                      (451, 197, 107), (483, 117, 84), (486, 80, 80)], folds=8)
    for pt in body.verts:
        if pt.y < 0:
            # Pinch toward the bag and waist where the strap pulls.
            fold = sin(pt.x*34 - pt.z*69) + .45*sin(pt.x*70 + pt.z*110)
            pt.y += fold*.011 * max(0, 1-abs(pt.z-.17)/.18)
    body.loft(WEB, [(-80, 187, 118), (-74, 190, 124), (-45, 185, 122),
                    (-40, 180, 119)])
    body.pad(WEB, (0, 121, 220), (15, 22, 444), (-2, 0, 0))
    body.cord(SEAM, [(0, 126, -34), (0, 132, 80), (0, 127, 152),
                     (0, 140, 243), (0, 145, 334), (0, 129, 430)], 3)
    body.pad(METAL, (0, 142, 356), (14, 8, 35))
    # Cross-body webbing, buckle and the bevelled kill-switch case.
    # Sweep the webbing right round the jacket, over the right shoulder
    # and under the opposite arm. Keep the buckle face outside the weave.
    for side in [-1, 1]:
        body.loft(WEB, [(42, 18, 19, -163, 35*side), (66, 27, 19, -151, 63*side),
                        (97, 30, 15, -119, 91*side),
                        (176, 34, 13, -54, 128*side), (274, 34, 13, 16, 142*side),
                        (315, 34, 13, 45, 149*side), (402, 33, 13, 107, 114*side),
                        (448, 30, 16, 139, 89*side), (471, 28, 25, 149, 54*side),
                        (480, 29, 23, 149, 20*side)], power=.37, n=12)
    body.pad(WEB, (-164, 0, 43), (39, 100, 54), (0, 20, 0), 16)
    body.pad(WEB, (148, 0, 469), (62, 130, 31), bevel=12)
    for x, y, z in [(31, -158, 295), (97, -136, 388)]:
        body.pad(METAL, (x, y, z), (72, 16, 33), (17, 36, 0))
        body.pad(WEB, (x, y-8, z), (54, 7, 21), (17, 36, 0))
    # Rain flap, yoke and waist gathers.
    for side in [-1, 1]:
        body.cord(ASH, [(side*155, -72, 418), (side*103, -110, 391),
                        (side*32, -135, 352), (0, -140, 346)])
        body.cord(WEB, [(side*161, 34, 45), (side*134, 81, 93),
                        (side*93, 103, 159)], 6)
    turn = (0, 36, 0)
    for y, width, height, depth, color in [
        (-148, 156, 254, 78, WEB), (-179, 148, 246, 33, SEAM),
        (-189, 140, 237, 39, SHELL), (-210, 119, 199, 12, WEB),
        (-216, 104, 190, 9, ASH)
    ]:
        body.pad(color, (-84, y, 133), (width, depth, height), turn, 15)
    body.pad(SODIUM, (-50, -223, 109), (14, 7, 136), turn)
    body.pad(LAMP, (-49, -226, 108), (6, 3, 120), turn)
    for x, z in [(-74, 237), (-181, 99), (12, 168), (-92, 29)]:
        body.pad(SEAM, (x, -210, z), (32, 14, 27), turn, 7)
        body.pad(WEB, (x, -217, z), (10, 5, 10), turn)
    for i in range(3):
        body.pad(SHELL, (-137+12*i, -221, 109+17*i), (44, 5, 8), turn)
    body.finish()
    hood = Panel("Hood", body, (0, 0, 466))
    # Cut the hood in sections from the windblown corner through to
    # the turned hem and back into the dark face opening. The forehead
    # overhangs the chin, with the crown pulled back to a peak.
    hood.loft(SHELL, [(-291, 7, 5, -258, -68), (-246, 44, 23, -172, -80),
                      (-205, 71, 37, -124, -55), (-183, 88, 49, -62, -54),
                      (-149, 99, 62, -39, -55), (-123, 112, 89, -18, -78),
                      (-83, 118, 142, -4, -104), (-49, 129, 164, 0, -113),
                      (1, 136, 150, 0, -117), (76, 127, 139, 0, -116),
                      (141, 120, 129, 0, -113), (151, 110, 124, 0, -110),
                      (143, 99, 116, 0, -109), (74, 93, 100, 0, -106),
                      (57, 75, 85, 0, -103)],
              angle=(-90, 0, 0), folds=4, n=24)
    for i, pt in enumerate(hood.verts):
        ring = i // 24
        if ring >= 13:
            hood.colors[i] = "050812"
        elif ring >= 10:
            hood.colors[i] = ASH
        height = pt.z - .11
        pt.y += height * min(1, ring / 10) * .39
        pt.z += .006 * sin(42*pt.x + ring*.5)
        if ring < 9:
            # Ridges along the wind, strongest just above the collar.
            k = (1 - abs(ring - 4)/5)
            pt.z += .014*k*sin(i%24 * tau / 6 + ring*.5)
            pt.x += .016*k*sin(i%24 * tau / 8 + ring*.63)
            if i % 6 == 1:
                hood.colors[i] = WEB
            if i % 6 == 4:
                hood.colors[i] = ASH
    def line(indices):
        return [hood.verts[i]*1000 for i in indices]
    hood.cord(SEAM, line(range(18, 24*12, 24)), 3)
    hood.cord(SEAM, line([24*11+i%24 for i in range(25)]), 4)
    hood.loft(WEB, [(-46, 119, 109), (-32, 149, 138, -4, -22),
                    (-8, 133, 148, -6, -27), (37, 126, 113)],
              folds=6)
    hood.finish()
    return body


def arm(parent, sign, side):
    arm = Panel("Shoulder" + side, parent, (209 * sign, 0, 394))
    arm.loft(SHELL, [(-318, 51, 48), (-286, 69, 74), (-228, 62, 68),
                     (-203, 70, 76), (-145, 72, 79), (-60, 75, 86),
                     (-6, 78, 91), (37, 68, 83), (61, 37, 54),
                     (66, 11, 16)], folds=6)
    arm.pad(ASH, (sign * 67, -4, -55), (32, 112, 123), (0, sign * 4, 0), 14)
    arm.pad(WEB, (sign * 81, -4, -41), (9, 86, 75), (0, sign * 4, 0))
    for z in (-54, -35):
        arm.pad(SEAM, (sign*86, -3, z), (6, 64, 8), (16, sign * 4, 0))
    arm.finish()
    hand = Panel("Elbow" + side, arm, (0, 0, -286))
    hand.loft(SHELL, [(-261, 48, 51), (-234, 55, 55), (-216, 51, 51),
                      (-191, 54, 54), (-165, 49, 51), (-114, 60, 63),
                      (-62, 68, 69), (-8, 66, 70), (31, 56, 56),
                      (48, 36, 38)], folds=3.2)
    hand.loft(SODIUM, [(-221, 57, 59), (-197, 58, 59)], folds=1)
    hand.loft(WEB, [(-349, 31, 44), (-308, 39, 51), (-288, 34, 43),
                    (-256, 44, 49), (-244, 39, 43)], power=.7)
    hand.loft(SOLE, [(-290, 42, 48), (-285, 46, 52), (-260, 48, 55)])
    hand.pad(SODIUM, (sign*38, 2, -273), (15, 75, 28))
    hand.pad(ASH, (sign*41, 2, -273), (14, 68, 24))
    hand.pad(SODIUM, (sign*32, 3, -327), (19, 95, 42))
    for i in range(4):
        y = 36 - 23 * i
        hand.pad(SEAM, (sign*37, y, -329 + abs(i-1)*3), (22, 21, 36))
        hand.pad(WEB, (0, y, -362), (54, 22, 51), (0, sign*17, 0), 7)
    hand.pad(SOLE, (-sign * 26, 39, -340), (36, 35, 74), (-8, sign*13, 0), 8)
    hand.finish()


def leg(parent, sign, side):
    leg = Panel("Thigh" + side, parent, (94 * sign, 0, 0))
    leg.loft(SHELL, [(-467, 47, 50), (-433, 78, 85), (-372, 75, 78),
                     (-358, 84, 91), (-347, 78, 82), (-293, 90, 97), (-180, 92, 104),
                     (-93, 99, 116), (-27, 104, 119), (39, 87, 106),
                     (65, 70, 83)], folds=6)
    leg.pad(WEB, (94 * sign, -18, -197), (51, 142, 189), (0, sign*4, 0), 13)
    leg.pad(ASH, (114 * sign, -18, -160), (23, 149, 75), (6, sign*4, 0), 8)
    leg.pad(SEAM, (126 * sign, -17, -155), (6, 26, 34))
    leg.cord(ASH, [(88*sign, 52, -90), (79*sign, 60, -183),
                   (69*sign, 60, -299), (59*sign, 54, -370)], 4)
    leg.pad(WEB, (114*sign, -15, -234), (11, 111, 71), (0, sign*4, 0))
    for y in [-53, 23]:
        leg.pad(ASH, (119*sign, y, -222), (8, 19, 65), (0, sign*4, 0))
    leg.finish()
    knee = Panel("Knee" + side, leg, (0, 0, -426))
    knee.loft(WEB, [(-418, 48, 57), (-354, 47, 54), (-338, 51, 56),
                    (-315, 58, 64), (-280, 53, 61), (-163, 69, 81, 0, -14),
                    (-95, 72, 82, 0, -14), (-65, 72, 76, 0, -8),
                    (-41, 74, 77), (-2, 72, 78), (35, 65, 63), (61, 43, 41)], folds=6)
    knee.loft(SHELL, [(-137, 40, 19, 0, 38), (-74, 58, 21, 0, 59),
                      (-19, 61, 26, 0, 65), (14, 49, 18, 0, 59)], power=.65)
    knee.loft(SHELL, [(-352, 48, 52), (-344, 58, 60), (-318, 59, 64),
                      (-310, 51, 57)], folds=3)
    knee.finish()
    shoe = Panel("Shoe" + side, knee, (0, 0, -416))
    shoe.loft(SOLE, [(-93, 59, 135, 0, 56), (-80, 66, 145, 0, 56),
                     (-57, 65, 146, 0, 58)], power=.69)
    shoe.loft(ASH, [(-68, 66, 143, 0, 59), (-50, 67, 143, 0, 57),
                    (-42, 65, 141, 0, 57)], power=.73)
    shoe.loft(WEB, [(-45, 65, 141, 0, 58), (-21, 64, 137, 0, 55),
                    (1, 59, 111, 0, 36), (29, 58, 75), (55, 54, 64)],
              power=.76)
    for i in range(5):
        shoe.pad(SODIUM if i in (0, 4) else SHELL,
                 (0, -59 + 56 * i, -88), (102, 22, 18), bevel=6)
    for j in [-1, 1]:
        for i in range(3):
            shoe.pad(ASH, (j*48, -18+i*57, -86), (25, 29, 21), (0, 0, j*21))
    shoe.pad(ASH, (0, -65, -2), (68, 31, 78), (-11, 0, 0), 8)
    shoe.pad(SODIUM, (0, -79, -4), (15, 8, 49), (-11, 0, 0))
    for j in (-1, 1):
        shoe.pad(SHELL, (55*j, 52, -12), (15, 100, 34), (-19, 0, 0))
        shoe.pad(SEAM, (62*j, 45, -8), (7, 60, 9), (-19, 0, 0))
    for i in range(3):
        shoe.pad(SEAM, (0, 67 + i*25, 27-i*11), (78, 13, 9), (-18, 0, 0))
    shoe.finish()


def build():
    hips = Panel("Hips", pivot=(0, 0, 939))
    hips.loft(WEB, [(-81, 109, 74), (-59, 171, 120), (-25, 185, 130),
                    (47, 176, 117), (98, 163, 109)])
    hips.finish()
    body = jacket(hips)
    for sign, side in [(-1, "L"), (1, "R")]:
        arm(body, sign, side)
        leg(hips, sign, side)


def review(path):
    # Linked copies in the same light to compare silhouette and joint seams.
    scene = bpy.context.scene
    originals = {ob.name: ob for ob in scene.objects}
    for i, view in enumerate((0, -90, 136, -34)):
        group = {k: ob.copy() for k, ob in originals.items()}
        for name, ob in group.items():
            scene.collection.objects.link(ob)
            if ob.parent:
                ob.parent = group[ob.parent.name]
        hips = group["Hips"]
        hips.location.x = (i - 1.5) * 1.45
        hips.rotation_euler.z = radians(view)
        if i == 0:
            for sign, side in [(-1, "L"), (1, "R")]:
                group["Shoulder" + side].rotation_euler.y = -.14 * sign
                group["Thigh" + side].rotation_euler.y = -.12 * sign
            continue
        group["Jacket"].rotation_euler.x = -.25
        group["Hood"].rotation_euler.x = .15
        for side, up in [("L", False), ("R", True)]:
            group["Shoulder" + side].rotation_euler.x = -1.14 if up else .65
            group["Elbow" + side].rotation_euler.x = 1.43
            group["Thigh" + side].rotation_euler.x = 1.13 if up else -.52
            group["Knee" + side].rotation_euler.x = -1.37 if up else -.61
            group["Shoe" + side].rotation_euler.x = .28 if up else .41
    for ob in originals.values():
        ob.hide_render = True
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 5
    scene.cycles.use_denoising = True
    scene.world = bpy.data.worlds.new("Blue hour")
    scene.world.color = (.32, .4, .51)
    scene.render.resolution_x, scene.render.resolution_y = 1800, 680
    scene.view_settings.view_transform = "Standard"
    bpy.ops.object.camera_add(location=(0, -9, 1.4))
    camera = scene.camera = bpy.context.object
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 5.7
    camera.rotation_euler = (Vector((0, 0, .95)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    for pos, watts, color in [((-3, -3.5, 4), 510, (1, .94, .88)),
                              ((2, 1.8, 3), 700, (.46, .73, 1)),
                              ((3, -2, 1.8), 220, (1, .65, .34))]:
        bpy.ops.object.light_add(type="AREA", location=pos)
        lamp = bpy.context.object
        lamp.data.size, lamp.data.energy, lamp.data.color = 3, watts, color
        lamp.rotation_euler = (Vector((0, 0, 1)) - lamp.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def export():
    out = GAME / "assets/ghost/ghost_runner.glb"
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB",
                              export_vertex_color="ACTIVE", export_animations=False)
    record = dict(file=out.name, sha256=sha256(out.read_bytes()).hexdigest(),
                  source="art/blender/ghost_runner.py", bytes=out.stat().st_size,
                  triangles=sum(len(f.vertices)-2 for m in bpy.data.meshes for f in m.polygons),
                  inputs=[json.loads((GAME / "art/inputs" / (name + ".json")).read_text())
                          for name in ("story-runner-b", "hands-runner")])
    out.with_suffix(".json").write_text(json.dumps(record, indent=2) + "\n")


parser = argparse.ArgumentParser()
parser.add_argument("--review", type=Path)
parser.add_argument("--export", action="store_true")
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
fabric = bpy.data.materials.new("NightShift")
if not fabric.use_nodes:
    fabric.use_nodes = True
nodes = fabric.node_tree.nodes
nodes["Principled BSDF"].inputs["Roughness"].default_value = .72
ink = nodes.new("ShaderNodeVertexColor")
ink.layer_name = "Ink"
fabric.node_tree.links.new(ink.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])
build()
if args.export:
    export()
if args.review:
    review(args.review)
