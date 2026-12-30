"""Four rest spans at 40 m pitch. The 10 m paint pitch crosses all three joints."""
import w2_bridge as bridge

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -70, 57, .95
EYE_TARGET = (0,-13,-80)
PLAYER_EYE = (-3.6,4.82,-27)
PLAYER_LOOK = (0,0,-77)


def build():
    bridge.review_trestles(4)
