"""One 3.6 m canopy bay, with the game's 12 m depth, 4.9 m roof and 4.5 m
soffit. The concept's four taller, shallower bays become three here.

R1 divided the roof into trays and paired the lane lamps on both front edges.
R2 narrowed the coping after the roof ray hit 8 cm high. The folded apron
reduced the measured deviation to 7 mm.
R3 recessed the slab core so the white apron and front signal were visible.
The soffit liners and flush warm lenses now bottom at the 4.5 m clearance.
R4 added a brushed anti-slip strip below each row of inset roof signals and
lightened the zinc after looking along the panels at night.
R5 seated the crossing grooves evenly within each cassette.
R6 added flush 12 cm edge markings and a soft approach-side fascia halo.
Lighter zinc allows a runner to distinguish the seams at night.
"""
import w1_toll

EYE_YAW = 148
EYE_HEIGHT = -1.5
EYE_DISTANCE = 1.15
PLAYER_VIEW = (0, 4.82, 14)
PLAYER_EYE = PLAYER_VIEW
PLAYER_LOOK = (0, 4.68, 1)


def build():
    w1_toll.bay()
