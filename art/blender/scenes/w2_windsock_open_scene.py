"""A quarter turn from rest points the sleeve across the highway toward +x."""
import math
import bpy
from models import w2_windsock as model
import w2_burst as burst

PLAYER_EYE, PLAYER_LOOK = model.PLAYER_EYE, (0,5.0,0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 148, 2.7, 3.6
review_context = model.review_context


def build():
    root = burst.stage(model.build)
    burst.child(root,"sock").rotation_euler.z = -math.pi/2
    bpy.context.view_layer.update()
