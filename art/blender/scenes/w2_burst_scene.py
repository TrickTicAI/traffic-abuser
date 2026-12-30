"""Dry Run daylight convoy study. An open tipper in the centre lane, a van
bursting on the left, a closed container entering the wind on the right.
The dust devil stands upwind and the shoulder sock points across the road.
"""
import math

import bpy
import kit
import truck
import w2_burst as burst
from models import dump, w2_shell_container, w2_shell_van

PLAYER_EYE, PLAYER_LOOK = (.9,4.82,24), (-2.2,6.2,-10)
EYE_TARGET, EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (-3,8,-15), 133, 13, 1.03


def chassis(length):
    front = -length/2
    truck.cab(front-2.2,2.2,2.54)
    kit.box("chassis_witness",(2.24,.40,length+.4),(0,.8,-.14),truck.m_dark(),.04)
    truck.running_gear((front-1.13,length/2-1.04),1.01,.50)


def build():
    burst.pitch_dump(burst.stage(dump.build, (0,0,5)),30)
    burst.stage(lambda: chassis(5.1), (-3.6,0,-11))
    burst.open_shell(w2_shell_van.build, (-3.6,1,-11))
    burst.stage(lambda: chassis(12.2), (3.6,0,-30))
    burst.stage(w2_shell_container.build, (3.6,1,-30))
    burst.stage(burst.gust, (0,0,-27))
    burst.stage(burst.dust_devil, (-18,0,-30))
    sock = burst.stage(burst.windsock, (8.1,0,-6))
    burst.child(sock,"sock").rotation_euler.z = -math.pi/2
    bpy.context.view_layer.update()


def review_context():
    burst.road_context(van_x=0, van_z=24, length=160, road_z=-38)
    burst.ground_witness(350,350,z=-75)
    burst.dawn_context()
