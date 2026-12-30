"""Water tank 6 m across, top at 16 m; steel tower and rust streaks.

Looking up from a van on the adjacent road.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: Built a sectional cistern on cross-tied trestles. The high eye view cropped the lid.
R2: Added folded panel faces and the draw-off riser, and widened the view.
R3: Added oxide fans and a service ladder on the yard side.
R4: Set the rungs inside the 6 m breadth and fitted a handwheel to the riser.
"""
import w2_works as works

PLAYER_EYE = (13, 4.82, 24)
PLAYER_LOOK = (0, 8, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 145, 13, 4.2


def build():
    works.tank()


def review_context():
    works.witness(9, 0, -3)
