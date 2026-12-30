"""Four-metre terminal, with its high joint at z=0 and a 0.3 m impact nose at +z.
R1 lofted the taper from the divider casting and added the striped impact shoe and amber lamp.
R2 linked the tapered crown to the median with paired orange insets and carried the crash-shoe bars around its sides.
R3 folded black chevrons across the yellow crown for the overhead approach and widened the marker lens.
"""
from w1_deck import barrier_end

PLAYER_VIEW = (-3.6, 4.82, 9)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (144, 1.4, 1.2)


def build():
    barrier_end()
