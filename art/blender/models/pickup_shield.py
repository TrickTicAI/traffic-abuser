"""Portable shield cell. The clear shell encloses a real double-ended hex-cut
gem and steel cage; both sides carry the same armour and luminous clasps.

R1: hex-cut teal stone, eight segment clamps, transparent spherical shell.
R2: rim-weighted shell opacity, four cyan clasp lights and contrasting facets.
R3: secondary crown facets and alternating steel lock pins; lighter field across the core.
R4: thin hex-cell traces follow the upper sphere, leaving the face of the stone clear.
"""

import math

from mathutils import Vector

from kit import box, cyl, lathe, mat, volume
from props import arc, circuit, fade, gem, mesh, optical_material, projector

RADIUS = 0.50
EYE_HEIGHT = 0.78
EYE_DISTANCE = 1.64


def build():
    iron = mat("protective_frame","454C51",0.50,0.47)
    steel = mat("armour_titanium","A6ADB0",0.38,0.60)
    light = mat("teal_signal","21EADE",0.3,0.12,1.35)
    facets = [mat("beryl_table","26DABF",0.21,0.22,0.64),
              mat("beryl_shadow","169E91",0.26,0.34,0.21),
              mat("beryl_flash","95FFDF",0.21,0.24,0.42)]
    rings = []
    for r,z,twist in [(0.122,-0.166,0.02),(0.147,-0.151,0.05),(0.262,-0.048,0),
                      (0.262,0.048,0),(0.147,0.151,-0.05),(0.122,0.166,-0.02)]:
        rings.append([(r*math.cos(a),1.05*r*math.sin(a),z)
                      for j in range(6) for a in [math.pi/2+j*math.tau/6+twist]])
    lenses = [gem("gem",rings,facets)]
    arc("frame",0.236,0.359,math.pi/8,math.pi/8+math.tau,0.13,(0,0,0),iron,steps=8,bevel=0.006)
    for j in range(8):
        angle = math.tau*j/8
        arc("field_clamp",0.285,0.39,angle-0.22,angle+0.22,0.164,(0,0,0),
            steel,steps=2,bevel=0.009)
        if j % 2:
            for side in (-1,1):
                x,y = 0.333*math.cos(angle), 0.333*math.sin(angle)
                cyl("lock_pin",0.021,0.013,(x,y,side*0.087),iron,axis="z",verts=8,bevel=0)
        else:
            for side in (-1,1):
                x,y = 0.337*math.cos(angle), 0.337*math.sin(angle)
                rot = (0,0,angle+math.pi/2)
                box("gasket",(0.106,0.044,0.014),(x,y,side*0.083),iron,0,rot)
                lenses.append(box("field_terminal",(0.077,0.02,0.01),(x,y,side*0.093),light,0.004,rot))
    circuit("light_core",lenses)
    globe = [(RADIUS*math.sin(a),max(0.002,RADIUS*math.cos(a)))
             for i in range(11) for a in [-math.pi/2+math.pi*i/10]]
    bubble = lathe("fx_bubble",globe,(0,0,0),optical_material("field_glass","5CF7F1",1,0.95),
          axis="y",verts=22)
    # The shell thickens toward the electrode belt in both approach views.
    fade(bubble,[0.009+0.155*(1-abs(v.co.y)/RADIUS)**3 for v in bubble.data.vertices])
    # Fine field cells around the upper shell, clear in front of the stone.
    traces, quads = [], []
    for side in (-1,1):
        for nx,ny in ((-0.64,0.59),(-0.43,0.77),(-0.19,0.84),(0.15,0.86),(0.40,0.76)):
            normal = Vector((nx,ny,side*math.sqrt(1-nx*nx-ny*ny)))
            tangent = normal.cross(Vector((0,1,0))).normalized()
            up = tangent.cross(normal)
            start = len(traces)
            for j in range(6):
                a = j*math.tau/6
                delta = tangent*math.cos(a)+up*math.sin(a)
                for r in (0.123,0.132):
                    traces.append(tuple((normal+delta*r).normalized()*(RADIUS+0.001)))
            for j in range(6):
                a, b = start+j*2, start+((j+1)%6)*2
                quads.append((a,a+1,b+1,b))
    trace = mesh("field_cells",traces,quads,optical_material("cell_traces","83F7EE",0.27,1.1))
    circuit("fx_bubble",[bubble,trace])
    projector(0.285,-0.65,light)
    volume("pickup","pickup",(2*RADIUS,)*3,(0,0,0))
