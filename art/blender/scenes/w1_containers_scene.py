"""Drive down the three-lane quay road past four 24.8 m tiles to the closure.

The review uses the exported GLBs. The near tile continues behind the eye;
the next three cover 74.4 m of roadway. Road, kerbs and van are scale proxies.
"""
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

import kit

MODELS = Path(__file__).resolve().parents[3] / "assets/models"
PLAYER_EYE = (0, 4.82, 22)
PLAYER_LOOK = (2.8, 3.1, -36)
EYE_TARGET = (5.0, 3.4, -1.0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -120, 23, .75


def place(name, positions):
    """Import once, then link the exact exported meshes at each placement."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(MODELS / (name + ".glb")))
    imported = set(bpy.data.objects) - before
    bpy.context.view_layer.update()
    meshes = [(obj, obj.matrix_world.copy()) for obj in imported if obj.type == "MESH"]
    for i, position in enumerate(positions):
        transform = Matrix.Translation(kit.g(*position))
        for original, pose in meshes:
            obj = original
            if i:
                obj = bpy.data.objects.new(original.name, original.data)
                bpy.context.collection.objects.link(obj)
            obj.parent = None
            obj.matrix_world = transform @ pose
            if original.name.startswith(("light_marker_", "light_beacon_")):
                lens_spill(obj)


def lens_spill(obj):
    """Review-only point lights located at the imported emissive lenses."""
    corners = [obj.matrix_world @ Vector(p) for p in obj.bound_box]
    lo = Vector([min(p[i] for p in corners) for i in range(3)])
    hi = Vector([max(p[i] for p in corners) for i in range(3)])
    centre = (lo + hi) / 2
    warning = obj.name.startswith("light_beacon_")
    if warning:
        positions = [centre + Vector((0, -.19, .03))]
    else:
        positions = [Vector((lo.x - .14 if sx < 0 else hi.x + .14,
                             lo.y - .10 if sy < 0 else hi.y + .10, centre.z))
                     for sx in (-1, 1) for sy in (-1, 1)]
    for position in positions:
        lamp = bpy.data.lights.new("Warning spill" if warning else "Marker spill", "POINT")
        lamp.energy = 22 if warning else 5
        lamp.color = (1, .05, .028) if warning else (1, .46, .15)
        lamp.shadow_soft_size = .14
        source = bpy.data.objects.new(lamp.name, lamp)
        bpy.context.collection.objects.link(source)
        source.location = position


def work_light(position, target, watts, color):
    lamp = bpy.data.lights.new("Practical spill", "AREA")
    obj = bpy.data.objects.new("Practical spill", lamp)
    bpy.context.collection.objects.link(obj)
    obj.location = kit.g(*position)
    obj.rotation_euler = (kit.g(*target) - obj.location).to_track_quat("-Z", "Y").to_euler()
    lamp.energy, lamp.color, lamp.size = watts, color, 1.1


def build():
    kit.no_collision("Review composition of checked GLBs with road, barrier and van scale stand-ins.")
    road = kit.mat("review_asphalt", "353A41", .66, .12)
    quay = kit.mat("review_concrete", "636268", .85)
    concrete = kit.mat("review_barrier", "858082", .80)
    paint = kit.mat("review_marking", "C9C3B3", .82, .04)
    strip = kit.mat("review_reflector", "C99244", .6, .05, .3)
    kit.box("road", (13.2, .29, 124), (0, -.145, -9), road, .016)
    kit.box("quay", (16.4, .30, 124), (14.8, -.15, -9), quay, .016)
    kit.box("apron", (5.4, .30, 124), (-9.3, -.15, -9), quay, .016)
    for side in (-1, 1):
        kit.box("barrier", (.6, 1.1, 124), (side * 6.30, .55, -9), concrete, .07)
        kit.box("barrier_reflector", (.015, .075, 123.98), (side * 5.995, .88, -9), strip, 0)
        kit.box("shoulder_line", (.10, .012, 123.9), (side * 5.37, .006, -9), paint, 0)
        for z in range(-64, 52, 9):
            kit.box("lane_mark", (.13, .012, 3.3), (side * 1.80, .006, z), paint, 0)
    kit.box("van_scale", (2.5, 3.2, 5.1), (0, 1.6, 20.9), kit.mat("review_van", "8994A0", .56, .2), .055)

    place("w1_stack_low", [(12.12, 0, z) for z in (37.2, 12.4, -12.4, -37.2)])
    place("w1_stack_high", [(17, 0, -12.4)])
    place("w1_stack_step", [(12.12, 0, -59)])
    place("w1_stack_roadblock_3", [(0, 0, -51)])
    place("w1_container_20", [(-9, 0, -24), (20, 0, -38)])
    place("w1_container_40", [(17, 0, 8), (-9.7, 0, -41)])

    # The review renderer has no level lights. Supply the actual mast's spill
    # on the quay; the exported flood lens is the placement anchor for the game.
    work_light((14.52, 11.76, -6.70), (10.5, 2.3, -18.4), 3000, (1, .86, .68))
