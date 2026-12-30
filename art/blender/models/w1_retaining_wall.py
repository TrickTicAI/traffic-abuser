"""Precast retaining wall for the filled approaches, meeting the fascia at y=-1.8.
R1 set three pilasters and a continuous head coping on the precast face.
R2 cast three courses across the pilasters and fitted sleeved weep holes on the exposed face.
R3 adjusted the first course to meet the foot, darkened the splash zone and carried lime trails down from the drains.
R4 widened the pilasters, darkened their drain trails and formed a pale coping lip.
The review adds a recessed 4 m amber reflector rhythm 0.90 m above the lower-road base.
"""
from w1_deck import retaining_wall

PLAYER_VIEW = (-6.85, 14.82, 18)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (114, 4.4, 1.25)


def build():
    retaining_wall()
