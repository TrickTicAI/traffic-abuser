"""One 3.4 m breakaway gate. The level's lane width supersedes the concept.
R1 established the down-stop, rear balance cheek and two-sided blade studs.
R2 added foot stripes and a vented service hatch, cut the lens facet count
and fitted the spindle's hull.
R3 hooded the post signals, fixed down the casting and bolted the spindle.
R4 added the pinned breakaway clamp and a narrow upper reflective edge.
"""
import w1_lift

EYE_YAW = 151
EYE_HEIGHT = 1.65
EYE_DISTANCE = 1.25
PLAYER_VIEW = (3.6,4.82,14)
PLAYER_LOOK = (-.4,1,0)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_lift.boom()
