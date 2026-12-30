"""Night Shift car carrier, from the approved batch 1 ref-carrier.

The cars ride inside the fixed between_decks closure. The only walking
surfaces are the long upper deck and the ramp, including its raised hinge.

R1: Open two-bay rack, silver fastbacks, double bogies, three tread fields.
R2: Swept the cab cheeks up round the glass, faced the wheels, brightened
the blue paint and capped the twin light rails with amber hinge markers.
Pulled back the player's view to include the whole underride guard.
R3: Curved the windscreen around both front corners. Added stamped running
plates, orange end bands, a riveted tailgate and recessed twin lamp slots.
R4: Closed the wheel wells behind the tandem arches, extended the visor,
folded a steel belt under it and crimped the rail lenses into their posts.
R5: Preserved the tread pattern and hub details as flush inlays to reduce
geometry. Separated the fixed lamp housings from the switched lenses.
R6: The night sheet lost the landing edge and underride stripes. Gave the
reflective tape a low return and seated the side lamps on dark plinths.
"""
import json
from pathlib import Path

import kit
import truck
from kit import box, cyl, mat, prism
from props import mesh
from truck import m_amber_marker, m_cab, m_dark, m_glass, m_steel
from w1_deck import loft

# Use the game's six fixed solids, axle stations, tops and named closures.
HULL = json.loads((Path(__file__).resolve().parents[3] / "assets/models/carrier.hull.json").read_text())
DECK, RAMP = HULL["tops"]
FRONT, HINGE = DECK["z0"], DECK["z1"]
FLOOR = 1.205
STANCHIONS = (-6.16, -1.45, 3.26)
HEX = ((1, 0), (.5, .866), (-.5, .866), (-1, 0), (-.5, -.866), (.5, -.866))
EYE_YAW, EYE_DISTANCE = -40, .735
EYE_TARGET = (0, 2.04, -2.9)
PLAYER_EYE = (1.36, 4.82, 13.35)
PLAYER_LOOK = (0, 2.26, 7.15)


def blue():
    return mat("livery_body", "417FB6", .48, .14)


def orange():
    return mat("livery_trim", "F17626", .48, .19)


def cyan():
    return mat("livery_glow", "39E9FF", .25, 0, 3.3)


def deck_steel():
    return mat("deck_grating", "545D67", .59, .34)


def bright():
    return mat("slat", "A6AEB8", .46, .47)


def surface(top, z):
    return top["y0"] + (top["y1"] - top["y0"]) * (z - top["z0"]) / (top["z1"] - top["z0"])


def hex_face(x, y, z, radius, material):
    """Outward face of a flush hex head on either side."""
    points = [(x, y+dy*radius, z+dz*radius) for dy, dz in HEX]
    mesh("inset", points if x > 0 else points[::-1], [tuple(range(6))], material)


def cab():
    truck.cab(FRONT, 2.60, 2.90, w=2.46)
    # Continuous outer visor across the joint between the fleet cab's panes.
    rings = []
    for y, z, end in ((1.27, -9.056, -7.66), (2.57, -8.823, -7.285), (2.66, -8.78, -7.39)):
        edge = [(1.03, z+.026), (1.171, z+.047), (1.233, z+.111),
                (1.261, z+.219), (1.261, end)]
        rings.append([(0, y, z)] + [(x, y, w) for x, w in edge]
                     + [(-x, y, w) for x, w in reversed(edge)])
    loft("visor", rings, mat("visor", "31465A", .23, .28))
    prism("belt", [(-9.085, 1.084), (-9.046, 1.39), (-8.824, 1.39), (-8.824, 1.079)],
          2.46, (0, 0, 0), m_cab(), bevel=.038)
    box("sill", (2.46, .24, 2.46), (0, .465, -7.69), m_dark(), .021)
    box("chin", (2.46, .26, .34), (0, .44, -8.89), m_cab(), .045)
    prism("air_intake", [(-.71, .35), (-.61, .54), (.61, .54), (.71, .35)],
          .05, (0, 0, -9.062), m_dark(), axis="z", bevel=.015)
    for s in (-1, 1):
        box("sensor_end", (.118, .15, .18), (1.009*s, 2.955, -8.366), deck_steel(), .018)
        cyl("eye", .041, .035, (1.002*s, 2.965, -8.459), m_glass(), axis="z", verts=10, bevel=0)
        # The wrap ends in a rake, followed by a broad, blind service door.
        prism("cheek", [(-8.91, 1.11), (-8.84, 1.38), (-7.99, 1.45), (-7.64, 1.55),
                        (-7.32, 2.51), (-7.46, 2.70), (-6.95, 2.66), (-6.43, 2.19),
                        (-6.43, 1.09)],
              .049, (s*1.245, 0, 0), m_cab(), bevel=.015)
        prism("service_door", [(-7.34, 1.51), (-7.12, 2.37), (-6.57, 1.92), (-6.57, 1.54)],
              .019, (s*1.27, 0, 0), deck_steel(), bevel=.006)
        prism("nose_flash", [(-8.97, .46), (-8.94, .99), (-8.48, 1.35),
                             (-6.45, 1.48), (-6.45, 1.386), (-8.28, 1.21),
                             (-8.66, .90), (-8.69, .46)],
              .032, (s*1.271, 0, 0), orange(), bevel=.008)
        truck.fastener(1.273*s, 1.65, -6.74, .039)


def chassis():
    box("spine", (1.55, .53, 15.4), (0, .77, 1.30), m_dark())
    box("bed", (2.58, .19, 15.45), (0, FLOOR-.095, 1.325), deck_steel(), .016)
    for axle in HULL["axles"]:
        for s in (-1, 1):
            r = axle["radius"]
            x, z = axle["half_track"], axle["z"]
            kit.wheel("wheel", s*x, r, z, r, axle["width"], s)
            with kit.running_gear():
                cyl("hub_plate", .254, .012, (s*(x+.21), r, z), bright(), verts=12, bevel=0)
                for dy, dz in HEX:
                    hex_face(s*(x+.219), r+.19*dy, z+.19*dz, .029, m_dark())
    for s in (-1, 1):
        box("locker_back", (.35, .49, 10.27), (1.12*s, .80, -.36), m_dark(), 0)
        for i in range(5):
            z = -4.46+2.05*i
            box("locker", (.11, .49, 2.02), (1.27*s, .80, z), m_cab(), .021)
            box("latch", (.024, .07, .16), (1.33*s, .959, z+.77), m_dark(), 0)
        box("rub_strip", (.046, .048, 10.14), (1.311*s, 1.051, -.36), blue(), 0)
        box("tail_stripe", (.026, .092, 1.21), (1.303*s, .818, 8.373), orange(), 0)
        box("front_liner", (.103, .497, 1.13), (s*1.158, .824, -6.01), m_dark(), 0)
        box("rear_liner", (.103, .253, 3.12), (s*1.158, .933, 6.25), m_dark(), 0)
        prism("skirt_flash", [(-5.19, .60), (-4.84, .91), (-.18, .91), (-.35, .77),
                              (-2.75, .77), (-2.94, .60)],
              .014, (s*1.33, 0, 0), orange(), bevel=0)
        for z in (-7.05, 6.25):
            arch = [(-1.49, .53), (-1.45, .82), (-1.14, 1.24), (1.14, 1.24),
                    (1.45, .82), (1.49, .53), (1.33, .53), (1.30, .76),
                    (1.06, 1.07), (-1.06, 1.07), (-1.30, .76), (-1.33, .53)]
            prism("tandem", arch, .26, (1.246*s, 0, z), m_cab(), bevel=.02)
            if z > 0:
                prism("rear_flash", [(-1.46, .68), (-1.42, .83), (-1.13, 1.19), (1.13, 1.19),
                                     (1.42, .83), (1.46, .68), (1.10, 1.115), (-1.10, 1.115)],
                      .017, (s*1.38, 0, z), orange(), bevel=0)
        for z in (-5.22, -.08, 4.52, 8.58):
            box("marker_base", (.066, .118, .228), (1.312*s, .93, z), m_dark(), 0)
            box("marker", (.021, .079, .178), (1.348*s, .93, z), m_amber_marker(), 0)


def sedan(z, color):
    """Silver fastback on the bottom rack, tied down at both axles."""
    paint = mat("car_"+color, color, .30, .16)
    body = [(-2.18, .23), (-2.20, .59), (-2.01, .78), (-1.02, .91),
            (1.85, .96), (2.15, .84), (2.21, .50), (2.07, .24)]
    prism("saloon", body, 1.85, (0, FLOOR, z), paint, bevel=.095)
    cabin = [(-1.22, .86), (-.50, 1.44), (-.29, 1.48), (.67, 1.46), (1.57, .905)]
    prism("canopy", cabin, 1.57, (0, FLOOR, z), m_glass(), bevel=.088)
    box("crown", (1.49, .064, 1.06), (0, FLOOR+1.46, z+.15), paint, .03)
    box("grille", (1.41, .13, .06), (0, FLOOR+.41, z-2.19), m_dark(), .018)
    for s in (-1, 1):
        box("pillar", (.034, .54, .075), (.79*s, FLOOR+1.19, z+.09), paint, 0)
        box("headlamp", (.50, .075, .07), (s*.64, FLOOR+.653, z-2.145), m_steel(), 0)
        for dz in (-1.39, 1.39):
            cyl("car_tire", .352, .21, (s*.866, FLOOR+.352, z+dz),
                mat("tyre", "151618", .92), verts=12, bevel=0)
            cyl("alloy", .237, .04, (s*.967, FLOOR+.352, z+dz), bright(), verts=10, bevel=0)
            hex_face(s*.990, FLOOR+.352, z+dz, .114, deck_steel())
            prism("wheel_stop", [(-.205, 0), (-.09, .19), (.09, .19), (.205, 0)],
                  .36, (s*.87, FLOOR, z+dz*1.29), orange(), bevel=0)


def rack():
    for s in (-1, 1):
        for z in STANCHIONS:
            box("stanchion", (.19, 2.39, .236), (1.193*s, 2.39, z), blue(), .022)
            for y, sign in ((FLOOR, 1), (3.71, -1)):
                prism("gusset", [(-.35, 0), (.35, 0), (.149, .44*sign), (-.149, .44*sign)],
                      .072, (1.30*s, y, z), blue(), bevel=.014)
                for dz, dy in ((-.187, .116), (.187, .116), (0, .314)):
                    hex_face(1.34*s, y+dy*sign, z+dz, .046, bright())
        for a, b in zip(STANCHIONS, STANCHIONS[1:]):
            truck.side_beam("diagonal", 1.211*s, a+1.39, 1.15, b-.38, 3.61, .15, .20, blue())
        for z in (5.89, 7.12):
            h = surface(RAMP, z)-.18-FLOOR
            box("jack", (.119, h, .132), (1.183*s, FLOOR+h/2, z), m_steel(), 0)
    for i in range(9):
        box("crossmember", (2.44, .19, .13), (0, 3.48, FRONT+.48+i*1.52), m_dark(), 0)


def runway(top, count):
    a, b = top["z0"], top["z1"]

    def inlay(name, x, width, start, end, offset, material):
        # Only the upper face is visible on the fully backed anti-slip panels.
        left, right = x-width/2, x+width/2
        u, v = surface(top, start)+offset, surface(top, end)+offset
        mesh(name, [(left, u, start), (left, v, end), (right, v, end), (right, u, start)],
             [(0, 1, 2, 3)], material)

    y0, y1 = top["y0"], top["y1"]
    truck.slope_strip("pan", 0, 2.52, a, b, y0, y1, .18, deck_steel())
    for s in (-1, 1):
        truck.slope_strip("channel", 1.227*s, .16, a, b, y0+.012, y1+.012,
                          .38 if top is DECK else .245, blue())
        inlay("tire_path", .762*s, .669, a+.025, b-.025, .003, m_dark())
        truck.slope_strip("spline", .39*s, .086, a, b, y0+.015, y1+.015, .025, bright())
        truck.slope_strip("sill", 1.129*s, .046, a, b, y0+.016, y1+.016, .026, bright())
        for x in (.55, .695, .84, .985):
            inlay("grate", x*s, .031, a, b, .006, deck_steel())
    for i in range(count):
        z = a + (b-a)*(i+.5)/count
        inlay("grip", 0, 2.25, z-.016, z+.019, .009, m_steel())
        if i % 3 == 1:
            inlay("slot", 0, .43, z-.071, z-.022, .004, m_dark())
            inlay("slot", 0, .43, z+.022, z+.071, .004, m_dark())
        if i % 4 == 0:
            inlay("join", 0, 2.26, z-.039, z-.012, .011, bright())
    for z, outer in ((a, top is DECK), (b-.11, top is RAMP)):
        truck.slope_strip("threshold", 0, 2.27, z, z+.11,
                          surface(top, z)+.017, surface(top, z+.11)+.017, .029, bright())
        if outer:
            for s in (-1, 1):
                inlay("end_band", .771*s, .62, z, z+.11, .019,
                      mat("reflective_orange", "FF7D27", .53, .1, .42))


def guardrails():
    with kit.looks_only():
        for s in (-1, 1):
            x = s*1.265
            for top, a, b, height, n in ((DECK, -8.9, 3.45, .43, 6), (RAMP, 3.46, 8.85, .319, 4)):
                ya, yb = surface(top, a)+height, surface(top, b)+height
                truck.side_beam("handrail", x, a, ya, b, yb, .077, .077, blue())
                truck.side_beam("rail_lens", x, a, ya+.048, b, yb+.048, .046, .041, cyan())
                for i in range(1, n):
                    z = a+(b-a)*i/n
                    box("post", (.088, height+.045, .099),
                        (x, surface(top, z)+height/2, z), blue(), 0)
                    box("crimp", (.096, .119, .136), (x, surface(top, z)+height+.025, z),
                        deck_steel(), 0)
            box("lower_lens", (.039, .027, 12.28), (x, 3.93, -2.72), cyan(), 0)
            box("corner", (.141, .49, .107), (1.25*s, 4.04, -8.9), m_cab(), .013)
            box("front_marker", (.113, .084, .021), (1.25*s, 4.206, -8.958), m_amber_marker(), 0)
            box("hinge_cap", (.109, .574, .27), (x, 4.033, HINGE-.055), m_cab(), .018)
            box("side_marker", (.021, .112, .183), (1.318*s, 4.212, HINGE-.055), m_amber_marker(), 0)
            box("crest_marker", (.079, .112, .03), (x, 4.212, HINGE+.084), m_amber_marker(), 0)
            box("foot", (.106, .41, .16), (x, 1.535, 8.856), m_cab(), .012)
            box("foot_marker", (.074, .107, .019), (x, 1.641, 8.936), m_amber_marker(), 0)


def tail():
    red = mat("lamp_tail", "CC1616", .3, 0, 2)
    brake = mat("lamp_red", "FF2010", .3, 0, 4)
    amber = mat("lamp_amber", "FF8A10", .3, 0, 4)
    box("tail_beam", (2.59, .43, 1.29), (0, .90, 8.406), deck_steel(), .025)
    box("service_plate", (.897, .258, .094), (0, 1.039, 9.077), m_cab(), .023)
    box("valance", (2.53, .191, .096), (0, .665, 8.993), m_dark(), .016)
    box("guard", (2.52, .194, .195), (0, .409, 8.988), mat("guard_black", "16171A", .6), .019)
    for s, key in ((-1, "l"), (1, "r")):
        box("hanger", (.19, .42, .16), (.51*s, .635, 8.91), m_steel(), .012)
        box("cap", (.135, .477, .164), (1.238*s, .951, 9.014), m_cab(), .021)
        box("lamp_bezel", (.664, .238, .089), (.852*s, .906, 9.066), m_steel(), .029)
        box("lamp_pod", (.611, .187, .061), (.852*s, .906, 9.10), m_dark(), .02)
        box("light_tail_"+key, (.514, .049, .022), (.852*s, .865, 9.13), red, 0)
        box("light_brake_"+key, (.514, .052, .022), (.852*s, .947, 9.13), brake, 0)
        box("light_blink_"+key+"_rear", (.123, .111, .044), (1.235*s, 1.149, 9.093), amber, .009)
        for x, y, z in ((.38, 1.099, 9.128), (.38, .976, 9.128),
                        (.504, .637, 9.044), (1.235, .80, 9.096)):
            cyl("rear_pin", .031, .027, (s*x, y, z), bright(), axis="z", verts=6, bevel=0)
        for i in range(4):
            x = .308*i
            stripe = [(s*(x+u), y) for u, y in ((.14, .329), (.29, .329), (.152, .488), (.002, .488))]
            prism("reflector", stripe, .012, (0, 0, 9.089), mat("guard_yellow", "F6C125", .48, .19, .28),
                  axis="z", bevel=0)


def build():
    kit.hull.update(HULL)
    cab()
    chassis()
    sedan(-3.81, "B8BDC4")
    sedan(.90, "8E959E")
    rack()
    runway(DECK, 43)
    runway(RAMP, 25)
    box("brow", (2.61, .45, .42), (0, 3.518, -8.8), m_cab(), .026)
    box("brow_flash", (2.58, .153, .021), (0, 3.406, -9.014), orange(), 0)
    guardrails()
    tail()
