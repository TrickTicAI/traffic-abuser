"""Fixed clearance beam. Unlike the swing arm, this tiles laterally.

R1: Form the continuous rolled box and clipped diagonal bands on both lower lips.
R2: Break up the long upper web with bolted plates and larger warning lamps.
R3: Dish the faces of the flashers and give their central prisms a hotter amber value.
R4: Power the existing stripe circuit and increase the output of both amber lenses.
R5: Separate the hot centre from its annulus and tune the lip from clipped yellow to amber in the night view.
R6: Darken the annulus slightly around the hotter central prism so the pair stands apart from the stripes.
"""
import w1_lamps

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 148, 0, 1.22
# Offset from the sheet renderer’s model bounds to the van-roof eye.
PLAYER_VIEW = (0, 0.42, 13.94)


def build():
    w1_lamps.low_beam()
