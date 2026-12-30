"""Barrier-side lamp on a bolt-down plinth.

R1: Block the single rising crook and flat sodium head from the freeway picture.
R2: Broaden the mast and cast foot, sleeve its swages, and separate an arc tube from its orange glass and haze.
R3: Lower the halo below the casting and finish the arm ferrule and thermal ridges.
R4: Widen the cast foot, taper the heavier mast and miter the crook under a two-metre lantern.
R5: Soften the shaft edges, turn the halo cards off axis and bring the eye camera closer to the cast base.
R6: Fold orange glass over both long edges, widen the halo to 3.2 m and hinge the access door.
R7: Reduce the saturated ring in the night row and split the crook collision at the two mitres.
"""
import w1_lamps

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 161, 2.4, 2.76
PLAYER_EYE = (-6.6, 4.82, 18)
PLAYER_LOOK = (-1.5, 5.6, 0)


def build():
    w1_lamps.lamp()
