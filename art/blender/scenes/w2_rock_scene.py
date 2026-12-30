"""Dry Run placement study made from the nine exported mechanic GLBs.

Two contiguous Narrows cross sections occupy the main road. The parallel
three-lane road shows Tipper's needle and a separate Rockfall station.
"""
import math
from pathlib import Path

import bpy
from mathutils import Matrix

import kit
import w2_rock as rock


PLAYER_EYE = (2.7, 4.82, 29)
PLAYER_LOOK = (2.2, 5.25, 7)
# The second roof camera is inside the 5.2 m Chimney.
EYE_TARGET = (.4, 5.1, -25)
EYE_YAW = -174
EYE_DISTANCE = .105
EYE_HEIGHT = 5.32

ASSETS = Path(__file__).resolve().parents[3] / "assets/models"


class Models:
    """Reuse imported geometry. Each placement keeps its model-frame transform."""

    def __init__(self):
        self.sources = {}

    def place(self, name, at, yaw=0, mirror=False, tilt=0):
        if name not in self.sources:
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=str(ASSETS / f"w2_{name}.glb"))
            added = set(bpy.data.objects) - before
            bpy.context.view_layer.update()
            self.sources[name] = [(obj.data, obj.matrix_world.copy())
                                  for obj in added if obj.type == "MESH"]
            for obj in added:
                bpy.data.objects.remove(obj, do_unlink=True)
        transform = (Matrix.Translation(kit.g(*at))
                     @ Matrix.Rotation(math.radians(yaw), 4, "Z")
                     @ Matrix.Rotation(math.radians(tilt), 4, "X")
                     @ Matrix.Diagonal((-1 if mirror else 1, 1, 1, 1)))
        for mesh, local_matrix in self.sources[name]:
            obj = bpy.data.objects.new(name, mesh)
            bpy.context.collection.objects.link(obj)
            obj.matrix_world = transform @ local_matrix


def pavement(x, start, end, lanes):
    width = {1:5.2, 2:9.0, 3:13.2}[lanes]
    length = start-end
    surface = kit.mat("review_pavement","A39C92",.95)
    paint = rock.mat("paint_faded")
    kit.box("pavement",(width,.20,length),(x,-.10,(end+start)/2),surface,.025)
    for sign in (-1,1):
        kit.box("edge_line",(.11,.005,length),(x+sign*(width/2-.29),.0025,
                                               (end+start)/2),paint,0)
    for i in range(1,lanes):
        for z in range(math.ceil(end)+2,math.floor(start)-2,12):
            kit.box("lane_dash",(.16,.006,4),(x+(i-lanes/2)*3.6,.003,z),paint,0)


def van(x,z):
    kit.box("scale_van",(2.5,3.2,5.1),(x,1.6,z),
            kit.mat("review_van","7B8792",.66),.065)


def slot(models, start, half_width):
    for sign in (-1,1):
        x = sign*half_width
        models.place("panel_end",(x,0,start),mirror=sign < 0)
        for i in range(4):
            z = start-8.5*i
            models.place("panel",(x,0,z),mirror=sign < 0)
            if i < 3:
                models.place("panel_joint",(x,0,z-8),mirror=sign < 0)
        models.place("panel_end",(x,0,start-33.5),yaw=180,mirror=sign > 0)


def build():
    models = Models()
    pavement(0,42,-7,2)
    pavement(0,-7,-60,1)
    slot(models,30,4.5)
    slot(models,-14,2.6)
    van(2.7,31)
    van(0,-22)
    pavement(-27,48,-70,3)
    models.place("rubble_wall_3",(-27,0,-57))
    van(-30.6,-48)
    # Both pile footprints run four modules end to end. Reverse alternate
    # modules about their centre by offsetting the upstream origin 12 m.
    for i in range(4):
        station = 37 - i*11.55
        z = station-(12 if i%2 else 0)
        models.place("rock_pile_a",(-25.2,0,z),yaw=180 if i%2 else 0)
        models.place("rock_pile_b",(-19.92,0,z),yaw=180 if i%2 else 0)
    models.place("rock_net",(-8,32,-26))
    kit.box("rim_witness",(3.2,1.2,4.5),(-6.4,31.4,-26),rock.mat("rock_red"),.10)
    models.place("boulder",(-27,8.1,-26),tilt=31)
    models.place("boulder_ring",(-27,0,-26))
    van(-30.6,-17)
    rock.review_sun()
    kit.no_collision("Placement study of the exported rock mechanic models.")
    bpy.context.view_layer.update()
