"""Night Shift tanker, batch 1 ref-tanker. The existing driving hull fixes the
footing, running gear and positions of the rails, ladder and corner lamps.

R1: Pressed steel barrel with a continuous red belt round both heads, fleet
cab, service lockers, tandem mudguards, hinged rails and a ladder landing.
R2: Rounded the rail and grab bends, set tread bars into the catwalk, brought
the landing inboard and fitted a folded hose rack and spoked orange valves.
R3: Thinned the tank joints, lit the walkway ends, shaped the cab's lower
windscreen line and added the ladder crosspiece and wheel fasteners.
R4: Extended the locker frame to the tandem arch after the Godot surface
scan, picked out the seam rivets and reduced the small hardware geometry.
"""

import json
import math
from pathlib import Path

import bmesh
import bpy

import kit
import truck
from kit import box, cyl, lathe, mat, prism

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -48, 1.29, 0.94
EYE_TARGET = (0, 1.96, -0.89)
PLAYER_EYE = (2.75, 4.82, 9.65)
PLAYER_LOOK = (0, 2.30, 4.88)
CY, CZ = 2.15, 1.30
SIDES = 32


def stud(x, y, z, radius, material):
    """A low six-sided head set into the surface, pointing out on either side."""
    r1, r2 = (radius, 0) if x > 0 else (0, radius)
    cyl("stud", r1, 0.024, (x, y, z), material, verts=6, radius2=r2, bevel=0, smooth=False)


def vessel():
    # Shallow pressed ends, with the last few centimetres of crown continuing
    # the reflection down to the centre of each head.
    shoulder = [(4.80, 1.25), (4.91, 1.25), (5.01, 1.232), (5.10, 1.18),
                (5.16, 1.10), (5.20, 0.96), (5.235, 0.65), (5.25, 0.28)]
    profile = [(-z, r) for z, r in reversed(shoulder)] + shoulder
    silver = mat("tank_steel", "D0D3DD", 0.30, 0.49)
    barrel = lathe("tank", profile, (0, CY, CZ), silver, verts=SIDES)
    # Split the skin at the paint lines. The belt shares the steel's normals,
    # stays level around the domes and cannot flicker against the silver.
    skin = bmesh.new()
    skin.from_mesh(barrel.data)
    half_band = 0.185
    for h in (-half_band, half_band):
        bmesh.ops.bisect_plane(skin, geom=[*skin.verts, *skin.edges, *skin.faces],
                               plane_co=(0, 0, h), plane_no=(0, 0, 1), dist=1e-6)
    barrel.data.materials.append(mat("livery_trim", "AE2029", 0.39, 0.22))
    for face in skin.faces:
        if abs(face.calc_center_median().z) < half_band:
            face.material_index = 1
    skin.to_mesh(barrel.data)
    skin.free()
    seam = mat("seam", "727780", 0.35, 0.61)
    for z in (-3.34, -2.20, -0.10, 2.0, 4.10, 5.94):
        lathe("joint", [(-0.013, 1.257), (0.013, 1.257)], (0, CY, z), seam, verts=SIDES, caps=False)
        for side in (-1, 1):
            for y in (CY - 0.25, CY + 0.25):
                stud(side * 1.23, y, z + 0.058, 0.029, truck.m_cab())


def hoop(name, start, end, foot, height, bend, radius, material, *, x=None, z=None):
    """Sweep a tube round two quarter bends in the side or rear elevation."""
    rings = [(start, foot, -1, 0)]
    for u, angle in ((start + bend, math.pi), (end - bend, math.pi/2)):
        for i in range(3):
            a = angle - i * math.pi / 4
            du, dy = math.cos(a), math.sin(a)
            rings.append((u + bend*du, height - bend + bend*dy, du, dy))
    rings.append((end, foot, 1, 0))
    points, faces = [], []
    sides = 5
    for u, y, du, dy in rings:
        base = len(points)
        for j in range(sides):
            a = j * math.tau / sides
            offset = radius * math.sin(a)
            p, h = u + radius*du*math.cos(a), y + radius*dy*math.cos(a)
            points.append(kit.g(x + offset, h, p) if x is not None else kit.g(p, h, z + offset))
            if base:
                k, n = base + j, base + (j + 1) % sides
                quad = (k - sides, k, n, n - sides)
                faces.append(quad if x is not None else quad[::-1])
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    kit._obj(name, mesh, material, 0)
    for face in mesh.polygons:
        face.use_smooth = True


def walkway():
    dark = truck.m_dark()
    rail = mat("rail", "ADB3BA", 0.33, 0.72)
    deck = mat("walkway", "454952", 0.76, 0.27)
    box("catwalk", (0.70, 0.143, 9.60), (0, 3.385, CZ), dark, 0.012)
    for i in range(48):
        box("tread", (0.585, 0.022, 0.16), (0, 3.459, -3.40 + i * 0.20), deck, 0)
    for side in (-1, 1):
        box("stringer", (0.060, 0.15, 9.58), (side * 0.32, 3.395, CZ), truck.m_cab(), 0.01)
        for z in (-3.33, 5.92):
            box("inlay", (0.022, 0.033, 0.24), (side * 0.345, 3.422, z), truck.m_amber_marker(), 0)
        with kit.looks_only():
            x = side * 0.38
            for i in range(4):
                start = -3.10 + 2.23 * i
                for z in (start, start + 2.06):
                    box("hinge", (0.074, 0.154, 0.12), (x, 3.48, z), truck.m_cab(), 0)
                    box("pin", (0.079, 0.041, 0.041), (x, 3.496, z), dark, 0)
                hoop("handrail", start, start + 2.06, 3.52, 3.92, 0.095, 0.026, rail, x=x)

    # A short step bridges the space between the ladder and the grab hoop.
    box("landing", (0.54, 0.07, 0.51), (0, 3.35, 6.33), dark, 0.012)
    for z in (6.17, 6.29, 6.41, 6.53):
        box("lip", (0.39, 0.018, 0.077), (0, 3.387, z), deck, 0)
    with kit.looks_only():
        hoop("grab", -0.235, 0.235, 3.37, 3.90, 0.09, 0.03, rail, z=6.35)
        for x in (-0.235, 0.235):
            cyl("ladder", 0.031, 2.46, (x, 2.19, 6.62), rail, axis="y", verts=8, bevel=0)
            for y in (1.12, 2.14, 3.34):
                box("standoff", (0.076, 0.085, 0.29), (x, y, 6.489), dark, 0)
        for i in range(8):
            cyl("rung", 0.026, 0.47, (0, 1.18 + i * 0.295, 6.62), rail, verts=6, bevel=0)


def cab():
    start = len(kit.parts)
    truck.cab(-6.5, 2.5, 2.9)
    # In this batch the sensor pod is on the listed cab roof. Use the same
    # thin-decoration classification as the sensor_bar region in the hull.
    for part in kit.parts[start:]:
        if part.name in ("sensor_housing", "light_sensor", "light_blink_l_roof", "light_blink_r_roof"):
            part["ta_looks"] = True
    # The belt line rises as it wraps around from the raked glass to the
    # charcoal fairings above the wheel arches.
    slope = math.atan2(0.26, 1.48)
    box("apron", (2.33, 0.49, 0.114), (0, 1.385, -6.441), truck.m_cab(), 0.027, rot=(slope, 0, 0))
    box("gasket", (2.26, 0.04, 0.036), (0, 1.624, -6.445), truck.m_dark(), 0, rot=(slope, 0, 0))
    box("skid", (1.11, 0.074, 0.09), (0, 0.552, -6.54), truck.m_steel(), 0.019)
    for y in (0.83, 0.90, 0.97):
        box("louvre", (1.02, 0.024, 0.045), (0, y, -6.53), truck.m_cab(), 0)
    for side in (-1, 1):
        prism("fairing", [(-6.43, 1.15), (-6.36, 1.62), (-5.32, 1.84), (-4.12, 1.84),
                           (-4.12, 1.11), (-4.69, 1.11), (-4.95, 1.26), (-5.84, 1.26)],
              0.078, (side * 1.211, 0, 0), truck.m_cab(), bevel=0.018)
        for z in (-5.92, -4.35):
            stud(side * 1.254, 1.48, z, 0.035, truck.m_dark())
        box("step", (0.10, 0.09, 0.48), (side * 1.24, 0.48, -4.36), truck.m_steel(), 0.01)
        box("rocker", (0.19, 0.16, 2.38), (side * 1.105, 0.441, -5.24), truck.m_dark(), 0.017)


def equipment(side):
    dark, steel = truck.m_dark(), truck.m_steel()
    box("frame", (0.18, 0.17, 7.26), (side * 1.15, 1.125, -0.35), dark, 0.016)
    for z, length in ((-3.60, 0.78), (-2.38, 1.58), (2.42, 1.04)):
        box("locker", (0.34, 0.68, length), (side * 1.06, 0.713, z), dark, 0)
        box("door", (0.046, 0.58, length - 0.10), (side * 1.237, 0.713, z), truck.m_cab(), 0.014)
        box("lock", (0.03, 0.14, 0.058), (side * 1.26, 0.72, z + length/2 - 0.19), dark, 0)
        for y in (0.54, 0.875):
            box("hinge", (0.032, 0.093, 0.046), (side * 1.26, y, z - length/2 + 0.058), steel, 0)
    box("well", (0.26, 0.70, 3.52), (side * 0.95, 0.71, 0.16), dark, 0)
    box("sill", (0.19, 0.09, 3.50), (side * 1.14, 0.399, 0.16), truck.m_cab(), 0)
    box("stile", (0.19, 0.65, 0.08), (side * 1.14, 0.72, -0.11), truck.m_cab(), 0)
    hose = mat("hose", "4E515A", 0.54, 0.15)
    for i in range(4):
        z = -1.28 + 0.28 * i
        hoop("hose", side*1.04 - 0.14, side*1.04 + 0.14, 0.431, 0.928, 0.137, 0.083, hose, z=z)
        if i < 2:
            cyl("coupler", 0.102, 0.105, (side * 1.18, 0.51, z), steel, axis="y", verts=8, bevel=0)
    orange = mat("valve_orange", "F69221", 0.43, 0.25)
    cyl("manifold", 0.081, 1.56, (side * 1.17, 0.53, 0.90), steel, axis="z", verts=10, bevel=0)
    for z in (0.33, 0.90, 1.47):
        cyl("valve", 0.081, 0.53, (side * 1.14, 0.79, z), steel, axis="y", verts=8, bevel=0)
        cyl("nut", 0.117, 0.11, (side * 1.14, 0.96, z), truck.m_cab(), axis="y", verts=6, bevel=0)
        cyl("spindle", 0.042, 0.16, (side * 1.23, 0.767, z), steel, verts=8, bevel=0)
        center = (side * 1.28, 0.767, z)
        lathe("handwheel", [(-0.013, 0.102), (-0.013, 0.13), (0.013, 0.13),
                           (0.013, 0.102), (-0.013, 0.102)], center, orange, axis="x", verts=10, caps=False)
        for angle in (-0.64, 0.64):
            box("spoke", (0.018, 0.226, 0.02), center, orange, 0, rot=(angle, 0, 0))


def undercarriage():
    dark = truck.m_dark()
    box("chassis", (2.24, 0.48, 10.46), (0, 0.805, 1.27), dark, 0.025)
    for side in (-1, 1):
        box("beam", (0.25, 0.26, 10.44), (side * 0.74, 0.50, 1.26), dark, 0)
        box("valance", (0.16, 0.38, 3.27), (side * 1.065, 0.78, 4.52), dark, 0)
        equipment(side)
        for front, rear in ((-5.4, -5.4), (3.8, 5.2)):
            # One angular pressing over both rear axles.
            arch = [(front-0.72, 0.42), (front-0.72, 0.81), (front-0.38, 1.20),
                    (rear+0.38, 1.20), (rear+0.72, 0.81), (rear+0.72, 0.42),
                    (rear+0.57, 0.42), (rear+0.57, 0.76), (rear+0.31, 1.055),
                    (front-0.31, 1.055), (front-0.57, 0.76), (front-0.57, 0.42)]
            prism("mudguard", arch, 0.20, (side * 1.24, 0, 0), truck.m_cab(), bevel=0.018)
    for z in (-3.25, -0.10, 2.10, 5.93):
        box("cradle", (2.05, 0.24, 0.31), (0, 1.119, z), truck.m_steel(), 0.025)
    truck.side_markers([-2.45, -0.65, 1.65], 1.25, 1.12)
    truck.side_markers([3.58, 5.42], 1.345, 1.12)
    for axle in kit.hull["axles"]:
        truck.wheels([axle["z"]], axle["half_track"], axle["radius"], axle["width"], arch=False)
        with kit.running_gear():
            for side in (-1, 1):
                for i in range(6):
                    angle = i * math.tau / 6
                    stud(side * 1.33, 0.50 + 0.21 * math.sin(angle),
                         axle["z"] + 0.21 * math.cos(angle), 0.035, truck.m_steel())


def tail():
    dark = truck.m_dark()
    box("transom", (2.45, 0.85, 0.49), (0, 0.74, 6.27), dark, 0.04)
    box("crosspiece", (1.09, 0.17, 0.14), (0, 0.97, 6.534), truck.m_cab(), 0.017)
    box("guard", (2.46, 0.24, 0.16), (0, 0.445, 6.47), mat("guard_black", "16171A", 0.6), 0.02)
    for i in range(6):
        x = -1.19 + i * 0.40
        prism("stripe", [(x, 0.337), (x + 0.20, 0.337), (x + 0.365, 0.553), (x + 0.165, 0.553)],
              0.012, (0, 0, 6.552), mat("guard_yellow", "E8B320", 0.55, 0.2), axis="z", bevel=0)
    for side, suffix in ((-1, "l"), (1, "r")):
        x = side * 0.875
        box("brace", (0.126, 0.39, 0.062), (side * 0.409, 0.72, 6.516), truck.m_steel(), 0.01)
        cyl("clevis", 0.036, 0.028, (side * 0.409, 0.97, 6.602), dark, axis="z", verts=6, bevel=0)
        box("lamp_pod", (0.70, 0.42, 0.33), (x, 0.981, 6.38), truck.m_cab(), 0.047)
        box("socket", (0.53, 0.21, 0.06), (x, 0.98, 6.55), dark, 0.016)
        box("light_tail_" + suffix, (0.44, 0.135, 0.048), (x, 0.98, 6.577),
            mat("lamp_tail", "801010", 0.3, 0, 2), 0.012)
        box("light_brake_" + suffix, (0.40, 0.056, 0.022), (x, 0.98, 6.601),
            mat("lamp_red", "FF2010", 0.3, 0, 4), 0.006)
        with kit.looks_only():
            box("blink_socket", (0.17, 0.22, 0.057), (side * 1.12, 1.292, 6.533), dark, 0.014)
        box("light_blink_" + suffix + "_rear", (0.106, 0.134, 0.041), (side * 1.12, 1.284, 6.563),
            mat("lamp_amber", "FF8A10", 0.3, 0, 4), 0.009)


def build():
    # Use the exact batch-1 hull for review, including the axle groups and
    # documented closures over the undercarriage. Physics is already shipped.
    path = Path(__file__).resolve().parents[3] / "assets/models/tanker.hull.json"
    kit.hull.update(json.loads(path.read_text()))
    cab()
    undercarriage()
    vessel()
    walkway()
    tail()
