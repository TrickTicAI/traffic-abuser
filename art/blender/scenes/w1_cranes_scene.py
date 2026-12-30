"""Crane alley from the middle lane. Load the actual exported crane hierarchies."""
import math
from pathlib import Path

import bpy
import kit
from mathutils import Vector
from w1_cranes import CROWN, HINGE

MODELS = Path(__file__).resolve().parents[3] / "assets/models"
PLAYER_VIEW = PLAYER_EYE = (0, 4.82, 80)
PLAYER_LOOK = (0, 14, 32)
EYE_YAW = 138
EYE_HEIGHT = 10
EYE_DISTANCE = .31
EYE_TARGET = (-16, 36, -28)


def place_model(name, location, yaw=0):
    bpy.ops.import_scene.gltf(filepath=str(MODELS / (name + ".glb")))
    nodes = {o.name.split(".")[0]: o for o in bpy.context.selected_objects}
    root = next(o for o in nodes.values() if not o.parent)
    root.location += kit.g(*location)
    root.rotation_mode = "XYZ"
    root.rotation_euler.z = math.radians(yaw)
    return nodes


def raise_boom(nodes, degrees):
    """Rotate the metal jib and reel both pairs of pendants to their lugs."""
    # Godot -Z is Blender +Y. Each pendant-pair node is centred on the masthead.
    angle = math.radians(degrees)
    nodes["boom"].rotation_mode = "XYZ"
    nodes["boom"].rotation_euler.y = angle
    nodes["trolley"].location.x += 20
    pivot = Vector(HINGE[:2])
    mast = Vector(CROWN)
    for name, lug in (("pendant_outer", (-54,44.45)), ("pendant_inner", (-33.5,45.6))):
        rest = Vector(lug)-mast
        dx,dy = Vector(lug)-pivot
        lifted = pivot + Vector((dx*math.cos(angle)+dy*math.sin(angle),
                                 -dx*math.sin(angle)+dy*math.cos(angle)))
        live = lifted-mast
        delta = math.atan2(live.y,live.x)-math.atan2(rest.y,rest.x)
        nodes[name].rotation_mode = "XYZ"
        nodes[name].rotation_euler.y = -delta
        nodes[name].scale = (live.length/rest.length, 1, live.length/rest.length)


def project_worklights(nodes):
    """Scene-only pools from the exported white lenses, in the quay's night haze."""
    bpy.context.view_layer.update()
    quay_basis=next(o for o in nodes.values() if not o.parent).matrix_world.to_3x3()
    for name,lens in nodes.items():
        if not name.startswith("light_flood_"):
            continue
        centre=sum((lens.matrix_world @ Vector(p) for p in lens.bound_box),Vector())/8
        direction=kit.g(0,-1,.22)
        energy=20000
        tint=(1,.87,.70)
        if "portal" in name:
            direction=kit.g(.37 if name.endswith("_l") else -.37,-1,.19)
            energy=7800
            tint=(1,.77,.53)
        elif "front" in name or "rear" in name:
            direction=kit.g(-.21 if name.endswith("_1") else .21,-1, .09 if "front" in name else -.09)
            energy=6500
        direction=quay_basis @ direction
        lamp=bpy.data.lights.new(name+"_pool","SPOT")
        lamp.energy=energy
        lamp.color=tint
        lamp.spot_size=math.radians(88)
        lamp.spot_blend=.75
        lamp.shadow_soft_size=.34
        obj=bpy.data.objects.new(name+"_pool",lamp)
        bpy.context.collection.objects.link(obj)
        obj.location=centre+direction.normalized()*.56
        obj.rotation_euler=direction.to_track_quat("-Z","Y").to_euler()


def build():
    kit.no_collision("Review scene with crane and cargo instances and road and van scale stand-ins.")
    asphalt = kit.mat("review_asphalt","272E38",.54)
    cement = kit.mat("review_concrete","717781",.82)
    stripe = kit.mat("review_line","C0C2B9",.73)
    amber = kit.mat("review_reflector","DC7028",.55,0,.34)
    kit.box("road",(13.2,.48,248),(0,-.24,-27),asphalt,.035)
    for sign in (-1,1):
        kit.box("barrier",(.60,1.10,248),(sign*6.30,.55,-27),cement,.07)
        kit.box("edge_reflector",(.025,.12,247.8),(sign*5.99,.86,-27),amber,0)
        for z in range(-147,97,12):
            kit.box("lane_dash",(.12,.012,3.6),(sign*1.80,.007,z),stripe,0)
    kit.box("van",(2.5,3.2,5.1),(0,1.6,80),kit.mat("review_van","929DA5"),.12)
    kit.box("working_quay",(125,1.32,240),(0,-.67,-23),cement,.10)
    kit.box("far_quay",(302,1.2,30),(-135,-.61,-400),cement,.10)
    project_worklights(place_model("w1_crane_sts",(0,0,-32)))
    parked=place_model("w1_crane_sts",(34,0,-122),yaw=180)
    raise_boom(parked,65)
    project_worklights(parked)
    hoist=place_model("w1_crane_rtg",(0,0,44))
    hoist["trolley"].location.x -= 3.6
    # Top of the hanging container at 16.6 m, bottom at 14 m.
    drop = 16.6-16.95
    hoist["spreader"].location.z += drop
    rope_length = 19.54-.52-16.95-.70
    hoist["hoist_lines"].scale.z = (rope_length-drop)/rope_length
    project_worklights(hoist)
    cargo=place_model("w1_container_40",(0,0,0))["w1_container_40"]
    cargo.parent=hoist["spreader"]
    cargo.location=kit.g(0,-2.60,0)
    for side in (-1,1):
        for z, height in ((19.2,"low"), (44,"high"), (68.8,"low")):
            place_model("w1_stack_" + height, (side*15.9,0,z), 180 if side < 0 else 0)
    for name,x in (("far",-22),("far_up",-119),("far",-216)):
        place_model("w1_crane_" + name,(x,0,-400))
