"""Three-lane sign bridge. The matrix and signal heads are additions to the key picture.

R1: Build the paired post/truss frame, walkable service deck and two enamel signs.
R2: Oppose the diagonals to expose cross bracing, fit knee plates and reduce the matrix brightness.
R3: Enlarge the lane glyphs, lift the matrix off their visors and fasten the saddle joints.
R4: Export the bolted saddles with the solid steelwork so they share its collision checks.
R5: Mount square single-state heads and larger guide panels on a two-metre X-truss over stepped plinths.
R6: Raise the truss behind the panels, widen the pale edge and mark both bases with chevrons.
R7: Fit a complete X in each exposed end bay and bolt the saddles to both legs.
R8: Round the panel corners and centre four full-width, single-face glyphs on each optical axis.
"""
import w1_lamps

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 152, 3.3, 1.23
# Offset from the sheet renderer’s model bounds to the van-roof eye.
PLAYER_EYE = (0, 4.82, 30)


def build():
    w1_lamps.gantry(3)


def review_context():
    w1_lamps.show_review_states()
