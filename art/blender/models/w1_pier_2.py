"""2-lane hammerhead pier. The picture omits the supports. This is a plain modern
cast-concrete box-girder viaduct support in the fleet's chunky style.
R1 formed the splayed cap, long chamfered shaft and two red end lamps.
R2 formed the chamfered shaft in lifts, seated two laminated bearing pads on the cap and enlarged the red lenses.
R3 carried the cap-end lights onto the two approaches and edged the casting with a drip rail.
"""
from w1_deck import pier

PLAYER_VIEW = (0, 38.82, 30)
EYE_TARGET = (0,-3.6,0)
PLAYER_LOOK = (0,-4.5,0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (139, 26, 1.48)


def build():
    pier(2)
