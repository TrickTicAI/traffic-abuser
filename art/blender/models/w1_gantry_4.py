"""Four-lane sign bridge. The matrix and signal heads are additions to the key picture.

R1: Widen the portal and place four separate lane heads.
R2: Open the truss bays and square off repeated small rail joints to bring it inside budget.
R3: Lift and enlarge the signs with the three-lane version, and bolt the two wide-span saddles.
R4: Export the bolted saddles with the solid steelwork so they share its collision checks.
R5: Widen the green and blue guides and hang four square signal heads below the deep steel span.
R6: Raise the chords behind the coloured fields and extend each yoke down to the same clearance.
R7: Shorten the outer truss bays so both X braces remain visible around the wider sign fields.
R8: Fit the full-size diagonal arrows and use flat lit faces, leaving room for the rounded panel rims.
"""
import w1_lamps

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 152, 3.3, 1.23
# Offset from the sheet renderer’s model bounds to the van-roof eye.
PLAYER_EYE = (0, 4.82, 30)


def build():
    w1_lamps.gantry(4)


def review_context():
    w1_lamps.show_review_states()
