"""The guard rail's four-metre return. The joint is at z=0 and the nose at +4.

R1 curled the W-section back through 180 degrees. The short terminal
looked just like a cut length of rail from the truck roof.
R2 fitted a replaceable strike insert and gave the folded beam a silver
upper edge. The first insert's striping was hidden inside the bend.
R3 wrapped the hazard shoe around the outside of the nose, keeping the
same rolled profile and amber reflector as the straight rail.
R4 widened the slashes, recessed the folds under the shoe, and fastened
the feet. The outermost point of the return lands exactly 4 m from the joint.
"""
from w1_fences import guard_rail_end

PLAYER_VIEW = PLAYER_EYE = (-6.6, 4.82, 18)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -135, 1.22, 1.03


def build():
    guard_rail_end()
