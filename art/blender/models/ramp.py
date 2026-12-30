"""Port wedge launcher, 13 m. The yellow deck chevrons point towards the cab.
The kicker's physical top ends at 4.12 m to meet the 22-degree runnable
slope limit. Its formed grip plate curls to 4.19 m over the last 0.8 m.
R1: Closed vermilion wedge, forward arrow plates and amber deck margins.
R2: Pressed ribs, paired hex bolts and folded edge flanges break up the slab;
segmented lockers close the side skirt and the running gear regains full width.
R3: Widened the arrows, added silver traction lands and marked the kicker tip.
R4: Cast shoes on the lip, rear sill reflectors, bumper insert and wheel lug heads.
R5: Undercut the nose over the cab and wrapped a grip plate, red flanges
and a forward arrow around its bend. Raised amber marker lenses on both walls.
R6: Tightened the last fold, stamped the grip, rolled the leading edge around
a steel crosspin, and carried the amber lenses forward to the curved cheeks.
R7: Recessed a ribbed steel cover between the orange side plates above the
cab. The side-rear eye view frames the curved riding face and its inlay.
"""

import math

import kit
import truck
from kit import box, cyl, mat, prism

WIDTH = 2.50
FRONT, TAIL = -6.46, 6.46
LIP, BREAK = -3.98, -3.18
HIGH, LOW = 3.8, 1.2
KICKER_TOP = 4.12
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -112, 5.22, 1.08
PLAYER_VIEW = (2.65, 4.82, 10.6)


def height(z):
    return HIGH + (LOW - HIGH) * (z - BREAK) / (TAIL - BREAK)


def lip_height(z):
    # The forming die meets the long deck tangentially; the last few
    # centimetres curl more tightly around the takeoff edge.
    t = (BREAK - z) / (BREAK - LIP)
    rise_on_deck_grade = height(LIP) - HIGH
    return height(z) + (4.185 - HIGH - rise_on_deck_grade) * t ** 7


def kicker(tread, edge, yellow):
    tip, run, stroke = LIP + 0.031, 0.32, 0.35
    stations = sorted({LIP + i * (BREAK - LIP) / 10 for i in range(11)}
                      | {LIP, BREAK, tip, tip + run, tip + stroke, tip + run + stroke})
    top = [(z, lip_height(z)) for z in stations]
    underside = [(z, y - 0.15) for z, y in reversed(top)]
    prism("formed_grip_plate", top + underside, WIDTH - 0.095, (0, 0, 0), tread, bevel=0)
    kit.hull_prism("kicker_plate", [(LIP, KICKER_TOP - 0.105), (BREAK, HIGH - 0.15),
                                   (BREAK, HIGH), (LIP, KICKER_TOP)], WIDTH)
    for side in (-1, 1):
        prism("rolled_flange", top + underside, 0.062,
              (side * (WIDTH - 0.062) / 2, 0, 0), edge, bevel=0.009)
        # Pressed side cheek and pin receive the load from the curled lip.
        cheek = [(LIP + 0.11, lip_height(LIP + 0.11) - 0.115),
                 (BREAK - 0.07, HIGH - 0.03), (BREAK + 0.12, HIGH - 0.18),
                 (BREAK - 0.22, HIGH - 0.40)]
        truck.solid_profile("kicker_cheek_" + str(side), cheek, 0.085, edge, 0.018,
                            side * (WIDTH / 2 - 0.048))
        truck.fastener(side * (WIDTH / 2 + 0.005), HIGH - 0.29, BREAK - 0.20, 0.065)
    lip_y = lip_height(LIP)
    cyl("takeoff_roll", 0.049, WIDTH - 0.10, (0, lip_y - 0.046, LIP + 0.008),
        truck.m_steel(), axis="x", verts=14, bevel=0)
    # Cut the yellow inlay at each fold so it hugs the grip surface.
    half = 1.06
    for (a, ya), (b, yb) in zip(top, top[1:]):
        if a < tip or b > tip + run + stroke:
            continue
        pitch = math.atan2(ya - yb, b - a)
        span = math.hypot(b - a, ya - yb)
        left_a, right_a = max(0, (a - tip - stroke) / run), min(1, (a - tip) / run)
        left_b, right_b = max(0, (b - tip - stroke) / run), min(1, (b - tip) / run)
        for side in (-1, 1):
            points = [(side * half * left_a, 0), (side * half * right_a, 0),
                      (side * half * right_b, span), (side * half * left_b, span)]
            points = list(dict.fromkeys(points))
            wing = prism("kicker_arrow", points, 0.004, (0, ya + 0.005, a),
                         yellow, axis="z", bevel=0)
            wing.rotation_euler.x = math.pi / 2 + pitch


def build():
    red = mat("livery_body", "D34E2D", 0.51, 0.15)
    edge = mat("livery_trim", "FE6B30", 0.42, 0.26)
    tread = mat("deck_grit", "343943", 0.78, 0.3)
    yellow = mat("anti_slip_yellow", "F9B828", 0.68, 0.15)
    axles = [-5.11, 3.31, 4.88]
    truck.fleet_cab(FRONT, LIP - FRONT, 2.9)
    truck.running_gear(axles, 1.14, radius=0.55)
    kit.hull_info(12000, (0, 1.0, 0.35), 1.14, axles[0], axles[-1])
    # The bulkhead slopes away under the projecting nose. The gap above the
    # cab is only 1.27 m at the widest point and closes at the deck joint.
    sill = 0.98
    truck.solid_box("chassis", (2.35, sill - 0.44, TAIL - LIP),
                    (0, (sill + 0.44) / 2, (LIP + TAIL) / 2), truck.m_dark())
    outline = [(LIP, sill), (TAIL, sill), (TAIL, LOW), (BREAK, HIGH), (LIP, 2.76)]
    truck.solid_profile("wedge", outline, WIDTH, red, bevel=0.025)
    truck.slope_strip("bulkhead_cover", 0, WIDTH - 0.21, LIP, BREAK, 2.768, HIGH,
                      0.045, truck.m_cab())
    for offset in (0.18, 0.36, 0.54):
        z = LIP + offset
        y = 2.768 + offset / (BREAK - LIP) * (HIGH - 2.768)
        box("bulkhead_stay", (WIDTH - 0.35, 0.043, 0.055),
            (0, y, z - 0.017), truck.m_steel(), 0.009)
    truck.slope_strip("anti_slip", 0, WIDTH - 0.095, BREAK, TAIL, HIGH + 0.003,
                      LOW + 0.003, 0.045, tread)
    for side in (-1, 1):
        truck.slope_strip("deck_edge", side * 1.22, 0.06, BREAK, TAIL,
                          HIGH + 0.005, LOW + 0.005, 0.045, edge)
    kicker(tread, edge, yellow)
    kit.top("deck", -1.18, 1.18, BREAK, TAIL, HIGH, LOW)
    kit.top("kicker", -1.18, 1.18, LIP, BREAK, KICKER_TOP, HIGH)
    for z in (-2.86, -1.27, 0.32, 1.91, 3.50, 5.09):
        truck.chevron("direction", 2.09, z, 0.51, 0.39, height, yellow)
    # Stamped tread between painted arrows; the total height variation is <2 cm.
    steel = mat("tread_pewter", "69717A", 0.62, 0.40)
    for i in range(37):
        z = BREAK + i * 0.255 + 0.06
        for side in (-1, 1):
            truck.slope_strip("tread_land", side * 1.076, 0.13, z, z + 0.048,
                              height(z) + 0.014, height(z + 0.048) + 0.014, 0.010, steel)
    # Small raised lozenges repeat across the steel fields between the arrows.
    for pair in range(6):
        z = -2.86 + 1.59 * pair + 1.09
        for x in (-0.81, -0.54, -0.27, 0, 0.27, 0.54, 0.81):
            plate = prism("grip_stamp", [(0, 0), (0.095, 0.072), (0.118, 0.071),
                                        (0.035, -0.006)], 0.007, (x, height(z) + 0.009, z),
                          steel, axis="z", bevel=0)
            plate.rotation_euler.x = math.pi / 2 + math.atan2(HIGH - LOW, TAIL - BREAK)
    for side in (-1, 1):
        # Surface-mounted marker lamps straddle the coping. Their outboard
        # and upper faces are visible from road level and from the deck.
        for z in [BREAK - 0.39] + [BREAK + 0.18 + i * 0.91 for i in range(11)]:
            surface = lip_height if z < BREAK else height
            z1 = z + 0.23
            x = side * 1.235
            truck.slope_strip("marker_shoe", x, 0.116, z - 0.025, z1 + 0.025,
                              surface(z - 0.025) + 0.033, surface(z1 + 0.025) + 0.033,
                              0.082, truck.m_dark())
            lens = [(z, surface(z) - 0.001), (z1, surface(z1) - 0.001),
                    (z1, surface(z1) + 0.025), (z1 - 0.024, surface(z1 - 0.024) + 0.058),
                    (z + 0.03, surface(z + 0.03) + 0.058), (z, surface(z) + 0.027)]
            prism("marker_lens", lens, 0.100, (x + side * 0.019, 0, 0),
                  mat("guide_amber", "FF7713", 0.32, 0.12, 1.8), bevel=0)
    for side in (-1, 1):
        x = side * (WIDTH / 2 + 0.026)
        truck.side_beam("top_flange", x, BREAK, HIGH - 0.105, TAIL, LOW - 0.105, 0.07, 0.13, edge)
        truck.side_beam("bottom_flange", x, LIP, 1.06, TAIL, 1.06, 0.07, 0.12, edge)
        for z in (-3.01, -2.14, -0.63, 0.88, 2.39, 3.90, 5.41):
            upper = height(z) - 0.16
            truck.side_beam("pressed_rib", x, z, upper, z + 0.29, 1.08, 0.095, 0.15, edge)
            for y, bolt_z in ((upper, z), (1.12, z + 0.29)):
                truck.fastener(x + side * 0.055, y, bolt_z)
        for z in (-2.60, -1.04, 0.52, 2.08):
            box("locker", (0.09, 0.46, 1.50), (side * 1.17, 0.72, z), truck.m_cab(), 0.035)
            box("latch", (0.045, 0.052, 0.18), (side * 1.22, 0.85, z + 0.47), truck.m_steel(), 0.01)
    box("rear_crossmember", (WIDTH - 0.06, 0.22, 0.10), (0, 1.065, TAIL - 0.011), truck.m_cab(), 0.034)
    for x in (-0.62, 0.62):
        box("reflector_socket", (0.37, 0.14, 0.045), (x, 1.07, TAIL + 0.039), truck.m_dark(), 0.02)
        box("amber_reflector", (0.28, 0.055, 0.023), (x, 1.07, TAIL + 0.068), truck.m_amber_marker(), 0.01)
    truck.side_markers([-3.28, 0.0, 5.97], 1.226, 0.77)
    truck.fleet_rear(TAIL, 2.38, 0.92, blink_y=1.08)

