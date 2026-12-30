"""Port watch house. The shaft is 30 m and the reference's 38 m label yields
to the specified overall height of about 42 m.
R1: two-storey base, switchback service stair, eight glazed facets and radar.
R2: added lit stair landings and corbels, cut unneeded tread bevels, and
split the shaft at the reach ceiling.
R3: rotated the eye view onto the switchback, recessed its sconces,
lit the cab ceiling and raised the contrast of the scanner on both faces.
R4: opened the second service floor on the staircase side. Removed bevels
from small cast marks and rails to bring the export below 800 kB.
"""
from w1_buildings import control_tower

PLAYER_VIEW = PLAYER_EYE = (-32,4.82,146.55)
PLAYER_LOOK = (0,20,0)
EYE_YAW = -120
EYE_HEIGHT = 6.8
EYE_DISTANCE = 3.62


def build():
    control_tower()
