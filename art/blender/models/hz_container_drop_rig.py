"""Quayside container crane with a travelling winch and a four-lock spreader.

Origin under the load. Mate the existing hz_container (6.1 m along X) by
placing its roof at the spreader's twistlocks.
"""
import hazard_b as h
import kit
from kit import box, cyl, mat, prism
from w1_hoisting import rod

EYE_YAW = 151
EYE_HEIGHT = 6.9
EYE_DISTANCE = 1.2
HOOK_Y = 6.18


def crane():
    foot = [(-1.42,0),(1.39,0),(1.34,.54),(.88,1.13),(-1.00,1.13),(-1.39,.58)]
    mast_x=-7.4
    prism("quay_base",foot,3.6,(mast_x,0,0),h.iron(),axis="z",bevel=.085)
    for z in (-1,1):
        h.stripes(2.51,.46,(mast_x,.31,z*1.805),.68)
    # Tapered welded mast with splayed feet and an enclosed high operator cab.
    column=[(-1.05,.88),(1.00,.88),(.46,2.08),(.40,7.08),
            (1.00,8.42),(.32,9.00),(-.41,8.62),(-.81,3.00)]
    prism("mast",column,1.83,(mast_x,0,0),h.yellow(),axis="z",bevel=.08)
    for z in (-.95,.95):
        box("mast_wear_panel",(.51,4.63,.085),(mast_x-.08,4.58,z),h.iron(),.035)
        for i in range(6):
            box("ladder_rung",(.56,.056,.093),(mast_x-.08,3.88+i*.47,z*1.07),h.edge(),.01)
    jib=[(-9.17,8.15),(-7.33,8.06),(-6.17,7.38),(-5.67,7.36),(-4.96,8.42),
         (4.09,8.42),(4.42,8.73),(4.42,9.15),(-8.87,9.33)]
    prism("box_jib",jib,1.50,(0,0,0),h.iron(),axis="z",bevel=.065)
    for z in (-.77,.77):
        box("wear_chord",(11.05,.19,.13),(-1.42,9.11,z),h.yellow(),.018)
        for x in [-5.52,-3.62,-1.72,.18,2.08,3.90]:
            box("jib_stiffener",(.16,.54,.15),(x,8.77,z),h.edge(),.015)
    box("hoist_track",(10.0,.22,1.12),(-.77,8.42,0),h.recess(),.025)
    cab=[(-.76,-.63),(.66,-.63),(.82,-.39),(.82,.63),(-.69,.63),(-.83,.43)]
    prism("service_cab",cab,1.85,(-8.55,7.42,0),h.yellow(),axis="z",bevel=.065)
    for z in (-.94,.94):
        box("cab_window",(1.16,.60,.038),(-8.54,7.57,z),mat("harbour_glass","527486",.25,.36),.055)
    for side,label in [(-1,"l"),(1,"r")]:
        x= -8.94 if side < 0 else 4.14
        cyl("beacon_seat",.23,.11,(x,9.29,0),h.recess(),axis="y",verts=12)
        cyl("light_beacon_"+label,.166,.22,(x,9.44,0),h.red(),axis="y",verts=12,radius2=.13)


def winch():
    with kit.moving("trolley",(0,8.18,0),"translate",(1,0,0),[-3,3]):
        box("hoist_truck",(2.96,.63,1.76),(0,8.14,0),h.yellow(),.095)
        for x in (-1.22,1.22):
            for z in (-.86,.86):
                cyl("hoist_wheel",.34,.20,(x,8.39,z),h.recess(),axis="z",verts=12)
                cyl("wheel_hub",.17,.25,(x,8.39,z),h.edge(),axis="z",verts=8)
        h.stripes(2.58,.31,(0,8.13,.89),.55,h.recess())
        h.eye("light_sensor",0,8.16,.91,1,.093)
        with kit.moving("falls",(0,7.87,0),"scale",(0,1,0),note="Stretch Y from the fixed winch."):
            for x in (-1.14,1.14):
                for z in (-.50,.50):
                    rod("hoist_wire",(x,7.87,z),(x,HOOK_Y+.38,z),.045,h.edge())
        with kit.moving("spreader",(0,HOOK_Y,0),"translate",(0,1,0)):
            for z in (-.89,.89):
                box("lifting_rail",(5.96,.32,.30),(0,HOOK_Y+.18,z),h.yellow(),.047)
            for x in (-2.84,-1.14,1.14,2.84):
                box("spreader_tie",(.29,.27,2.11),(x,HOOK_Y+.19,0),h.iron(),.034)
                for z in (-.99,.99):
                    box("twistlock",(.28,.17,.22),(x,HOOK_Y-.025,z),h.recess(),.018)
            box("light_release",(3.40,.085,.055),(0,HOOK_Y+.20,1.06),h.red(),.017)


def build():
    crane()
    winch()
    kit.volume("release_warning","warn",(6.10,.3,2.44),(0,.15,0))
