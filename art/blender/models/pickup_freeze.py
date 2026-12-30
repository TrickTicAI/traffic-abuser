"""Freeze cell. Long splintered ice is captured in an open six-sided frame.
The painted vapour in the picture becomes lightweight geometry around its edges.

R1: upright captured shard with cut faces, four locks and frost strips.
R2: replace strips with five feathered vapour curls; add internal ice facets and solid lock bodies.
R3: split crystals emerge from both sides of the main shard; deeper mist around the frame.
R4: broken rime on four frame edges, transverse light windows and small counterface lock screws.
"""

import math

from kit import cyl, mat, volume
from props import chamfered, circuit, fade, frame, gem, mesh, optical_material, plate, projector

HEIGHT = 1.0
EYE_HEIGHT = 0.76
EYE_DISTANCE = 2.40


def build():
    iron = mat("cryo_steel","414854",0.43,0.55)
    alloy = mat("satin_alloy","83939F",0.43,0.57)
    signal = mat("cold_lamp","70DBFF",0.24,0.08,1.3)
    ice = [mat("ice_blue","60BFFE",0.18,0.19,0.36),
           mat("ice_depth","3688B9",0.23,0.25,0.44),
           mat("ice_flash","B4DAFF",0.19,0.19,0.39),
           mat("ice_aqua","83E5FF",0.20,0.17,0.68)]
    rings = []
    for w,y,zr,twist,shift in [(0.029,-0.355,0.02,0.09,-0.027),
                                (0.20,-0.196,0.105,0.18,-0.003),
                                (0.207,-0.01,0.123,-0.17,-0.012),
                                (0.211,0.16,0.122,0,0.01),
                                (0.06,0.315,0.048,0.19,0.031)]:
        rings.append([(w*math.cos(a)+shift,y+0.024*math.sin(a*2),zr*math.sin(a))
                      for i in range(7) for a in [math.tau*i/7+twist]])
    core = gem("ice",rings,ice)
    # Short oblique splinters grow against the long axis of the parent crystal.
    splinters = []
    for sign in (-1,1):
        for x,y,lean in ((-0.13,-0.10,-0.035),(0.118,0.015,0.042)):
            cuts = []
            for dy,r,drift in ((-0.13,0.008,0),(0.08,0.049,0.65),(0.152,0.006,1)):
                cuts.append([(x+drift*lean+r*math.cos(j*math.tau/5),
                              y+dy,sign*(0.087+0.035*drift+r*math.sin(j*math.tau/5)))
                             for j in range(5)])
            splinters.append(gem("cleavage",cuts,[ice[0],ice[2],ice[3]]))
    outer = [(0,0.452),(0.286,0.258),(0.293,-0.237),(0,-0.45),(-0.293,-0.237),(-0.286,0.258)]
    inner = [(x*0.81,y*0.81) for x,y in outer]
    frame("cage",outer,inner,0.141,0,iron,0.011)
    for sign in (-1,1):
        plate("end_bus",chamfered(0,sign*0.395,0.186,0.18,0.035),0.162,0,iron,0)
        plate("side_bus",chamfered(sign*0.272,0,0.099,0.10,0.018),0.166,0,iron,0)
        for z in (-0.077,0.077):
            plate("end_lock",chamfered(0,sign*0.401,0.199,0.198,0.038),0.057,z,alloy,0.008)
            plate("side_lock",chamfered(sign*0.272,0,0.112,0.113,0.023),0.057,z,alloy,0.006)
    lenses = [core,*splinters]
    for sign in (-1,1):
        for z in (-0.11,0.11):
            lenses.append(plate("pilot",chamfered(0,sign*0.403,0.022,0.081,0.009),0.009,z,signal,0))
            lenses.append(plate("side_pilot",chamfered(sign*0.274,0,0.06,0.021,0.007),
                                0.009,z,signal))
            for x in (-0.060,0.060):
                cyl("lock_screw",0.012,0.006,(x,sign*0.443,z),iron,axis="z",verts=6,bevel=0)
    # Pale broken deposits on the left and lower rails catch the light at night.
    rime = mat("rime_deposit","CCE3EC",0.81,0.04,0.13)
    for z in (-0.072,0.072):
        for i in (0,2,3,5):
            x0,y0 = outer[i]
            x1,y1 = outer[(i+1)%6]
            dx,dy = x1-x0,y1-y0
            points = [(x0+dx*t-x0*w,y0+dy*t-y0*w)
                      for t,w in [(0.22,0.010),(0.81,0.010),(0.69,0.040),
                                  (0.52,0.022),(0.34,0.053)]]
            plate("frost_on_lip",points,0.004,z,rime)
    circuit("light_core",lenses)
    mist = optical_material("frost_vapour","CCEFFF",1,0.75)
    pts, faces, alphas = [], [], []
    for strand in range(5):
        start = strand*1.32-0.64
        sweep = 1.3+0.26*(strand%3)
        for j in range(21):
            t = j/20
            a = start+sweep*t
            s, c = math.sin(a), math.cos(a)
            ripple = 0.026*math.sin(11*t+strand)+0.012*math.sin(20*t)
            width = (0.018+0.043*math.sin(math.pi*t)**2)
            x, y = (0.318+ripple)*c,(0.452+ripple)*s
            z = 0.145*math.sin(2*a+strand)+0.035*math.cos(9*t)
            for offset, strength in ((-1,0),(0,0.31),(1,0)):
                pts.append((x+offset*width*c,y+offset*width*s,z))
                alphas.append(strength*math.sin(math.pi*t)**1.5)
            n = len(pts)-3
            if j:
                faces += [(n-3,n-2,n+1,n),(n-2,n-1,n+2,n+1)]
    fade(mesh("fx_frost",pts,faces,mist),alphas)
    projector(0.284,-0.652,signal)
    volume("pickup","pickup",(0.72,HEIGHT,0.72),(0,0,0))
