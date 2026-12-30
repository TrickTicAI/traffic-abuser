"""Timber line pole, 12 m tall, raked 6° outboard. Three pins over a second arm. Foot 4 m beyond the edge.
From the middle-lane van roof 18 m upstream.
R1: tapered cedar with mortised arms, steel braces and pin insulators.
R2: Offset the centre pin clear of the shaft and bound the weathered cedar.
R3: Added iron strap ends and double-skirt pottery with a visible wire seat.
"""
import w2_desert as desert

PLAYER_EYE = (-10.6, 4.82, 18)
PLAYER_LOOK = (0.9, 6, 0)
EYE_DISTANCE = 5.8
EYE_HEIGHT = 3.4


def build():
    desert.pole()


def review_context():
    desert.roadside_witness()
