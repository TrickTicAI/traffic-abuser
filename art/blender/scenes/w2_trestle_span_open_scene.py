"""Three spans broadside. The middle root is 0.30 m down with both warning meshes visible."""
import w2_bridge as bridge

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -79, 47, .91
EYE_TARGET = (0,-13,-60)
# Standing on a van in the lowered span, looking at the opening split.
PLAYER_EYE = (-3.6,4.52,-50)
PLAYER_LOOK = (0,-.28,-58)


def build():
    bridge.review_trestles(3,sag=True)
