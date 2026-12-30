"""Twin 7 m diameter cement silos, 20 m tall, on legs with loading spout.

From a quarry-road truck passing the loading apron.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: Built a pair with tapered discharge hoppers. The shells had little sense of scale.
R2: Added a maintenance ladder, wind braces and a deeper skirt.
R3: Kept one access ladder to the linked heads and added cement streaks.
R4: Raised the hoppers to clear the loading lane and adjusted the barrel seams.
"""
import w2_works as works

PLAYER_EYE = (23, 4.82, 62)
PLAYER_LOOK = (0, 10, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 155, 14, 1.95


def build():
    works.silo()


def review_context():
    works.witness(12, 0, 6)
