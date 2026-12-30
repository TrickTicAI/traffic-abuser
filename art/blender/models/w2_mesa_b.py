"""Stepped mesa, about 800 × 400 m in plan and 110 m tall.
Seen from a van roof over 1 km away.
R1: horizontal beds on cut-back plinths and talus skirts.
R2: Added short spurs to the two benches.
R3: Dropped individual cap edges to separate the shoulder from the high plateau.
R4: Darkened the skirt and middle beds to dusty violet and kept a subdued warm cap.
"""
import w2_desert as desert

PLAYER_EYE = (220, 4.82, 1180)
PLAYER_LOOK = (0, 46, 0)
EYE_YAW = -43


def build():
    desert.mesa(stepped=True)


def review_context():
    desert.horizon_witness(PLAYER_EYE)
