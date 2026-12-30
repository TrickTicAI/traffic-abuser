"""Median light on one bolt group.

R1: Fit reflected crooks and separately switched sodium lenses.
R2: Carry the heavier mast, swages, arc tubes and two-way halos across to the fork.
R3: Clamp the two crooks in an octagonal socket and carry the thermal ridges onto both heads.
R4: Carry both broad heads on a sleeved median mast with separate shafts, arcs and halos.
R5: Turn the crossed cards off axis and fade both shafts to their sides. Simplify the cooling fins.
R6: Wrap both lenses around their housings and spread each halo to 3.2 m across the approach.
R7: Lower the halo opacity and use flat ferrule cheeks on both forks to fit the triangle budget.
"""
import w1_lamps

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 153, 2.8, 1.63
PLAYER_EYE = (3.6, 4.82, 18)
PLAYER_LOOK = (0, 5.6, 0)


def build():
    w1_lamps.lamp(double=True)
