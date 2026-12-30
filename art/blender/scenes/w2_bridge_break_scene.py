"""The key picture's two broken rims and the dislodged span from the passing road."""
import kit
import w2_bridge as bridge

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -69, 13, .96
EYE_TARGET = (0, -.2, -2)
PLAYER_EYE = (-28, 4.82, 12)
PLAYER_LOOK = (0, -.4, -1)


def build():
    # Fallen span rises toward +z by 25 degrees. Its high end wedges into the
    # near bank and the downhill end comes to rest below the opposite end.
    bridge.review_asset("w2_deck_break_3",y=5.9,z=10)
    bridge.review_asset("w2_deck_break_2",y=5.7,z=-12.4,yaw=180)
    bridge.review_asset("w2_slab_fallen",x=.40,y=-5.55,z=.65,yaw=-4)
    kit.box("approach_witness",(13.2,.35,8),(0,5.725,26),bridge.mat("asphalt_old"),.025)
    bridge.van(-3.6,5.9,25.8)
    kit.no_collision("Placement study for the broken-bridge reference.")
