"""A leaning 2.4 × 1.4 m desert sign, centre 3 m up on a single stake.
The key shows two distant legs. The spec calls for one here.
Van-roof eye on the middle lane, approaching from 18 m.
R1 Leant the panel and stake together and sampled the rusted face.
R2 Exposed zinc in the leaning stake, and fitted the folded bead around the face.
R3 Separated sharp lip runs from the broad dust mottling and camera-framed the whole stake.
"""
import w2_signal as signal

PLAYER_EYE, PLAYER_LOOK = (-6.6, 4.82, 18),(1.65, 2.8, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 158,1.9,2.32


def build():
    signal.roadside_sign("blank_b")


def review_context():
    signal.witness(-6.6)
