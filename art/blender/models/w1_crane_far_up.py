"""Quayside skyline crane, jib elevated 65 degrees. The close-up construction
is my own. The mast and rail footprint follow the near ship-to-shore crane.

R1: simplify the matching structure and raise the jib and stays together.
R2: add the under-girder knee, hanging headblock and cab. The first distant
view reduced the lower half to an empty rectangle.
R3: give each obstruction lamp a radial fade for the small skyline view,
break up the pale house with its roof and dark vent, and park a raised
crane's suspended head clear of the V brace.
R4: strengthen the beacon cores and radial fades for the approved freeway
night skyline. Use a six-metre halo on the far quay.
R1–R4 used the approved references. This is the ship-to-shore silhouette
with its jib raised. No round used a provisional batch 3 picture.
"""
from w1_cranes import far, scale_boxes as review_context

PLAYER_VIEW = PLAYER_EYE = (65,4.82,660)
PLAYER_LOOK = (-12,33,0)
EYE_YAW = 159
EYE_HEIGHT = 4.82
EYE_DISTANCE = 1.65


def build():
    far(65)
