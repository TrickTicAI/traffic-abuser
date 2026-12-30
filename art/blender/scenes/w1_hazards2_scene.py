"""Three hazards in the travelling direction, viewed from a 3.2 m van.

The wall closes the right two lanes, the boom sweeps in from the left, and
the bridge is raised at the end of the approach. Uses the actual exports.
"""
import math
from pathlib import Path

import bpy
import kit


EYE_TARGET = (0, 1.6, -14)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 121, 13.5, .59
PLAYER_EYE = (-3.6, 4.82, 25)
PLAYER_LOOK = (-.2, 2.45, -7)


def place(name, x, z):
    path = Path(__file__).resolve().parents[3] / "assets/models" / (name + ".glb")
    bpy.ops.import_scene.gltf(filepath=str(path))
    root = bpy.data.objects[name]
    root.location += kit.g(x,0,z)
    return root


def build():
    place("hz_roadblock_wall_2",1.8,0)
    place("hz_gantry_arm",-6.8,-6)
    bridge = place("hz_bridge_leaf",0,-29)
    for node in bridge.children_recursive:
        if node.name in ("leaf","pinion"):
            node.rotation_mode = "XYZ"
            node.rotation_euler.x += math.radians(20 if node.name=="leaf" else -100)

    asphalt = kit.mat("review_asphalt","363B44",.46,.15)
    paint = kit.mat("review_paint","CBC6B1",.50,.03,.11)
    edge = kit.mat("review_edge","C48E34",.41,.10,.13)
    # The moving leaf supplies the pavement from z=-38 to -20.
    for start,end in ((-46,-38),(-20,33)):
        length=end-start
        mid=(start+end)/2
        kit.box("approach",(13.2,.32,length),(0,-.17,mid),asphalt,.01)
        for x in (-5.4,5.4):
            kit.box("shoulder",(.12,.008,length),(x,-.005,mid),edge,0)
        for z in range(start+3,end-1,8):
            for x in (-1.8,1.8):
                kit.box("dash",(.13,.008,2.60),(x,-.005,z),paint,0)
    for side in (-1,1):
        kit.box("bridge_abutment",(4.4,1.6,7.1),(side*6.05,-.81,-20),asphalt,.05)
    kit.box("van_scale_box",(2.5,3.2,5.1),(-3.6,1.59,25),
            kit.mat("scale_van","A5ACAF",.53,.18),.07)
    kit.no_collision("Review scene. Each imported hazard has its own exported hull.")
