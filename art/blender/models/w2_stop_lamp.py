"""Side signal, axis x = +0.5 m, 5 m high; two 0.5 m lenses face +z.
Seen from a van slowing for the stop line. The housing is shared with the pier.
R1 established the bell, two deep peaked sockets and a striped cast base.
R2 darkened the bezel, vented the back cover and framed the whole post.
R3 shortened the visor to 0.235 m projection and added the mast clamp.
R4 offset the bell on a hanger and put the review footing on a concrete shoulder.
"""
import w2_dam as dam

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 147, 3.2, 9.7
PLAYER_EYE, PLAYER_LOOK = (-3.1,4.82,7), (.5,3.2,0)


def build():
    dam.post(.5,0)


def review_context():
    dam.box("road", (8,.17,15), (-4,-.09,0), dam.mat("asphalt_old"))
    dam.box("shoulder", (1.1,.17,15), (.55,-.09,0), dam.mat("concrete_old"))
    dam.van(-5,-4)
