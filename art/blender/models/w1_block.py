"""A waist-high, steel-capped section of the roadblock casting.

Shared casting rounds for both loose blocks.
R1 scaled the roadblock's Jersey section, cap and two bolted strike plates.
R2 broke up the smooth toe with fork pockets and hung dogs from the cap.
R3 opened real mating keyways at the ends and gave the impact stripes a
reflective finish after the first 40 m night pass lost the yellow face.
R4 baked a rain-darkened wash into the sloping toe, using vertex colours.
"""
import w1_props

EYE_YAW = 156
EYE_HEIGHT = 1.38
EYE_DISTANCE = 1.22
PLAYER_VIEW = (1.5, 4.82, 10)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.block()
