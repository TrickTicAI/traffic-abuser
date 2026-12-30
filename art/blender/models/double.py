"""24 m road train, ref-double. Twin 9.9 m boxes share a roof height of 4.0 m.
Trailer 1 turns at the fifth wheel. The converter dolly and trailer 2 turn at
the drawbar eye on trailer 1; the second yaw therefore follows the first.
A 1.2 m jump separates the roofs. Enclosed underslung lockers leave <1.8 m
beneath either body. Blank panel/no logos, as in the reference.
R1: Nested running trailers, double axles, steel-blue corrugations and orange coping.
R2: Formed one continuous fender per tandem and added paired rear doors with
cam handles, strap hinges and locking rods to both boxes.
R3: Marked roof ends and side sills, seamed the roof skins, and added the
drawbar service loop. The player view now frames the gap from one lane over.
R4: Exposed the corner lamps above the side rails; added extruded sills and
low striped tractor lockers, and turned the eye view toward the fleet nose.
"""

import math
import kit
import truck
from kit import box, cyl, mat, prism

FRONT, TAIL = -11.94, 11.94
START, GAP = -9.04, 1.2
LENGTH = (TAIL-START-GAP)/2
FIRST_END = START+LENGTH
SECOND = FIRST_END+GAP
W, BASE, ROOF = 2.46, 1.29, 4.0
FIFTH = (0, 1.20, START+0.77)
DRAWBAR = (0, 0.86, FIRST_END+0.16)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -46, 4.45, 1.05
PLAYER_VIEW = (4.60, 4.82, 5.60)


def tandem(zs, track):
    """A continuous formed mudguard over two wheels on the same bogie."""
    a,b = zs
    with kit.running_gear():
        truck.wheels(zs, track, radius=0.50, arch=False)
        for side in (-1,1):
            outline = [(a-0.75,0.55),(a-0.55,1.03),(a-0.38,1.18),
                       (b+0.38,1.18),(b+0.55,1.03),(b+0.75,0.55),
                       (b+0.62,0.55),(b+0.43,0.99),(b+0.29,1.07),
                       (a-0.29,1.07),(a-0.43,0.99),(a-0.62,0.55)]
            prism("tandem_arch",outline,0.32,(side*track,0,0),truck.m_cab(),bevel=0)


def wagon(name, a, paint, cap):
    b = a+LENGTH
    truck.solid_box(name+"_shell", (W, ROOF-BASE, LENGTH), (0,(ROOF+BASE)/2,(a+b)/2), paint, 0.045)
    kit.top(name+"_roof", -W/2+0.04, W/2-0.04, a+0.04, b-0.04, ROOF)
    truck.solid_box(name+"_spine", (1.40, 0.47, LENGTH-0.26), (0, BASE-0.20, (a+b)/2), truck.m_dark(), 0.045)
    truck.solid_box(name+"_locker", (2.12, 0.62, 3.90), (0, BASE-0.31, a+4.29), truck.m_cab(), 0.045)
    # Trapezoidal pressings taper into the underlying flat body. Extrude
    # their horizontal section vertically for the folded wall highlight.
    panel = mat("livery_panel", "B9C3C9", 0.55, 0.17)
    for side in (-1, 1):
        for i in range(23):
            z = a+0.25+i*0.425
            fold = [(0, -0.074), (side*0.043,-0.032), (side*0.043,0.036), (0,0.084)]
            rib = prism("wall_pressing", fold, ROOF-BASE-0.29,
                        (side*(W/2-0.001),(ROOF+BASE)/2,z), paint, axis="z", bevel=0)
            rib.rotation_euler.x = math.pi/2
        box("blank_panel", (0.047, 0.98, 3.33), (side*(W/2+0.025), 2.65, (a+b)/2), panel, 0.018)
        box("top_rail", (0.10, 0.14, LENGTH), (side*(W/2-0.019),ROOF-0.066,(a+b)/2),cap,0.023)
        for z in (a+0.052,b-0.052):
            box("corner_post", (0.095, ROOF-BASE-0.06, 0.112),
                (side*(W/2-0.01),(ROOF+BASE)/2,z), truck.m_steel(), 0.018)
        box("extruded_sill", (0.066,0.11,LENGTH-0.19), (side*(W/2-0.012), BASE+0.064, (a+b)/2),
            truck.m_cab(), 0)
    for z in (a+0.029, b-0.029):
        box("end_rail", (W-0.02, 0.13, 0.086), (0, ROOF-0.061, z), cap, 0.015)
    for side in (-1,1):
        for z in (a+0.13, b-0.13):
            box("corner_marker", (0.084,0.075,0.17), (side*(W/2+0.014),ROOF-0.056,z),
                truck.m_amber_marker(), 0)
        for z in (a+1.0,a+4.60,b-0.31):
            box("sill_marker", (0.045,0.072,0.21), (side*(W/2+0.01), BASE+0.06, z),
                truck.m_amber_marker(), 0)
    for i in range(1,5):
        box("roof_seam", (W-0.10,0.008,0.023), (0,ROOF+0.001,a+LENGTH*i/5),
            truck.m_cab(), 0)
    # Twin rear doors with a dark gasket and tall captive locking bars.
    for side in (-1,1):
        x = side*0.57
        box("door_leaf", (1.10, ROOF-BASE-0.25, 0.046), (x, (ROOF+BASE)/2, b+0.003),
            panel, 0.012)
        box("lock_rod", (0.039, ROOF-BASE-0.34, 0.035), (side*0.31, (ROOF+BASE)/2, b+0.044),
            truck.m_steel(), 0)
        for y in (BASE+0.21, ROOF-0.23):
            box("rod_guide", (0.13,0.066,0.047), (side*0.31,y,b+0.055), truck.m_dark(), 0)
        box("cam_handle", (0.25,0.045,0.039), (side*0.406,BASE+0.48,b+0.062), truck.m_dark(), 0)
        for y in (BASE+0.48, (ROOF+BASE)/2, ROOF-0.42):
            box("strap_hinge", (0.24,0.063,0.045), (side*1.02,y,b+0.034), truck.m_steel(), 0)
    tandem([b-2.13,b-0.89],1.12)


def build():
    paint = mat("livery_body", "95A7B6", 0.53, 0.18)
    cap = mat("livery_trim", "F28B35", 0.46, 0.2)
    truck.fleet_cab(FRONT, 2.31, 2.94, walkable=True)
    truck.solid_box("tractor_spine", (1.86,0.55,3.37), (0,0.825,FRONT+3.43), truck.m_dark())
    with kit.running_gear():
        truck.wheels([FRONT+1.12], 1.12, radius=0.52)
    tandem([FRONT+3.54, FRONT+4.76],1.12)
    truck.solid_box("fifth_wheel", (1.59,0.23,1.24), (0,FIFTH[1]-0.045,FIFTH[2]), truck.m_steel())
    kit.hull_info(24500, (0,1.08,0.42), 1.12, FRONT+1.12, TAIL-0.89)
    for side in (-1,1):
        truck.solid_box("saddle_box_"+str(side), (0.26,0.51,0.86),
                        (side*0.99,0.79,FRONT+2.70), truck.m_cab(), 0.035)
        box("tractor_flash", (0.02,0.068,0.52), (side*1.125,0.81,FRONT+2.73),cap,0)
    with kit.moving("trailer_1", FIFTH, "rotate", (0,1,0), [-25,25], "Yaw at tractor fifth wheel"):
        wagon("trailer_1", START, paint, cap)
        truck.solid_box("tow_socket", (0.45,0.23,0.55), (0,DRAWBAR[1],FIRST_END-0.04), truck.m_cab())
        with kit.moving("trailer_2", DRAWBAR, "rotate", (0,1,0), [-26,26], "Yaw at converter dolly drawbar"):
            wagon("trailer_2", SECOND, paint, cap)
            # Flexible service loop, visible across the hitch from the jump.
            for side in (-1,1):
                for za,ya,zb,yb in ((DRAWBAR[2],1.0,DRAWBAR[2]+0.41,0.87),
                                    (DRAWBAR[2]+0.41,0.87,SECOND,1.10)):
                    with kit.looks_only():
                        truck.side_beam("service_loop",side*0.28,za,ya,zb,yb,0.042,0.044,cap)
            truck.solid_box("dolly_tongue", (0.49,0.18,1.53), (0,DRAWBAR[1],DRAWBAR[2]+0.72), cap)
            truck.solid_box("dolly_frame", (1.81,0.46,1.44), (0,0.94,SECOND+0.41), truck.m_dark())
            with kit.running_gear():
                truck.wheels([SECOND+0.31], 1.08, radius=0.40)
            truck.fleet_rear(TAIL, W-0.06, 1.54, blink_y=3.76)

