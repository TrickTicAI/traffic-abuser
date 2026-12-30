"""Warren jib and hoisting hardware shared by the night-port crane hazards."""
import math
from mathutils import Vector

import hazard_b as h
import kit
from kit import box, cyl, mat, prism


def rod(name, a, b, radius, material, sides=8):
    start, end = kit.g(*a), kit.g(*b)
    p = (Vector(a)+Vector(b))*.5
    o = cyl(name,radius,(end-start).length,p,material,axis="y",verts=sides,bevel=0,smooth=False)
    o.rotation_euler = (end-start).to_track_quat("Z","Y").to_euler()


def link(name, center, half_width, half_height, gauge, heading, material):
    """Forged oval of round stock, seen edge-on only every other link."""
    points, faces = [], []
    segments, tube = 16, 6
    cx,cy,cz = center
    for i in range(segments):
        t=math.tau*i/segments
        # Ellipse normal, normalized before setting the stock's radius.
        u,v=math.cos(t)/half_width,math.sin(t)/half_height
        norm=math.hypot(u,v)
        for j in range(tube):
            a = math.tau*j/tube
            w = half_width*math.cos(t) + gauge*math.cos(a)*u/norm
            height = half_height*math.sin(t) + gauge*math.cos(a)*v/norm
            depth = gauge*math.sin(a)
            points.append((cx+w*math.cos(heading)-depth*math.sin(heading),cy+height,
                           cz+w*math.sin(heading)+depth*math.cos(heading)))
    for i in range(segments):
        for j in range(tube):
            k,l=(i+1)%segments,(j+1)%tube
            faces.append((i*tube+j,k*tube+j,k*tube+l,i*tube+l))
    h.mesh(name,points,faces,material)


def jib():
    """Rigid roadside crane. The trunnion at the jib head is at (0,0,0)."""
    x=-7.10
    base_y=-9.0
    foot=[(-1.46,0),(1.50,0),(1.34,.55),(.91,.91),(-1.06,.91),(-1.43,.54)]
    prism("crane_foot",foot,2.75,(x,base_y,0),h.iron(),axis="z",bevel=.07)
    for z in (-1,1):
        h.stripes(2.51,.41,(x,base_y+.29,z*1.387),.65)
    box("slew_body",(1.76,1.06,1.92),(x,base_y+1.16,0),h.yellow(),.13)
    for z in (-.60,.60):
        rod("mast_chord",(x-.57,base_y+1.65,z),(x-.44,-1.65,z),.14,h.iron())
        rod("mast_chord",(x+.57,base_y+1.65,z),(x+.44,-1.65,z),.14,h.iron())
        for i in range(4):
            y=base_y+1.68+i*1.4
            sign=(-1)**i
            rod("mast_lace",(x-sign*.5,y,z),(x+sign*.5,y+1.4,z),.071,h.yellow())
    box("slew_crown",(1.72,.56,1.91),(x,-1.80,0),h.iron(),.10)
    for z in (-.61,.61):
        # Two inclined sides taper towards the tip.
        def chord(i, upper):
            t=i/6
            return (x+(0-x)*t,-2.0+2.05*t + ((1.16-.82*t) if upper else 0),
                    z*(1-.52*t))
        for upper in (False,True):
            rod("jib_chord",chord(0,upper),chord(6,upper),.137,h.yellow(),sides=8)
        for i in range(6):
            rod("jib_diagonal",chord(i,i%2==0),chord(i+1,i%2!=0),.094,h.iron())
            pt=chord(i,True)
            rod("jib_spacer",pt,(pt[0],pt[1],-pt[2]),.069,h.iron())
    cyl("nose_sheave",.42,.75,(0,.06,0),h.recess(),axis="z",verts=12)
    for z in (-.42,.42):
        cyl("cheek_plate",.34,.11,(0,.06,z),h.yellow(),axis="z",verts=10)
        cyl("trunnion",.13,.14,(0,.06,z*1.13),h.edge(),axis="z",verts=8)
    cyl("lamp_socket",.25,.15,(x,-.49,0),h.recess(),axis="y",verts=12)
    cyl("light_boom",.19,.27,(x,-.30,0),mat("crane_rotator","FF831E",.36,0,3.4),
        axis="y",verts=12,radius2=.145)
