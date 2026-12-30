"""Right shoulder termination. The level's shoulder and its 4.9 m crossing
height define the shorter end span. Two independent piers carry the outer
return and leave the 1.2 m shoulder open on its inner side.

R1 capped the two-metre roof strip and placed its two slim piers.
R2 folded the outer skirt and spread the column heads into cast capitals.
R3 pulled the substrate back from the fascia. The white return and the
green tube now read separately, including around both corners.
R4 finished the outer rear pier with a strapped rain leader and carried the
low-profile crossing tread through the shoulder.
R5 mitred the trim profiles and sized the crossing grooves to the narrow
shoulder. The tube turns the corner and the mesh ends exactly at x = +0.8 m.
R6 continued the two pale roof-edge strips through the return and feathered
the end of the green approach glow.
"""
import w1_toll

EYE_YAW = 140
EYE_HEIGHT = 3.0
EYE_DISTANCE = 1.18
PLAYER_VIEW = (-6.6, 4.82, 18)
PLAYER_EYE = PLAYER_VIEW
PLAYER_LOOK = (0, 3, 0)


def build():
    w1_toll.end()
