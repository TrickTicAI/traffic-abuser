"""Ninety-six metres of the 3-lane elevated road and its 48 m approach on fill.

The player's eye is on a middle-lane van roof. The lower perspective in the
eye-level panel looks obliquely back through the piers from the dry wash.
The scene instances the exported models, including the two rotated left runs.
"""
import math
from pathlib import Path

import bpy
import kit
from mathutils import Matrix
from w2_viaduct import sand

PLAYER_EYE, PLAYER_LOOK = (0, 4.82, -39), (.95, .3, -63)
EYE_TARGET = (0, -8.9, 10)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 143, 25, .76
ASSETS = Path(__file__).resolve().parents[3] / "assets" / "models"


def place_run(name, placements):
    """Import each model once. Linked copies reuse the same meshes and materials."""
    existing = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(ASSETS / (name + ".glb")))
    new = set(bpy.data.objects) - existing
    bpy.context.view_layer.update()
    meshes = [(obj.name, obj.data, obj.matrix_world.copy()) for obj in new if obj.type == "MESH"]
    for obj in new:
        bpy.data.objects.remove(obj, do_unlink=True)
    for x, z, yaw in placements:
        pose = Matrix.Translation(kit.g(x, 0, z)) @ Matrix.Rotation(math.radians(yaw), 4, 'Z')
        for label, data, offset in meshes:
            obj = bpy.data.objects.new(label, data)
            bpy.context.collection.objects.link(obj)
            obj.matrix_world = pose @ offset


def build():
    elevated = range(-42, 43, 12)
    grade = range(-90, -53, 12)
    place_run("w2_span_3", [(0,z,0) for z in elevated])
    place_run("w2_bent_3", [(0,z,0) for z in (-36,0,36)])
    for name, stations in (("w2_deck_edge",elevated),("w2_guard_rail",grade)):
        place_run(name, [(x,z,r) for z in stations for x,r in ((6.6,0),(-6.6,180))])
    place_run("w2_guard_rail_end", [(-6.6,-96,180)])
    place_run("w2_sand_drift_a", [(6.6,-63,0),(-6.6,-85,180)])
    place_run("w2_sand_drift_b", [(-6.6,-56,180),(6.6,-82,0)])

    # Witnesses: the highway's own asphalt, pavements on fill and one box van.
    road = kit.mat("road_witness", (.53,.51,.49),.9)
    paint = kit.mat("paint_faded", (.82,.78,.70),.8)
    kit.box("three_lane_road",(13.2,.05,144),(0,-.025,-24),road,0)
    for x in (-5.63,5.63):
        kit.box("shoulder_line",(.15,.004,144),(x,.003,-24),paint,0)
    for x in (-1.8,1.8):
        for z in range(-90,46,12):
            kit.box("lane_dash",(.16,.004,4),(x,.003,z),paint,0)
    kit.box("van_box",(2.5,3.2,5.1),(-3.6,1.6,-69),
            kit.mat("van_paint",(.76,.74,.69),.75),.075)
    for sign in (-1,1):
        kit.box("van_tail_rail",(.08,3.1,.06),(-3.6+sign*1.18,1.58,-66.45),
                kit.mat("oxidised_trim",(.60,.34,.17),.73),.012)
    embankment = [(-34,-25.2),(-17,-12),(-9,-1.8),(-6.6,-.061),
                  (6.6,-.061),(9,-1.8),(17,-12),(34,-25.2)]
    kit.prism("sand_approach",embankment,48,(0,0,-72),sand(),"z",0)
    # A wash floor clips the buried portions of the piers in the two perspective
    # views. Keep it outside the measurements used to frame the structural sheet.
    kit.no_collision("Review scene with instanced GLBs and scale witnesses.")
    bpy.context.view_layer.update()


def review_context():
    ground = kit.box("wash_floor",(3200,.10,3200),(0,-25.05,-30),
                     kit.mat("wash_floor",(.66,.45,.32),1),0)
    def backdrop(scene, *_):
        perspective = scene.camera.data.type == "PERSP"
        ground.hide_render = not perspective
        scene.render.film_transparent = not perspective
        if not perspective:
            return
        scene.world.use_nodes = True
        nodes = scene.world.node_tree.nodes
        if nodes.get("Review dawn"):
            return
        links = scene.world.node_tree.links
        # Only camera rays see the gradient; the studio illuminates all sheets.
        direction = nodes.new("ShaderNodeTexCoord")
        separate = nodes.new("ShaderNodeSeparateXYZ")
        links.new(direction.outputs["Normal"],separate.inputs[0])
        sky = nodes.new("ShaderNodeValToRGB")
        sky.name = "Review dawn"
        sky.color_ramp.elements[0].color = (.82,.57,.47,1)
        sky.color_ramp.elements[1].position = .42
        sky.color_ramp.elements[1].color = (.26,.42,.61,1)
        elevation = nodes.new("ShaderNodeMath")
        elevation.operation = "MULTIPLY"
        elevation.inputs[1].default_value = -1
        links.new(separate.outputs["Z"],elevation.inputs[0])
        links.new(elevation.outputs[0],sky.inputs[0])
        background = nodes.new("ShaderNodeBackground")
        links.new(sky.outputs["Color"],background.inputs[0])
        mix = nodes.new("ShaderNodeMixShader")
        output = nodes.get("World Output")
        links.new(output.inputs[0].links[0].from_socket,mix.inputs[1])
        links.new(background.outputs[0],mix.inputs[2])
        links.new(nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"],mix.inputs[0])
        links.new(mix.outputs[0],output.inputs[0])
    bpy.app.handlers.render_pre.append(backdrop)
