"""The 4 m wall return runs toward +z at the joint, from x=0 to 4 m.
Incoming traffic sees a black and yellow apron within the lowest 3 m.

R1 precast return with a striped upstream foot.
R2 stepped the head of each lift back, with runoff below the cold joints.
R3 put exposed stud heads through the striped warning plate.
R4 seated the plate studs inside the 4 m end station.
"""
import w2_rock as rock

PLAYER_EYE = (-1.7, 4.82, 9.2)
PLAYER_LOOK = (1.65, 2.7, 3.7)
EYE_TARGET = (1.6, 6.5, 2.8)
EYE_YAW = -148
EYE_HEIGHT = 5
EYE_DISTANCE = 3.8


def build():
    rock.panel_end()


def review_context():
    rock.review_road(width=9, center=(-4.5, 0, 4), van=(-1.7, 12))
