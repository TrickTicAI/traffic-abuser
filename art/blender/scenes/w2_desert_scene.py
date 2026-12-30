"""The grade crossing, looking down a 150 m stretch from a middle-lane van.

Five poles and four spans on the right, twelve fence tiles on the left.
Four 600 m rim tiles stand 400 m to the left beyond the wash. The skyline
pieces are 1.3–2.2 km beyond the road. All twelve assets are their GLBs.
"""
import math
from pathlib import Path
import random

import bpy
from mathutils import Matrix

import kit
import w2_desert as desert

MODELS = Path(__file__).resolve().parents[3] / "assets" / "models"
PLAYER_EYE = (0, 4.82, 65)
PLAYER_LOOK = (0, 4.7, 1)
EYE_YAW = 185
EYE_HEIGHT = 2.1
EYE_DISTANCE = .009
EYE_TARGET = (-4, 4.3, 34)


def load_parts(name):
    bpy.ops.import_scene.gltf(filepath=str(MODELS / ("w2_" + name + ".glb")))
    imported = list(bpy.context.selected_objects)
    parts = [(obj.data, obj.matrix_world.copy()) for obj in imported if obj.type == "MESH"]
    for obj in imported:
        bpy.data.objects.remove(obj, do_unlink=True)
    return parts


def place(parts, x, z, yaw=0, length_scale=1):
    transform = (Matrix.Translation(kit.g(x, 0, z))
                 @ Matrix.Rotation(math.radians(yaw), 4, "Z")
                 @ Matrix.Diagonal((1, length_scale, 1, 1)))
    for data, model_matrix in parts:
        obj = bpy.data.objects.new(data.name, data)
        bpy.context.scene.collection.objects.link(obj)
        obj.matrix_world = transform @ model_matrix


def build():
    names = ["power_pole", "power_pole_lean", "power_wire", "mesa_a", "mesa_b",
             "butte", "rim_far", "scrub_a", "scrub_b", "scrub_c", "rocks_small", "fence"]
    models = {name: load_parts(name) for name in names}
    desert.road(0, 0, 150)
    desert.van(0, 63.7)
    desert.van(-3.6, 41)
    tie_station = 11.25
    stations = (72, 36, 0, -36, -72)
    mounts = []
    for i, z in enumerate(stations):
        lean = i == 2
        place(models["power_pole_lean" if lean else "power_pole"], 10.6, z)
        _, offset = desert.pole_center(tie_station, lean)
        mounts.append(z + offset)
    for a,b in zip(mounts, mounts[1:]):
        place(models["power_wire"], 10.6, a, length_scale=(a-b)/36)
    for z in range(-66, 67, 12):
        place(models["fence"], -6.6, z, yaw=180)

    rng = random.Random(217)
    vegetation = ("scrub_a", "scrub_b", "scrub_a", "scrub_c", "scrub_a")
    for side in (-1, 1):
        for i, station in enumerate(range(-71, 73, 5)):
            # Small islands of grass and stone with a gap between them.
            x = side * rng.uniform(8.0, 12.0)
            z = station + rng.uniform(-1.4, 1.4)
            place(models[vegetation[i % len(vegetation)]], x, z, rng.uniform(0,360))
            if i % 3 == 1:
                place(models["scrub_a"], x+side*.8, z-.7, rng.uniform(0,360))
                place(models["rocks_small"], x+side*2, z+1.5, rng.uniform(0,360))

    for z in (-1380,-780,-180,420):
        place(models["rim_far"], -400, z)
    place(models["mesa_a"], -530, -1400, -11)
    place(models["mesa_b"], 170, -2110, 7)
    place(models["butte"], 590, -1180, -15)
    bpy.context.view_layer.update()
    kit.no_collision("Review assembly of the exported models.")


def review_context():
    desert.dawn()
    # The low sun is ahead-right in the key picture. Only the review world
    # sees its disc and warm dust halo; the runtime supplies its own sky.
    tree = bpy.context.scene.world.node_tree
    sky = next(node for node in tree.nodes if node.bl_idname == "ShaderNodeBackground"
               and node.inputs[0].is_linked)
    sky_color = sky.inputs[0].links[0].from_socket
    coords = next(node for node in tree.nodes if node.bl_idname == "ShaderNodeTexCoord")
    distance = tree.nodes.new("ShaderNodeVectorMath")
    distance.operation = "DISTANCE"
    tree.links.new(coords.outputs["Generated"], distance.inputs[0])
    distance.inputs[1].default_value = (.29,.956,.045)
    glow = tree.nodes.new("ShaderNodeValToRGB")
    ramp = glow.color_ramp
    ramp.elements[0].color = (3,2.3,1,1)
    ramp.elements.new(.013).color = (3,2.3,1,1)
    ramp.elements.new(.018).color = (1,.48,.10,1)
    ramp.elements.new(.072).color = (.25,.09,.012,1)
    ramp.elements.new(.20).color = (0,0,0,1)
    ramp.elements[-1].color = (0,0,0,1)
    tree.links.new(distance.outputs["Value"],glow.inputs[0])
    addition = tree.nodes.new("ShaderNodeMixRGB")
    addition.blend_type = "ADD"
    addition.inputs[0].default_value = 1
    tree.links.new(sky_color,addition.inputs[1])
    tree.links.new(glow.outputs[0],addition.inputs[2])
    tree.links.new(addition.outputs[0],sky.inputs[0])
    desert.ground(3500)
