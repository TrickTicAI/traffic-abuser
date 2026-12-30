"""Dust Off mounting. The launch edge is at z=0 and the landing edge at z=−30."""
import math

import kit
import w2_bridge as bridge

PLAYER_EYE = (0, 4.82, 60)
PLAYER_LOOK = (0, 1.7, -3)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -83, 23, .35
EYE_TARGET = (0, -.8, -13)


def build():
    surface=kit.mat("review_pavement",(.58,.55,.51),.9)
    lip_y=20*math.tan(math.radians(6))
    kit.box("approach",(13.2,.60,47),(0,-.30,43.5),surface,.025)
    kit.box("landing",(13.2,.70,35),(0,lip_y-.35,-47.5),surface,.02)
    for z0,length in ((67,47),(-30,35)):
        road_y=0 if z0==67 else lip_y
        bridge.road_paint(6.6,length,3,start=z0,y=road_y+.008)
    # Stop the paving at the rear fold. Each slim setback underneath the
    # nosing lets the flush steel receiver sit in the concrete edge.
    z=.298
    kit.prism("wedge",[(20,0),(z,lip_y-z*math.tan(math.radians(6))),
                       (z,lip_y-.31),(0,lip_y-.31),(0,-.60),(20,-.60)],
              13.2,(0,0,0),surface,"x",.003)
    for x in (-3.6,0,3.6):
        bridge.review_asset("w2_kicker_lip",x,lip_y,0,pitch=6)
        bridge.review_asset("w2_mark_kicker",x,lip_y,0,pitch=6)
        bridge.review_asset("w2_gap_face",x,lip_y,0)
        bridge.review_asset("w2_gap_face",x,lip_y,-30,yaw=180)
    # Shoulders close the cross-section outside the three lane fittings.
    for side in (-1,1):
        kit.prism("shoulder",[(0,lip_y),(20,0),(20,-.62),(0,lip_y-.62)],
                  1.2,(side*6,0,0),surface,"x",.012)
    for z,y in ((8,-.60),(-37,lip_y-.70)):
        kit.box("abutment_cap",(12.6,.92,1.75),(0,y-.46,z),bridge.mat("concrete_old"),.06)
        for x in (-5.5,0,5.5):
            kit.box("abutment_column",(1.16,9.2,1.55),(x,y-5.52,z),bridge.mat("concrete_stain"),.07)
    bridge.van(-3.6,0,24)
    kit.no_collision("Gap review scene. All dimensions are mounting witnesses.")
