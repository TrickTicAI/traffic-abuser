"""Dockside wrecking crane with a fixed lattice jib and a pivoting loaded chain."""
import math

import hazard_b as h
import kit
from kit import cyl, lathe, mat
from w1_hoisting import jib, link

EYE_YAW = 156
EYE_HEIGHT = 5.4
EYE_DISTANCE = 1.36
BALL_Y = -6.12
RADIUS = 1.44


def ballast():
    # The forged weight is faceted vertically as well as in plan. Two dark
    # collars, one warning belt and a bright wear surface describe its mass.
    iron = mat("forged_slate", "586674",.43,.57)
    ring_profile=[(-1.0,.19),(-.90,.45),(-.70,.71),(-.41,.92),
                  (-.15,.99),(.14,1),(.39,.92),(.67,.74),(.89,.44),(.97,.29)]
    sphere=lathe("forged_ball",[(hgt*RADIUS,r*RADIUS) for hgt,r in ring_profile],
                 (0,BALL_Y,0),iron,axis="y",verts=16)
    for p in sphere.data.polygons:
        p.use_smooth=False
    for y in (-.26,.26):
        cyl("belt_guard",1.464,.093,(0,BALL_Y+y,0),h.recess(),axis="y",verts=16,smooth=False)
    # Paint cut diagonally across each flat. The wrap-around warning stays
    # visible through the full swing, including when the side changes.
    yellow = h.yellow()
    vertices,faces=[],[]
    for i in range(16):
        a,b=math.tau*i/16,math.tau*(i+1)/16
        def point(t,y):
            return (1.465*((1-t)*math.cos(a)+t*math.cos(b)),BALL_Y+y,
                    1.465*((1-t)*math.sin(a)+t*math.sin(b)))
        for lo,hi,shear in [(0,.53,.32)]:
            start=len(vertices)
            vertices.extend((point(lo,-.205),point(hi,-.205),point(hi+shear,.205),point(lo+shear,.205)))
            faces.append((start,start+1,start+2,start+3))
    h.mesh("diagonal_enamel",vertices,faces,yellow)
    lathe("light_impact_ring",[(-.052,1.458),(.052,1.458)],(0,BALL_Y-.34,0),
          h.red(),axis="y",verts=16,caps=False)
    cyl("lifting_boss",.44,.24,(0,BALL_Y+1.39,0),h.iron(),axis="y",verts=12)
    link("forged_eye",(0,BALL_Y+1.64,0),.28,.29,.101,.10,h.yellow())


def build():
    jib()
    with kit.moving("swing",(0,0,0),"rotate",(0,0,1),[-55,55],"Swing the chain and ball together."):
        for i in range(10):
            link("load_chain",(0,-.24-i*.445,0),.152,.295,.060,
                 math.radians(22+90*(i%2)),h.edge() if i%3 else h.iron())
        ballast()
        kit.volume("ball_strike","throw",(2*RADIUS,2*RADIUS,2*RADIUS),(0,BALL_Y,0))
