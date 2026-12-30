"""Single 40 m moving road with 13.2 m between its kerbs. The picture is shorter.
R1 formed the deck, Warren sides, underfloor beams and striped tip.
R2 exposed approach-facing chord lamps, added end posts, inlaid tip lenses
flush with the wearing course and widened the webs and reflective kerb bands.
R3 bolted the panel points, lowered the lamp saddles into their chord hulls
and turned the eye view to the striped tip.
R4 made the gussets flat cut plate and brought their rivets within 15 m.
"""
import w1_lift

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 32,7.1,1.02
PLAYER_VIEW = PLAYER_EYE = (0,4.82,30)
PLAYER_LOOK = (0,2,-17)


def build():
    w1_lift.leaf()
