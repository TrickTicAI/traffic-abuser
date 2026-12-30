"""Four 10 m quarry lifts with 8 m treads, 120 m wide with haul roads.

From the quarry road, looking into the cut.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: Established four 10 m lifts. The sand-coloured ramp sides dominated the terraces.
R2: Separated the rock cut from the sandy driving surface and removed excessive bevels.
R3: Broke the blast edges, reset the slab sizes and added fallen shelves.
R4: Carried the clipped horizontal seams through the switchback embankments.
"""
import w2_works as works

PLAYER_EYE = (12, 4.82, 100)
PLAYER_LOOK = (0, 19, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 159, 62, 1.05


def build():
    works.quarry_bench()


def review_context():
    works.witness(0, 0, 38)
