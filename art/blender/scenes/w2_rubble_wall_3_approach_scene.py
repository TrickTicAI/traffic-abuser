"""Tipper's 300 m approach. Both cameras are on a 3.2 m van in lane 1.

The road's full length also sets the far clip beyond the wall. Only the
approach view uses this road. The individual model sheet shows its hull.
"""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from w2_rock_scene import Models, pavement, van
import kit
import w2_rock as rock

PLAYER_EYE = (-3.6, 4.82, 300)
PLAYER_LOOK = (-3.6, 4.5, 0)
# The assembly is 332 m long. Put the other camera at the near mouth.
EYE_TARGET = (-3.6, 4.6, 0)
EYE_YAW = 180
EYE_DISTANCE = 14/332
EYE_HEIGHT = 5.02


def build():
    Models().place("rubble_wall_3",(0,0,0))
    pavement(0,308,-24,3)
    van(-3.6,302)
    rock.review_sun()
    kit.no_collision("Distance and clearance views of the exported Tipper needle.")
    import bpy
    bpy.context.view_layer.update()
