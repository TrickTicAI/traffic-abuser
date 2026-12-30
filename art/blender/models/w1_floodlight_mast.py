"""Eight-head quay high-mast light, 30 m nominal carriage height.
R1: tapered socket, eight yokes on a ring carriage, halo and low-opacity cone.
R2: wrapped the diagonal bands around the entire tapered socket and moved
the red optic above the glare on the ring carriage.
R3: added bolted shoe gussets, underside locator lights and wider lenses.
R4: spread the carriage out over its radial knees and enlarged all eight
apertures. The cone meets the new perimeter and fades out towards the quay.
"""
from w1_buildings import floodlight_mast

PLAYER_VIEW = PLAYER_EYE = (0,4.82,150)
PLAYER_LOOK = (0,16,0)
EYE_YAW = -146
EYE_HEIGHT = 5.4
EYE_DISTANCE = 2.23


def build():
    floodlight_mast()
