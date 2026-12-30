"""Minted freight token. The target face is repeated on the back for the spin.
The ring is set 0.9 m below the centre for placement on a roof.

R1: die-struck disc, raised rim and two luminous chevrons.
R2: brighter recessed gold field and fourteen separate milled edge pads.
R3: four countersunk pins per face; deeper amber relief for a less flat arrow.
R4: dark bronze pin seats, alternate lit edge inlays and warm orange projection.
R5: polish the gold die and lifting rim, illuminate the arrow, and feather the orange roof ring.
R6: chase a sloped inner and outer lip into the rim; deepen the arrow relief,
break up the milled gold with hot inserts, and take the white reflection off the projector.
R7: shallow-dish the die field, lift the socket rims clear of the new lip, and
square off the ends of the edge lamps. The projected halo is baked into geometry.
"""

import math

from kit import cyl, lathe, mat, volume
from props import arc, mesh, plate, sodium_projection

RADIUS = 0.35
EYE_HEIGHT = 1.02
EYE_DISTANCE = 2.65
EYE_YAW = 32


def struck_field(side, material):
    # Radial die relief: one continuous shallow dish under each raised arrow.
    profile = [(0.13,0.056), (0.246,0.060), (0.283,0.066)]
    points = [(0,0,side*0.055)]
    faces = []
    sides = 24
    for ring, (radius, z) in enumerate(profile):
        for i in range(sides):
            angle = math.tau*i/sides
            points.append((radius*math.cos(angle), radius*math.sin(angle), side*z))
            a = 1 + ring*sides + i
            b = 1 + ring*sides + (i+1)%sides
            faces.append((0,a,b) if not ring else (a-sides,b-sides,b,a))
    return mesh("field", points, faces, material)


def build():
    gold = mat("struck_gold", "FFBC30", 0.21, 0.84, 0.27)
    field = mat("gold_field", "FFB82E", 0.23, 0.81, 0.33)
    lip = mat("minted_edge", "FFCE60", 0.18, 0.86, 0.36)
    glow = mat("amber_phosphor", "FFBE42", 0.20, 0.60, 1.18)
    cyl("blank", RADIUS, 0.105, (0, 0, 0), gold, axis="z", verts=32, bevel=0.012)
    socket = mat("bronze_socket", "513014", 0.43, 0.50)
    edge = mat("gold_edge_inlay", "FFAB29", 0.19, 0.67, 0.66)
    amber = mat("amber_relief", "BD5A13", 0.23, 0.78, 0.08)
    for k in range(14):
        a = math.tau*k/14
        arc("scalloped_edge", RADIUS-0.009, RADIUS+0.009, a+0.035, a+0.39,
            0.085, (0,0,0), edge if k % 2 else lip, steps=2)
        if k % 2:
            arc("lit_edge_pad", RADIUS+0.008, RADIUS+0.011, a+0.087, a+0.338,
                0.061, (0,0,0), glow, steps=1)
    for side in (-1, 1):
        struck_field(side, field)
        rim = [(0.054,0.343), (0.070,0.335), (0.079,0.320),
               (0.076,0.293), (0.059,0.278)]
        lathe("struck_rim", [(side*z,r) for z,r in rim], (0,0,0), lip,
              axis="z", verts=32, caps=False)
        for k in range(4):
            a = math.pi*k/2
            x, y = 0.31*math.cos(a), 0.31*math.sin(a)
            cyl("countersink", 0.021, 0.004, (x,y,side*0.079), socket,
                axis="z", verts=8, bevel=0)
            cyl("rim_pin", 0.013, 0.005, (x,y,side*0.080), gold,
                axis="z", verts=6, bevel=0)
        # Right-pointing in both face views.
        arrow = [(side*x,y) for x,y in [(-0.145,0.143),(-0.026,0.143),(0.129,0),
                                         (-0.026,-0.143),(-0.145,-0.143),(0.008,0)]]
        plate("chevron_seat", [(x*1.10,y*1.10) for x,y in arrow], 0.022, side*0.071, amber, 0.005)
        plate("chevron", arrow, 0.026, side*0.088, glow, 0.007)
    sodium_projection(0.28, -0.9)
    volume("pickup", "pickup", (2*RADIUS, 2*RADIUS, 2*RADIUS), (0,0,0))
