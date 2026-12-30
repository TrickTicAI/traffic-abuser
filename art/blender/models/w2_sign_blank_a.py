"""The key's 5.0 × 2.6 m rounded panel on two posts, centre 5.5 m up and
2.5 m outboard, yawed 12° toward the road.
Van-roof eye on the middle lane, approaching from 18 m.
R1 Baked a field of scoured paint inside a rolled, oxidised edge.
R2 Closed the weathered steel skin and fitted bright metal channels to both posts.
R3 Thinned the mottling, picked out capillary rust runs, and simplified the paint mesh.
"""
import w2_signal as signal

PLAYER_EYE, PLAYER_LOOK = (-6.6, 4.82, 18),(2.5, 4.4, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 158,2.9,2.09


def build():
    signal.roadside_sign("blank_a")


def review_context():
    signal.witness(-6.6)
