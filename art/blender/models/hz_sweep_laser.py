"""One heavy scanning beam between two dockside optical carriages.

Double rails behind each lens and an open space beneath the head keep the
cutting line readable. Charge lamps stay visible from the approaching roof.
"""
import math

import hazard_b as h
import kit
from kit import box, cyl, prism, mat

HALF_SPAN = 4.5
AXIS_Y = 4.3
EYE_YAW = 159
EYE_HEIGHT = 4.6
EYE_DISTANCE = 1.10


def tower(side, suffix):
    x = side * HALF_SPAN
    amber = mat("charge_amber", "FF7516", .32, 0, 3.8)
    with kit.moving("post_"+suffix,(x,0,0),"translate",(1,0,0)):
        foot = [(-.77,0),(.77,0),(.70,.38),(.48,.65),(-.49,.65),(-.71,.42)]
        prism("anchor_shoe",foot,1.48,(x,0,0),h.iron(),axis="z")
        for z in (-1,1):
            h.stripes(1.21,.30,(x,.21,z*.747),.40)
        for z in (-.30,.30):
            box("rail",(.39,4.96,.26),(x,2.68,z),h.edge(),.038)
            box("rail_seam",(.10,4.69,.031),(x,2.68,z*1.46),h.recess(),.009)
        for i in range(5):
            box("rack_crossmember",(.30,.15,.74),(x,1.05+i*.76,0),h.iron(),.021)
        box("top_stop",(.63,.26,.99),(x,5.18,0),h.yellow(),.055)
        with kit.moving("head_"+suffix,(x,AXIS_Y,0),"translate",(0,1,0)):
            y = AXIS_Y
            cyl("carriage_axle",.51,.69,(x,y,0),h.recess(),"z",12)
            for z in (-.55,.55):
                cyl("trunnion",.36,.23,(x,y,z),h.iron(),"z",10)
            for u,r,length,material in [
                    (.0,.57,.89,h.yellow()),(.41,.48,.39,h.recess()),
                    (.65,.54,.16,h.iron()),(.83,.48,.15,h.yellow()),(.93,.38,.13,h.recess())]:
                cyl("optical_barrel",r,length,(x-side*u,y,0),material,"x",12,bevel=.03,smooth=False)
            cyl("light_emitter_"+suffix,.286,.055,(x-side*1.016,y,0),h.red(),"x",16)
            for i in range(3):
                box("cooling_fin",(.13,.40,1.07),(x+side*(-.14+i*.22),y-.05,0),
                    h.iron(),.025)
            box("charge_window",(.88,.32,.13),(x,y,.58),h.recess(),.04)
            box("light_charge_"+suffix,(.72,.19,.07),(x,y,.656),amber,.025)
            for i in (-1,0,1):
                box("lens_rib",(.041,.21,.085),(x+i*.18,y,.659),h.recess(),.004)
            h.eye("light_sensor_"+suffix,x,y+.40,.41,1,.079)


def beam(length):
    # Bake an eight-sided incandescent core with flat ribbon falloff on each
    # side. Both surfaces belong to one mesh; its midpoint is the scale pivot.
    from models.hz_laser_gate import laser
    laser("sweep",length,0)
    obj = kit.parts[-1]
    obj.location = kit.g(0,AXIS_Y,0)
    for v in obj.data.vertices:
        v.co.y *= 2.1
        v.co.z *= 2.1


def build():
    tower(-1,"l")
    tower(1,"r")
    length = 2*(HALF_SPAN-1.04)
    beam(length)
    kit.volume("cut", "kill", (length,.17,.17), (0,AXIS_Y,0))
