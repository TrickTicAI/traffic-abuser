"""600 m tile along z, 60 m tall and about 40 m deep. Matching end profiles.
Seen from a van roof 400 m across the gorge.
R1: horizontal beds on cut-back plinths and talus skirts.
R2: Kept lower beds level through changes in the skyline.
R3: Added six projecting cliff buttresses inside the repeating end profiles.
R4: Darkened the skirt and middle beds to dusty violet and kept a subdued warm cap.
"""
import w2_desert as desert

PLAYER_EYE = (400, 4.82, 140)
PLAYER_LOOK = (0, 28, -30)
EYE_YAW = -43


def build():
    desert.rim()


def review_context():
    desert.horizon_witness(PLAYER_EYE)
