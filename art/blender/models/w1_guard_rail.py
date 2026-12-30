"""A galvanised twin-crown W-beam on two-metre supports.

R1 rolled the beam profile and set three amber inserts into its trough.
The dark ridges merged in the approaching player's view.
R2 picked out the upper folds in brighter zinc, widened the reflector
blades and added ochre bands at the post feet.
R3 folded each reflector towards both approaches and replaced the dark
rectangular stakes with flanged steel sections.
R4 bolted down the footplates and paired the carriage fasteners across
the two folds. The markers repeat at 4 m through each joint.
"""
from w1_fences import guard_rail

PLAYER_VIEW = PLAYER_EYE = (-6.6, 4.82, 18)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -60, 1.65, 1.03


def build():
    guard_rail()
