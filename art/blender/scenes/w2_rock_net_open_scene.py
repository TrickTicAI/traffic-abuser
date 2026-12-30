"""Rockfall after release. The empty gate is at its 80 degree stop."""
import w2_rock as rock

PLAYER_EYE = (-20, -27.18, 12)
PLAYER_LOOK = (-2, -.6, 0)
EYE_TARGET = (-1.7, 0, 0)
EYE_YAW = -136
EYE_HEIGHT = 3.7
EYE_DISTANCE = 1.78


def build():
    rock.rock_net(open_angle=80)


def review_context():
    rock.net_context()
