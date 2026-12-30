"""Six alternating hollow moulded water-ballast shells with fork openings.
Absent from the approved pictures. Built as the real object, twice as bold in the roadblock family colours.

R1 set the six alternating shells over open forklift pockets.
R2 added rub ribs and paired knuckles to show how the modules fit together.
R3 formed the recesses and ribs in a single shell profile to preserve their
shade break within budget. R4 recessed the three marker lamps into the
moulded shoulders and brought the whole tile to the 0.90 m height.
R5 moved the three optics onto the crown, enlarged the dome profiles and
fitted individually switched halos to carry the 4 m rhythm along the shoulder.
"""
import w1_props

EYE_YAW = -75
EYE_HEIGHT = 2.2
EYE_DISTANCE = 1.1
PLAYER_VIEW = (-6.6, 4.82, 18)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.water_barrier()
