"""A six-tile, three-lane stretch of Night Shift with its two hammerheads.

The road, lane paint and van scale box are review props. The roadside,
joints, twin boxes and piers are instances of the actual exported meshes.
"""
import math
from pathlib import Path

import bpy
from mathutils import Matrix

import kit

MODELS = Path(__file__).resolve().parents[3] / "assets/models"
PAVED = 13.2
VAN_Z = 30
# render.py measures heights from the lowest pier, y=-34. Both roadsides and
# both deck ends balance about the centre, so the van-roof eye is at x=0.
PLAYER_VIEW = (0, 34 + 4.82, VAN_Z)
PLAYER_EYE = (0, 4.82, VAN_Z)
PLAYER_LOOK = (0, 0, 5)
EYE_TARGET = (0, -3.8, 9)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 153, 25.5, .38


def build():
    loaded = {}

    def place(name, x=0, z=0, reverse=False):
        if name not in loaded:
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=str(MODELS / f"w1_{name}.glb"))
            bpy.context.view_layer.update()
            imported = set(bpy.data.objects) - before
            loaded[name] = [(obj.data, obj.matrix_world.copy())
                            for obj in imported if obj.type == "MESH"]
            for obj in imported:
                bpy.data.objects.remove(obj, do_unlink=True)
        transform = Matrix.Translation(kit.g(x,0,z))
        if reverse:
            transform @= Matrix.Rotation(math.pi,4,"Z")
        for data, local in loaded[name]:
            obj = bpy.data.objects.new(name,data)
            bpy.context.scene.collection.objects.link(obj)
            obj.matrix_world = transform @ local

    asphalt = kit.mat("review_wet_asphalt","383B41",.32,.09)
    stripe = kit.mat("review_lane_white","D0CCC0",.58)
    shoulder = kit.mat("review_edge_ochre","DB9A37",.56)
    kit.box("road",(PAVED,.05,72),(0,-.025,0),asphalt,0)
    for z in range(-30,31,12):
        place("span_3",z=z)
        for side in (-1,1):
            place("deck_edge",side*PAVED/2,z,reverse=side<0)
        for offset in (-3,3):
            for x in (-1.8,1.8):
                kit.box("lane_dash",(.105,.004,2.3),(x,.002,z+offset),stripe,0)
    for side in (-1,1):
        kit.box("edge_line",(.12,.003,72),(side*5.66,.0015,0),shoulder,0)
    for z in (-18,18):
        place("pier_3",z=z)
        for x in (-3.6,0,3.6):
            place("joint",x,z)
        for x in (-6,6):
            place("joint_edge",x,z)
    place("barrier",-1.8,-16)
    place("barrier_end",-1.8,-10)
    kit.box("review_van",(2.5,3.2,5.1),(0,1.6,VAN_Z),
            kit.mat("review_van_shell","5C6268",.39,.25),.09)
    kit.no_collision("Composition of separately hull-checked exported assets.")
