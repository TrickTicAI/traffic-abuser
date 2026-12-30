"""Dry Run curve board, 2.4 × 0.8 m, centre 2.2 m up, yawed 20° to
the road. Three bleached chevrons point left and emit at 0.15.
Van-roof eye on the middle lane, approaching from 18 m.
R1 Fitted the three reflectors on both sides of a rolled steel marker.
R2 Fitted channel faces, socket collars and a bare zinc bead to the rusty surround.
R3 Gave the upper film edge a faded band and secured the panel ends with visible fasteners.
"""
import w2_signal as signal

PLAYER_EYE, PLAYER_LOOK = (-6.6, 4.82, 18),(1.32, 1.9, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 152,2.0,1.8


def build():
    signal.roadside_sign("chevron")


def review_context():
    signal.witness(-6.6)
