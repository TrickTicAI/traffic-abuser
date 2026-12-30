"""Circular checkpoint with a cyan road beacon. The column extends 6 m, as
specified. The round pad uses parallel box slices because the hull format
supports rectangular walkable tops.

R1: walkable drum, projector, rim optic and full-height beam.
R2: segmented orange/steel skirt and alternating raised steel tread.
R3: tapered the beacon opacity to zero at its tip and separated the orange stripes.
R4: stamped ridge-profile treads, eight bolted rim clips and a wider review view.
R5: close the tread and skirt inlays; aim the new eye camera at the deck detail.
R6: allow a margin below the near skirt in the perspective close-up.
"""

import math

from kit import cyl, hull_box, mat, top, volume
from props import arc, fade, mesh, optical_material

RADIUS = 1.5
HEIGHT = 0.3
BEAM = 6
EYE_YAW = -25
EYE_HEIGHT = 1.86
EYE_TARGET = (0, 0.36, 0)
EYE_DISTANCE = 1.22


def build():
    iron = mat("pavement_iron", "363C44", 0.64, 0.40)
    steel = mat("rim_steel", "60686F", 0.42, 0.66)
    cyan = mat("cyan_neon", "23F2EF", 0.25, 0.16, 2.3)
    cyl("pad", RADIUS, HEIGHT, (0,HEIGHT/2,0), iron, axis="y", verts=40, bevel=0.033)
    arc("light_ring", 1.265, 1.325, 0, math.tau, 0.012, (0,HEIGHT,0),
        cyan, axis="y", steps=64)
    arc("rim", 1.335, 1.47, 0, math.tau, 0.012, (0,HEIGHT,0), steel, axis="y", steps=40)
    cyl("collimator", 0.22, 0.018, (0,HEIGHT,0), steel, axis="y", bevel=0.005)
    cyl("lens", 0.13, 0.018, (0,HEIGHT+0.006,0), cyan, axis="y", bevel=0.003)
    haze = optical_material("beacon_haze", "35F3EF", 1, 2)
    layers = [(0,0.115,0.46), (0.65,0.135,0.24), (2.5,0.23,0.085), (BEAM,0.32,0)]
    n_beam = 24
    verts = [(r*math.cos(math.tau*j/n_beam), HEIGHT+h, r*math.sin(math.tau*j/n_beam))
             for h,r,_ in layers for j in range(n_beam)]
    faces = [(i*n_beam+j, i*n_beam+(j+1)%n_beam, (i+1)*n_beam+(j+1)%n_beam, (i+1)*n_beam+j)
             for i in range(len(layers)-1) for j in range(n_beam)]
    fade(mesh("fx_beacon", verts, faces, haze), [alpha for _,_,alpha in layers for j in range(n_beam)])
    tread = mat("pressed_tread", "545C65", 0.59, 0.30)
    for row in range(-5, 6):
        for col in range(-5, 6):
            x, z = col*0.22, row*0.18
            if not 0.29 < math.hypot(x,z) < 1.16:
                continue
            angle = math.radians(40 if (row+col) % 2 else -40)
            c, d = math.cos(angle), math.sin(angle)
            # The stamped lozenges have a raised central ridge and fade into the deck.
            local = [(-0.092,0,0), (0,0,-0.026), (0.092,0,0), (0,0,0.026),
                     (-0.046,0.011,0), (0.046,0.011,0)]
            points = [(x+u*c-v*d, HEIGHT+h, z+u*d+v*c) for u,h,v in local]
            mesh("cleat", points, [(0,1,4),(1,5,4),(1,2,5),(2,3,5),(3,4,5),(3,0,4),(0,1,2,3)], tread)
    for k in range(8):
        a = math.tau*k/8
        arc("rim_clip", 1.235, 1.46, a-0.038, a+0.038, 0.013, (0,HEIGHT+0.008,0),
            iron, axis="y", steps=2, bevel=0.002)
        cyl("stud", 0.027, 0.012, (1.39*math.cos(a),HEIGHT+0.014,1.39*math.sin(a)),
            steel, axis="y", verts=6, bevel=0.002)
    orange = mat("signal_orange", "EB771B", 0.49, 0.28)
    for k in range(12):
        a = k*math.tau/12
        arc("skirt_panel", RADIUS-0.03, RADIUS, a+0.012, a+math.tau/12-0.012,
            0.245, (0,0.15,0), steel if k % 3 else iron, axis="y", steps=3, bevel=0.004)
        if k % 2 == 0:
            corners = [(a+0.10,0.032),(a+0.21,0.032),(a+0.31,0.268),(a+0.20,0.268)]
            stripe = [((RADIUS+0.018)*math.cos(t),y,(RADIUS+0.018)*math.sin(t)) for t,y in corners]
            stripe += [((RADIUS+0.001)*math.cos(t),y,(RADIUS+0.001)*math.sin(t)) for t,y in corners]
            mesh("skirt_diagonal", stripe, [(0,1,2,3),(4,5,6,7),(0,1,5,4),
                 (1,2,6,5),(2,3,7,6),(3,0,4,7)], orange)
    # Midpoint widths of narrow slices follow the round edge within 0.08 m.
    n = 16
    for i in range(n):
        a, b = math.pi*i/n, math.pi*(i+1)/n
        z0, z1 = -RADIUS*math.cos(a), -RADIUS*math.cos(b)
        width = RADIUS*math.sin((a+b)/2)
        hull_box(f"slice_{i}", (2*width,HEIGHT,z1-z0), (0,HEIGHT/2,(z0+z1)/2))
        # Keep the narrow polar caps in collision; label walkable strips
        # wide enough for the workshop's inset top samples.
        if z1-z0 >= 0.10:
            top(f"deck_{i}", -width,width,z0,z1,HEIGHT)
    volume("trigger", "trigger", (2*RADIUS,1.8,2*RADIUS), (0,HEIGHT+0.9,0))
