"""Last Exit dock approach. The optional W1_BUILDINGS_VIEW=gate study shows
both blades down from the road at 100 m. All scenery comes from shipped GLBs.
"""
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Matrix

import kit

GATE_STUDY = os.environ.get("W1_BUILDINGS_VIEW") == "gate"
PLAYER_VIEW = PLAYER_EYE = (0,4.82,104.16 if GATE_STUDY else 64.16)
PLAYER_LOOK = (0,5,4.16) if GATE_STUDY else (2,4.6,-2)
EYE_TARGET = (0,3.8,2) if GATE_STUDY else (0,6,1)
EYE_HEIGHT = 4.1 if GATE_STUDY else 5.35
EYE_YAW = 155 if GATE_STUDY else -175
EYE_DISTANCE = 1.10 if GATE_STUDY else .186
_TEMPLATES = {}


def place(name,x=0,z=0,yaw=0):
    """Use linked meshes. Pose the actual gate nodes before saving matrices."""
    if name not in _TEMPLATES:
        source = Path(__file__).resolve().parents[3]/"assets/models"/(name+".glb")
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(source))
        objects = set(bpy.data.objects)-before
        if name == "w1_port_gate_3":
            for lane in (1,2):
                arm=next(obj for obj in objects if obj.name == f"arm_{lane}")
                arm.location += kit.g(0,-1.2,0)
        bpy.context.view_layer.update()
        _TEMPLATES[name] = [(obj.name,obj.data,obj.matrix_world.copy())
                            for obj in objects if obj.type=="MESH"]
        for obj in objects:
            bpy.data.objects.remove(obj,do_unlink=True)
    transform = Matrix.Translation(kit.g(x,0,z)) @ Matrix.Rotation(math.radians(yaw),4,"Z")
    for label,data,local in _TEMPLATES[name]:
        instance=bpy.data.objects.new(label,data)
        bpy.context.collection.objects.link(instance)
        instance.matrix_world=transform@local


def practical(name, location, direction, diameter, colour, watts):
    """Review-only light thrown by an authored fixture onto its surroundings."""
    light=bpy.data.lights.new(name,"AREA")
    light.energy,light.color=watts,colour
    light.shape,light.size="DISK",diameter
    lamp=bpy.data.objects.new(name,light)
    bpy.context.collection.objects.link(lamp)
    lamp.location=kit.g(*location)
    lamp.rotation_euler=kit.g(*direction).to_track_quat("-Z","Y").to_euler()


def build():
    kit.no_collision("Placement review of the exported buildings at the port gate.")
    place("w1_port_gate_3")
    kit.box("van",(2.5,3.2,5.1),(0,1.6,4.16),kit.mat("scale_van","798896",.37,.31),.08)
    if GATE_STUDY:
        bpy.context.view_layer.update()
        return
    quay=kit.mat("quay","424953",.89)
    asphalt=kit.mat("oiled_asphalt","333945",.39,.18)
    paint=kit.mat("road_paint","B8BBBC",.49,emit=.09)
    kit.box("quay",(113,.48,202),(1,-.49,-27),quay,.05)
    kit.box("three_lane_road",(13.2,.32,202),(0,-.16,-27),asphalt,.025)
    for f in (-1,1):
        kit.box("shoulder_line",(.145,.009,202),(f*5.47,.004,-27),paint,0)
        for z in range(-120,75,12):
            kit.box("dash",(.13,.012,3.35),(f*1.8,.006,z),paint,0)
    for i in range(6):
        z=55-12*i
        place("w1_warehouse_bay",14.4,z)
        if "--night" in sys.argv:
            practical("dock_sodium",(13.92,5.24,z),(-.40,-1,0),.95,(1,.44,.15),110)
    if "--night" in sys.argv:
        for x in (-3.6,0,3.6):
            practical("canopy_downlight",(x,6.18,2.7),(0,-1,0),1.34,(1,.90,.76),235)
        practical("yard_lights",(30.4,29.6,8),(-.45,-1,0),5.3,(1,.85,.66),4500)
    place("w1_warehouse_end",28.4,-11,180)
    place("w1_floodlight_mast",30.4,8)
    # Horizontal sightlines from the 4.82 m eye to these two bases are 150 m.
    for model,x in (("w1_floodlight_mast",33),("w1_control_tower",-34)):
        place(model,x,PLAYER_EYE[2]-math.sqrt(150**2-x**2),135 if x<0 else 0)
    bpy.context.view_layer.update()
