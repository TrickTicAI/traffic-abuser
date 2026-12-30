"""The yellow-banded lit nose post on the toll island.

R1 set the striped steel barrel and cap on a concrete island plinth.
R2 extended the lantern down into its frame and split the glass with guard ribs.
R3 made the wraps reflective and fitted the base bolts after the lower post
disappeared at night. R4 added warm-white diffuser facets between the ribs to
match the rectangular light on the toll-island nose.
"""
import w1_props

EYE_YAW = 145
EYE_HEIGHT = 1.03
EYE_DISTANCE = 5.2
PLAYER_VIEW = (3.6, 4.82, 10)
PLAYER_EYE = PLAYER_VIEW


def build():
    w1_props.bollard()
