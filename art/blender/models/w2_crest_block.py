"""20 x 9 m of road, 11 m of dam face, 6 m deep and a 0.9 x 0.5 m parapet.
At its upstream origin the entire block drops 0.3 m, then falls. The overtaking
runner sees the fracture and dust a second before the drop. Camera on a van.
R1 staggered the ashlar courses, added a drip cornice and traced the fault.
R2 pulled the dust inside the joints and used two 4 m dashes on a 10 m pitch
as agreed with the level lead. Broader streaks replace triangular drips.
R3 cut scuppers, chipped the painted lines and banked silt against the kerbs.
R4 widened the four dust cards toward the runner and sharpened the corbels.
"""
import w2_dam as dam

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 129, 12, 1.06
PLAYER_EYE, PLAYER_LOOK = (-1.8,4.82,2.5), (.35,0,-9)
build = dam.crest_block


def review_context():
    dam.approach(2.1,8)
