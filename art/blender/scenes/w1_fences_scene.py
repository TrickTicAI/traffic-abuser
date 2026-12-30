"""A van approaches the kick wall opposite a guard rail and sliding gate.

Five noise-wall tiles show the specified sixty metres. Use W1_WALL_TILES=8
for the ninety-six-metre seam and sightline check. All pieces are built from
the exported meshes. The left edge is turned 180 degrees on the road.
"""
import math
import os
from pathlib import Path

import bpy
from mathutils import Matrix

import kit


MODELS = Path(__file__).resolve().parents[3] / "assets/models"
TILES = int(os.environ.get("W1_WALL_TILES",5))
PLAYER_EYE = PLAYER_VIEW = (0,4.82,31)
PLAYER_LOOK = (-.8,2.35,5)
EYE_TARGET = (-.8,1.92,8)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 171, 5.8, .32


def build():
    library = {}

    def place(name, x, z, left=False, gate_open=0, reverse_station=False):
        if name not in library:
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=str(MODELS/f"w1_{name}.glb"))
            bpy.context.view_layer.update()
            objects = set(bpy.data.objects)-before
            library[name] = [(obj.data,obj.matrix_world.copy(),
                              obj.parent is not None and obj.parent.name=="gate")
                             for obj in objects if obj.type=="MESH"]
            for obj in objects:
                bpy.data.objects.remove(obj,do_unlink=True)
        transform = Matrix.Translation(kit.g(x,0,z))
        if left:
            transform @= Matrix.Rotation(math.pi,4,"Z")
        if reverse_station:
            transform @= Matrix.Diagonal((1,-1,1,1))  # Blender Y is Godot -Z.
        for data,local,moving in library[name]:
            obj = bpy.data.objects.new(name,data)
            bpy.context.scene.collection.objects.link(obj)
            slide = Matrix.Translation(kit.g(0,0,gate_open if moving else 0))
            obj.matrix_world = transform @ slide @ local

    zmin,zmax = 30-12*TILES-6,40
    length = zmax-zmin
    mid = (zmax+zmin)/2
    kit.box("asphalt",(13.2,.18,length),(0,-.09,mid),kit.mat("wet_asphalt","363A43",.33,.06),0)
    for x in (-7.1,7.1):
        kit.box("verge_support",(1,.18,length),(x,-.09,mid),kit.mat("edge_cast","716C66",.88),0)
    for x in (-5.62,5.62):
        kit.box("shoulder",(.11,.004,length),(x,.002,mid),kit.mat("edge_paint","C4AD82",.77),0)
    for z in range(zmin+2,zmax,6):
        for x in (-1.80,1.80):
            kit.box("dash",(.11,.006,2.5),(x,.003,z),kit.mat("lane_paint","D3D2BD",.70),0)
    for i in range(TILES):
        place("noise_wall",6.6,24-12*i)
    # Put the low W-beam in the foreground. Its return is fully within the
    # left verge, with a service entrance beyond. The leaf is halfway open.
    place("guard_rail_end",-6.6,19,True,reverse_station=True)
    place("guard_rail",-6.6,13,True)
    place("fence_gate",-6.6,1,True,3)
    for i in range(TILES-3):
        place("fence",-6.6,-11-12*i,True)
    kit.box("van_witness",(2.5,3.2,5.1),(0,1.6,31),kit.mat("review_van","606A71",.46,.18),.09)
    kit.no_collision("Placement sheet of the five independently hull-checked GLBs.")
