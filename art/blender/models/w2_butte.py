"""Twin skyline rocks on one 160 m skirt, main tower 180 m tall.
Seen from a van roof over 1 km away.
R1: horizontal beds on cut-back plinths and talus skirts.
R2: Tapered the satellite to a chipped asymmetric needle and backed off the eye camera.
R3: Broadened the main tower and split a lower corner fin down to the talus.
R4: Darkened the skirt and middle beds to dusty violet and kept a subdued warm cap.
"""
import w2_desert as desert

PLAYER_EYE = (-120, 4.82, 1000)
PLAYER_LOOK = (0, 75, 0)
EYE_YAW = -43
EYE_DISTANCE = 2.30
EYE_HEIGHT = 49


def build():
    desert.butte()


def review_context():
    desert.horizon_witness(PLAYER_EYE)
