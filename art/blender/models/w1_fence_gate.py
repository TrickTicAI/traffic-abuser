"""A twelve-metre port gate module with a six-metre leaf and receiving fence.

R1 set the gate on rollers, striped its leading edge and hung the brace
inside each half. The motor was hard to see behind the receiving fence.
R2 set the motor on the road side, fitted a service door and separate
flasher hull, and brought the fixed fence hardware into hull tolerance.
R3 put the braces in front of the bars, added ochre wheel guards and
vents, and gave the amber motor lamp a halo.
R4 moved the drive beside the receiving bay to clear the whole opening.
The inspection glass and spindle identify the fixed motor in the roof view.
As in the spec, the leaf has a 6 m stroke with all three moving hulls.
"""
from w1_fences import fence_gate

PLAYER_VIEW = PLAYER_EYE = (-6.6, 4.82, 18)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -60, 2.3, 1.03


def build():
    fence_gate()
