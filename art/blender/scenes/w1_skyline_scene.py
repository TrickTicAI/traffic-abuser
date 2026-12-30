"""The Night Shift district viewed from a middle-lane van, 30 m above the quay."""

import math
from pathlib import Path

import bpy
from mathutils import Matrix

import kit

PLAYER_VIEW = PLAYER_EYE = (0, 4.82, 0)
PLAYER_LOOK = (3, 4, -95)
EYE_TARGET = (95, 10, -88)
EYE_HEIGHT, EYE_YAW, EYE_DISTANCE = 40.82, -136, .0565


_templates = {}


def place(model, x, y, z, yaw=0):
    """Place the shipped mesh at its level transform. Load each unique GLB once."""
    if model not in _templates:
        glb = Path(__file__).resolve().parents[3] / "assets/models" / (model + ".glb")
        existing = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(glb))
        imported = set(bpy.data.objects) - existing
        bpy.context.view_layer.update()
        _templates[model] = [(obj.name, obj.data, obj.matrix_world.copy())
                             for obj in sorted(imported, key=lambda obj: obj.name) if obj.type == "MESH"]
        for obj in imported:
            bpy.data.objects.remove(obj, do_unlink=True)
    transform = Matrix.Translation(kit.g(x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
    for name, mesh, local in _templates[model]:
        instance = bpy.data.objects.new(name, mesh.copy())
        bpy.context.collection.objects.link(instance)
        instance.matrix_world = transform @ local
        kit.parts.append(instance)


def build():
    kit.box("quay", (1200, 1, 1570), (588, -30.5, -720), kit.mat("quay_ground", "29343B", .89), 0)
    kit.box("water", (1188, .2, 1570), (-606, -30.1, -720), kit.mat("harbour_water", "102B3D", .19, .38), 0)
    kit.box("viaduct", (13.2, 1.8, 1390), (0, -.9, -647), kit.mat("asphalt", "343942", .76), .06)
    edge = kit.mat("barrier_concrete", "666A6C", .83)
    paint = kit.mat("lane_paint", "A0A6AA", .78, emit=.13)
    marker = kit.mat("barrier_reflector", "FF9340", .42, emit=.65)
    for side in (-1, 1):
        kit.box("parapet", (.60, 1.10, 1390), (side * 6.30, .55, -647), edge, .09)
        kit.box("amber_edge", (.04, .09, 1390), (side * 5.985, .83, -647), marker, 0)
        kit.box("shoulder_line", (.12, .012, 1390), (side * 5.45, .008, -647), edge, 0)
        for station in range(-1320, 48, 12):
            kit.box("lane_dash", (.13, .012, 3.5), (side * 1.8, .008, station), paint, 0)
    kit.box("scale_van", (2.5, 3.2, 5.1), (0, 1.6, -1.7), kit.mat("scale_van_paint", "475665", .52), .12)
    for z in range(20, -524, -60):
        place("w1_block_low", 31.6, -30, z)
    for builder, x, z, heading in [
        ("w1_tower_b", 156, -54, 64), ("w1_tower_c", 106, -37, 34),
        ("w1_tower_b", 172, -163, 31), ("w1_tower_c", 134, -100, -43),
        ("w1_tower_a", 230, -151, 17), ("w1_tower_c", 159, -87, 61),
        ("w1_tower_a", 214, -93, 11), ("w1_tower_c", 193, -38, 64),
        ("w1_tower_c", 60, -79, 16), ("w1_tower_b", 83, -161, 20),
        ("w1_tower_a", 124, -227, -15), ("w1_tower_b", 156, -197, 92),
        ("w1_tower_c", 100, -298, -35), ("w1_tower_a", 185, -330, 32),
        ("w1_tower_b", 64, -351, 95), ("w1_tower_c", 162, -413, 110),
        ("w1_tower_a", 244, -477, 52), ("w1_tower_b", 89, -507, 71),
        ("w1_tower_c", 75, -570, 180), ("w1_tower_a", 121, -665, 71)]:
        place(builder, x, -30, z, heading)
    kit.box("tank_quay", (112, 2, 85), (-63, -30.8, -319), edge, .12)
    place("w1_tank_farm", -67, -29.8, -313, -9)
    place("w1_ship", -173, -30, -245, 72)
    # Two 1,200 m tiles share the point 1.5 km down-road. Return the
    # outer ends towards the viewer to span the full 90-degree game view.
    bend = math.radians(26)
    for side in (-1, 1):
        place("w1_skyline_card", side * 600 * math.cos(bend), -36, -1500 + 600 * math.sin(bend),
              -side * 26)
    kit.no_collision("Placement review above the quay.")


def review_context():
    # Put the approved sky behind transparent texels for the night review.
    # Camera rays see the panorama; studio light continues to reach the models.
    scene = bpy.context.scene
    if scene.world.color[0] > .1:
        return
    from mathutils import Vector
    scene.render.film_transparent = False
    world = scene.world
    world.use_nodes = True
    tree = world.node_tree
    nodes, links = tree.nodes, tree.links
    studio = nodes.get("Background")
    studio.inputs["Color"].default_value = (.012, .016, .03, 1)
    sky = nodes.new("ShaderNodeTexImage")
    source = Path(__file__).resolve().parents[4] / "leap/art/inputs/sky-night.png"
    sky.image = bpy.data.images.load(str(source), check_existing=True)
    # Project the upper hemisphere onto the sky reference. Low rays see the
    # orange haze. Rays up through the towers reach the indigo and stars.
    tex = nodes.new("ShaderNodeTexCoord")
    sep = nodes.new("ShaderNodeSeparateXYZ")
    links.new(tex.outputs["Generated"], sep.inputs[0])
    mapper = nodes.new("ShaderNodeVectorMath")
    mapper.operation = "MULTIPLY_ADD"
    mapper.inputs[1].default_value = Vector((.5, 1.6, 0))
    mapper.inputs[2].default_value = Vector((.5, .12, 0))
    uv = nodes.new("ShaderNodeCombineXYZ")
    links.new(sep.outputs["X"], uv.inputs["X"])
    elevation = nodes.new("ShaderNodeMath")
    elevation.operation = "ABSOLUTE"
    links.new(sep.outputs["Z"], elevation.inputs[0])
    links.new(elevation.outputs[0], uv.inputs["Y"])
    links.new(uv.outputs[0], mapper.inputs[0])
    links.new(mapper.outputs[0], sky.inputs["Vector"])
    sky.extension = "EXTEND"
    background = nodes.new("ShaderNodeBackground")
    background.inputs["Strength"].default_value = .43
    links.new(sky.outputs["Color"], background.inputs["Color"])
    mix = nodes.new("ShaderNodeMixShader")
    links.new(nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"], mix.inputs[0])
    links.new(studio.outputs[0], mix.inputs[1])
    links.new(background.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes.get("World Output").inputs["Surface"])
