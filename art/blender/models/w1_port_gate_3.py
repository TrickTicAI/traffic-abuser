"""Last Exit port gate at s 520. Lane 3 has a capped hanger. In lanes 1 and
2 the pictured vertical clubs become lane-wide sliding beams for gameplay.
R1: toll-family coping, precast piers, lit cabin and lifting cassettes.
R2: split the tapered bearing profile, darkened the blank sign, added the
guardrail, and pulled the amber haze in to reveal each tip.
R3: added cast web ribs, cabin counter and sash, and rear clearance lights.
R4: deepened the striped blades, brought the edge lenses out in front of their
sockets and fused the luminous border and sign face into the same circuit.
R5: faced the battered piers with armour and lit shoulder plates. Widened
the amber scatter at each tip after inspecting the 100 m night view.
R6: the lead asked for the reference's heavy foundations. Rebuilt both
piers with 3 m striped feet, broad concrete batter, yellow shoulders and
road-facing amber lamps. A red-orange, 0.9 m perimeter truss carries four
red corner beacons on two circuits. Three white soffit panels light the lanes.
"""
from w1_buildings import port_gate

PLAYER_VIEW = PLAYER_EYE = (0,4.82,30)
PLAYER_LOOK = (0,4.4,0)
EYE_YAW = 157
EYE_HEIGHT = 3.2
EYE_DISTANCE = 1.14


def build():
    port_gate()
