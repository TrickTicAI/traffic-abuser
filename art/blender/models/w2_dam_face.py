"""Arch dam, 200 m on the crown, 90 m tall, top y −6; four spillways and one gallery.

At 400 m the player approaches on the canyon road.
The key picture supplies the materials. The scenery spec supplies the structure.
R1: Opened the four incised gates. The first ribbons and gallery disappeared into an even wall.
R2: Added chute cheeks, gallery doors and construction joints.
R3: Aligned the streaks to the battered skin and varied the castings.
R4: Fanned the outlet foam and broke up the rigid stain rhythm.
R5: broke the four round foam pads into narrower downstream tongues. Each gate switches independently.
"""
import w2_works as works

PLAYER_EYE = (380, 40, 120)
PLAYER_LOOK = (0, -43, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 79, 105, 1.05


def build():
    works.dam_face()


def review_context():
    works.box("review_crest_seat",(9,6,16),(0,-3,1),"concrete_old",.09)
    works.witness(0, 0, 1)
