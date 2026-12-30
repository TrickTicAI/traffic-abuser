"""2-5, empty 5.1 x 2.5 x 2.2 m van shell, origin at the floor mounting face.
The roof and both end panels split down the middle. The 0.12 m floor stays
on the chassis while the sides swing outward 70 degrees at x = +/-1.25 m.
Seen from a van in the next lane approaching the bridge lip.
R1 formed the folded panels, orange cornice, paired door rods and stationary deck.
R2 stamped the roof, mounted the review shell on running gear and moved the scale van clear.
R3 cleared the roof trim and added interior uprights with matching half bows.
"""
import w2_burst as burst

PLAYER_EYE, PLAYER_LOOK = (3.6,3.82,9), (0,1.37,.6)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 138, 2.8, 1.38


def review_context():
    burst.shell_context(5.1)


def build():
    burst.shell()
