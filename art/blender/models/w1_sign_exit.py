"""Gore marker with a blank green field and a diagonal arrow.

R1: Build the one-post marker, reflective arrow and paired warning lamps.
R2: Add cross channels behind the enamel plate and a breakaway socket at the foot.
R3: Give the cross channels their own collision, deepen the green enamel and fit stepped flasher lenses.
R4: Widen the post and give both 0.40 m flashers a deep visor above the existing face.
R5: Separate the two slip flanges and narrow the bright centre of each flasher.
R6: Fit the shear pins at the foot and recover an orange rim around the brighter lens cores.
"""
import w1_lamps

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 155, 1.75, 3.75
# Offset from the sheet renderer’s model bounds to the van-roof eye.
PLAYER_VIEW = (0, 4.82, 17.96)


def build():
    w1_lamps.exit_sign()
