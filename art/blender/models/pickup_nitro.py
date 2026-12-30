"""Nitro flask. A reversible flame badge replaces the recessed illustration so
the power-up is legible from either direction. The ring sits below the flask.

R1: twelve-sided flask, open handle, lit neck and relief badge.
R2: curling two-tone flame in a red-enamel window, a warmer shell and lower projection.
R3: bolted retaining claws and inset side sight gauges for a light in profile.
R4: handle pins and a metal collar around the exposed valve; orange projector.
"""

from kit import box, cyl, lathe, mat, volume
from props import chamfered, circuit, plate, projector

HEIGHT = 0.90
RADIUS = 0.254
EYE_HEIGHT = 0.74
EYE_DISTANCE = 2.85


def build():
    shell = mat("enamel_vermilion", "F56625", 0.44, 0.22)
    iron = mat("gunmetal", "3F444A", 0.47, 0.61)
    steel = mat("brushed_steel", "818489", 0.37, 0.65)
    recess = mat("blackened_steel", "2D2524", 0.58, 0.37)
    hot = mat("afterburner", "FFA01F", 0.3, 0.09, 1.8)
    vessel = [(-HEIGHT/2,0.14),(-0.40,0.21),(-0.34,RADIUS), (0.12,RADIUS),
              (0.19,0.21),(0.23,0.13),(0.25,0.105)]
    o = lathe("tank",vessel,(0,0,0),shell,axis="y",verts=12)
    for face in o.data.polygons:
        face.use_smooth = False
    for y,r in ((-0.37,0.227),(-0.30,0.255),(0.116,0.255),(0.235,0.14)):
        cyl("seal_band",r,0.038,(0,y,0),iron,axis="y",verts=12,bevel=0,smooth=False)
    for side in (-1,1):
        for zsign in (-1,1):
            box("vertical_guard",(0.061,0.47,0.076),(side*0.205,-0.083,zsign*0.148),
                iron,0.015)
            for y in (-0.295,0.115):
                x = side*0.204
                clip = chamfered(x,y,0.094,0.101,0.018)
                plate("retaining_claw",clip,0.064,zsign*0.162,steel,0)
                cyl("rivet",0.017,0.007,(x,y,zsign*0.196),recess,axis="z",verts=6,bevel=0)
    # Two interleaved curling silhouettes in the deep-red firebox.
    flame = [(-0.113,-0.22),(-0.135,-0.17),(-0.133,-0.12),(-0.111,-0.075),
             (-0.066,-0.033),(-0.04,0.026),(-0.04,-0.039),(-0.069,-0.113),
             (-0.047,-0.148),(-0.034,-0.111),(0.004,-0.052),(0.034,0.004),
             (0.042,0.067),(0.072,0.014),(0.066,-0.044),(0.044,-0.091),
             (0.062,-0.144),(0.080,-0.108),(0.105,-0.083),(0.115,-0.045),
             (0.136,-0.112),(0.129,-0.171),(0.096,-0.22)]
    core = [(-0.085,-0.215),(-0.084,-0.174),(-0.053,-0.13),(-0.054,-0.174),
            (-0.032,-0.19),(-0.006,-0.13),(0.027,-0.087),(0.031,-0.045),
            (0.047,-0.093),(0.031,-0.143),(0.032,-0.182),(0.067,-0.158),
            (0.087,-0.128),(0.082,-0.181),(0.061,-0.215)]
    cherry = mat("burner_enamel", "902B15", 0.4, 0.25)
    amber = mat("plasma_envelope", "FF5A08", 0.38, 0.1, 1.3)
    lenses = []
    for s in (-1,1):
        plate("fire_window",chamfered(0,-0.086,0.302,0.36,0.031),0.028,s*0.248,cherry,0.005)
        lenses.append(plate("flame",flame,0.012,s*0.265,amber,0))
        lenses.append(plate("flame_heart",core,0.006,s*0.274,hot,0))
    for side in (-1,1):
        box("sight_gauge", (0.031,0.257,0.087), (side*0.247,-0.089,0), recess,0.012)
        lenses.append(box("fuel_slit", (0.012,0.189,0.031), (side*0.266,-0.089,0), hot,0.004))
    lenses.append(cyl("plasma_neck",0.072,0.088,(0,0.295,0),hot,axis="y",verts=12,bevel=0))
    cyl("crown",0.101,0.041,(0,0.35,0),steel,axis="y",verts=12,bevel=0.004)
    cyl("valve_seat",0.102,0.028,(0,0.263,0),steel,axis="y",verts=12,bevel=0)
    for s in (-1,1):
        profile = [(s*x,y) for x,y in [(0.098,0.211),(0.185,0.255),(0.201,0.372),
                   (0.13,0.45),(0.098,0.41),(0.143,0.352),(0.13,0.282),(0.082,0.253)]]
        plate("handle_end",profile,0.115,0,iron,0.008)
    box("handle_bridge",(0.257,0.043,0.112),(0,HEIGHT/2-0.0215,0),iron,0.009)
    for side in (-1,1):
        cyl("handle_pin",0.026,0.123,(side*0.127,0.416,0),steel,axis="z",verts=8,bevel=0)
    circuit("light_core",lenses)
    projector(0.265,-0.63,mat("projection", "FF7919", emit=1.5))
    volume("pickup","pickup",(2*RADIUS,HEIGHT,2*RADIUS),(0,0,0))
