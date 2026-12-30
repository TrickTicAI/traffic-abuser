"""The middle crest block sags by 0.30 m, revealing a lip at each vertical joint."""
import w2_dam as dam

PLAYER_EYE, PLAYER_LOOK = (13.8,3.25,43.5), (2.8,-.1,34.8)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 83, 27, .26
EYE_TARGET = (0,-1,31)


def build():
    dam.dam_scene(sagging=True)
