"""4-lane deck underside. The picture omits the substructure. This is a plain modern
concrete twin box-girder viaduct in the fleet's chunky style.
R1 set the flange and haunched boxes below the asphalt and fitted cross ribs, a drain and clearance lenses.
R2 deepened the diaphragms between the boxes, thickened the hung drain and edged the flange with a drip nosing.
R3 cast shallow stiffener shoes against the webs and returned the amber clearance lenses under the fascia.
R4 raised the drain and its collars against the overhang to keep all three saddles within the flange hull tolerance.
"""
from w1_deck import span

PLAYER_VIEW = (0, 6.62, 30)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (124, -4.2, 1.18)


def build():
    span(4)
