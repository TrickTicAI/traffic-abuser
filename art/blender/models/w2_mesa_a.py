"""Flat-topped mesa, about 500 × 300 m in plan and 140 m tall.
Seen from a van roof over 1 km away.
R1: horizontal beds on cut-back plinths and talus skirts.
R2: Added two headlands running out onto the talus.
R3: Broke the west end of the table into a projecting buttress and settled cap blocks.
R4: Darkened the skirt and middle beds to dusty violet and kept a subdued warm cap.
"""
import w2_desert as desert

PLAYER_EYE = (-350, 4.82, 1050)
PLAYER_LOOK = (0, 65, 0)
EYE_YAW = -43


def build():
    desert.mesa()


def review_context():
    desert.horizon_witness(PLAYER_EYE)
