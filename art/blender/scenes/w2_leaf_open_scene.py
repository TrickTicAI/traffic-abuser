"""The runner stands on the pier just behind the hinge as the leaf reaches 30°."""
import kit
import w2_dam as dam

PLAYER_EYE, PLAYER_LOOK = (-1.58,1.62,4.2), (0,4.4,-8.5)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 118, 7.8, 1.32


def build():
    dam.place_review("w2_leaf",0,0,0,angle=30)
    kit.no_collision("Posed review of the exported leaf, about its root x-axis.")


def review_context():
    dam.place_review("w2_pier",0,0,60,hidden=("light_go_l","light_go_r"))
    dam.van(2,11)
