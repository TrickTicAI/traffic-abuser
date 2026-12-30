"""The four-lift quarry, crushing circuit and loading apron, viewed from the passing road."""
import w2_works as works

PLAYER_EYE = (-1,5.04,85)
PLAYER_LOOK = (0,13,5)


def build():
    works.quarry_setting()


def review_context():
    works.location_views((63,46,122),(0,13,0),PLAYER_EYE,PLAYER_LOOK,along_x=True)
