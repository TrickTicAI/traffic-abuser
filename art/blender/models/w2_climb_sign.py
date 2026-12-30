"""Terrace marker. Origin at the top fixing; frame hangs 2.5 m, with a
1.8 m amber up arrow and a separate lamp. Van-roof eye on the lower road,
3.18 m below T2's road fixing, 16 m before the kick line.
R1 hung a segmented arrow and a round pilot from a shield casting.
R2 Spaced individual lamp wells and dipped the separate pilot 23° toward T3.
R3 Pressed a lighter panel inside the shield and raised its crown behind the top diode.
R4 indexed each lamp rim on vertical extrema so the exported arrow measures exactly 1.8 m.
"""
import w2_signal as signal

PLAYER_EYE, PLAYER_LOOK = (4.2,-3.18,16),(0,-1.3,0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 156,.88,2.7


def build():
    signal.climb_sign()


def review_context():
    import kit
    kit.box("terrace_lip",(2.5,.72,1.32),(-.68,.36,0),signal.concrete(),.035)
    kit.box("lower_road",(13.2,.1,20),(7,-8.05,1),signal.stain(),0)
    kit.box("lower_van",(2.5,3.2,5.1),(4.2,-6.4,-2.8),signal.faded(),.04)
