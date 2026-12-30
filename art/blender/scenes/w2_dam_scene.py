"""Last three 20 m crest blocks, 60 m pier and hinged span. Eye at level d 740."""
import w2_dam as dam

PLAYER_EYE, PLAYER_LOOK = (-1.8,5.6,40), (.1,0,-7)
EYE_TARGET = (0,-2,-4)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 68, 48, 1.22


def build():
    dam.dam_scene()


def review_context():
    dam.roof_view_context()
