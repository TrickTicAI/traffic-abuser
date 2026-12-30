"""Five 24 m wall modules per side, eight metres beyond a three-lane road.

The roof camera tracks the middle lane toward the two gateposts on the far
apron. Upper and lower rock courses and their collision-free rim caps come
from the same builders as the exports. Sky and dawn lighting are review only.
"""
import math
from pathlib import Path

import bpy
from mathutils import Vector

import kit
import w2_canyon as canyon


PLAYER_EYE = (0,4.82,36)
PLAYER_LOOK = (0,6.8,-54)
EYE_YAW = 160
EYE_HEIGHT = 67
EYE_DISTANCE = 1.35
EYE_TARGET = (0,14,-8)


def build():
    # Reuse each finished set of meshes. Objects share mesh data, so the
    # assembled review has real transformed bounds even in the side views.
    sources = {}

    def place(key, builder, x, y, z, yaw=0):
        if key not in sources:
            builder()
            root = kit.finish("source_"+key)
            sources[key] = [(o.data,o.matrix_local.copy()) for o in root.children]
            for obj in list(root.children)+[root]:
                bpy.data.objects.remove(obj,do_unlink=True)
            kit.hull["shapes"].clear()
            kit.hull.pop("out_of_reach",None)
            kit.hull.pop("no_collision",None)
        root = bpy.data.objects.new(key+"_mount",None)
        bpy.context.collection.objects.link(root)
        root.location = kit.g(x,y,z)
        root.rotation_euler.z = math.radians(yaw)
        for mesh,transform in sources[key]:
            obj = bpy.data.objects.new(key,mesh)
            bpy.context.collection.objects.link(obj)
            obj.parent = root
            obj.matrix_local = transform

    for side,sequence in [(1,(11,54,93,54,11)),(-1,(93,11,54,11,93))]:
        yaw = 0 if side==1 else 180
        for i,seed in enumerate(sequence):
            z = 48-24*i
            place("wall_"+str(seed),lambda: canyon.wall(seed),14.6*side,0,z,yaw)
            place("rim",canyon.rim,14.6*side,36,z,yaw)
            if i in (0,2,3):
                place("talus",canyon.talus,12.7*side,0,z-3,yaw)
        place("gate",canyon.gate,10*side,0,-57,yaw)
    place("spire",canyon.spire,-11,0,-28)
    # The isolated canyon floor has the old road's full paved width.
    kit.box("sand_floor",(54,.6,124),(0,-.53,0),kit.mat("review_sand",(.80,.52,.30),1),0)
    kit.box("pale_road_slab",(13.2,.23,120),(0,-.115,0),
            kit.mat("review_pavement","A99C91",.93),0)
    ivory = kit.mat("review_lane_paint","CEC0AC",.93)
    for z in range(-54,60,12):
        for x in (-1.8,1.8):
            kit.box("lane_dash",(.12,.008,3.1),(x,.003,z),ivory,0)
    for x in (-5.4,5.4):
        kit.box("shoulder_line",(.14,.01,120),(x,.004,0),ivory,0)
    van = kit.mat("review_van","778795",.7)
    for x,z in [(0,36),(-3.6,-5)]:
        kit.box("van_scale_box",(2.5,3.2,5.1),(x,1.6,z),van,.07)
    kit.no_collision("Assembled review. Each reachable exported model has its own hull.")
    bpy.context.view_layer.update()


def review_context():
    # Window coordinates keep the approved rectangular dawn plate undistorted
    # across each review panel. The sky is never stored in a model or a GLB.
    scene = bpy.context.scene
    scene.render.film_transparent = False
    world = scene.world
    world.use_nodes = True
    nodes,links = world.node_tree.nodes,world.node_tree.links
    uv = nodes.new("ShaderNodeTexCoord")
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(Path(__file__).resolve().parents[2]/"inputs/w2-sky-b.png"))
    # The plate's distant mesa lies a few percent above its bottom. Align
    # that datum with the road horizon in the perspective panel.
    scale = nodes.new("ShaderNodeVectorMath")
    scale.operation = "MULTIPLY"
    scale.inputs[1].default_value = (.85,.62,1)
    links.new(uv.outputs["Window"],scale.inputs[0])
    shift = nodes.new("ShaderNodeVectorMath")
    shift.operation = "ADD"
    shift.inputs[1].default_value = (.075,-.216,0)
    links.new(scale.outputs[0],shift.inputs[0])
    tex.extension = "EXTEND"
    links.new(shift.outputs[0],tex.inputs["Vector"])
    light = nodes.new("ShaderNodeLightPath")
    mix = nodes.new("ShaderNodeMixRGB")
    mix.inputs[1].default_value = (.40,.33,.49,1)
    links.new(light.outputs["Is Camera Ray"],mix.inputs[0])
    links.new(tex.outputs["Color"],mix.inputs[2])
    links.new(mix.outputs[0],nodes["Background"].inputs["Color"])
    sun = bpy.data.lights.new("low desert sun","SUN")
    sun.color = (1,.75,.55)
    sun.energy = 3.4
    sun.angle = math.radians(3)
    obj = bpy.data.objects.new("low desert sun",sun)
    scene.collection.objects.link(obj)
    obj.rotation_euler = Vector((-.58,-.8,-.58)).to_track_quat("-Z","Y").to_euler()
