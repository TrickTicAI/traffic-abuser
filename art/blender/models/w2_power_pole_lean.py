"""Damaged 12 m timber pole, 14° forward rake and a broken lower arm. Foot 4 m beyond the edge.
From the middle-lane van roof 18 m upstream.
R1: tapered cedar with mortised arms, steel braces and pin insulators.
R2: Splintered the short lower arm and removed its lost pin.
R3: Kept the surviving upper circuit level and gave the broken side exposed endgrain.
"""
import w2_desert as desert

PLAYER_EYE = (-10.6, 4.82, 18)
PLAYER_LOOK = (0.9, 6, 0)
EYE_DISTANCE = 5.8
EYE_HEIGHT = 3.4


def build():
    desert.pole(lean=True)


def review_context():
    desert.roadside_witness()
