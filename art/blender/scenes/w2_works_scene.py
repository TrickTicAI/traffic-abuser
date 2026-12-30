"""Dam Run downstream approach and crest. The trailer travels toward −z with water to its left."""
import w2_works as works

PLAYER_EYE = (-1.8,5.62,72)
PLAYER_LOOK = (-4.4,-1,-25)
APPROACH = (280,40,107.7033)


def build():
    works.dam_setting()


def review_context():
    works.location_views(APPROACH,(0,-38,0),PLAYER_EYE,PLAYER_LOOK)
