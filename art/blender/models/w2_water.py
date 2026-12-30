"""Still pale blue-violet reflective surface, 400 × 400 m, origin at the centre.

From the crest 9.6 m above the sheet, looking across the reservoir.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: The first mirror caught two hard studio lamps.
R2: Roughened the water, removed the metallic response and widened the wind flecks.
R3: Reduced the flecks and turned every triangle upward for Godot.
R4: Shifted the base toward violet and retained a soft sun reflection at grazing angles.
"""
import w2_works as works

PLAYER_EYE = (195, 9.6, 95)
PLAYER_LOOK = (75, 0, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -30, 170, 1.08


def build():
    works.water()


def review_context():
    works.witness(198, 4, 96)
