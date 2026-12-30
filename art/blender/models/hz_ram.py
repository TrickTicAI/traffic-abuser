"""Port shunter. The roadblock's striped plates ride on the crusher's four
hydraulics turned through 90 degrees. Traffic runs along X. The level joins
modules at x = +/-3 and advances the whole assembly towards +Z, so the
press shoes are fixed and the single contact box includes the running gear.

R1. Set the wheelbase, press, raised warning lip and two low beacons.
R2. Closed the upper corners with guide rails, recessed the eye, bedded the
beacons lower and dressed the rear motor housing and end shoes.
R3. Fitted wiper rings, armoured the ends and added clamped service lids
between the roof cylinders. Picked up steel and enamel variation from
the two approved images and chipped the impact edges.
R4. The rods read flat by night. Polished flats now catch the light,
the end guards clear the upper bolts, and the full-width folded liner
closes the reveal between neighbouring strike pads.
R5. Moved the ends of the shoe stripes clear of the liner, picked out
the radiator fins and left more room below the wheels in the eye view.
"""

import kit
from kit import box, cyl, prism
import hazard_a as h
from w1_hazards2 import finish_metal


EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -139, 3.36, 1.09
EYE_TARGET = (-.35, 1.195, -1.20)
PLAYER_EYE = (4.85, 4.82, 1.8)
PLAYER_LOOK = (.95, 1.35, -1.30)


def paint():
    return kit.mat("shunt_yellow", "FFBC13", .43, .21, .22)


def amber():
    return kit.mat("warning_amber", "FF300A", .28, .06, 4.4)


def steel():
    return kit.mat("shunt_casting", "787781", .49, .29)


def chassis():
    # Unlike the bevelled trim, the liner and the light guide have square
    # ends. The return across the top closes the joint from a truck roof.
    liner = [(-.497, .06), (-.421, .06), (-.421, 2.432), (-.497, 2.432),
             (-.497, 2.376), (-2.931, 2.376), (-2.931, 2.302), (-.497, 2.302)]
    prism("liner", liner, 6, (0, 0, 0), h.iron(), "x", 0)
    box("belly", (5.90, .75, 2.78), (0, .43, -1.5), h.black(), .023)
    box("frame", (5.82, 1.83, 2.76), (0, 1.56, -1.50), h.iron(), .05)
    for face in (-1, 1):
        z = -1.5 + face * 1.395
        box("keel", (1.73, .67, .17), (0, .409, z), steel(), .043)
        for y in (.29, .405, .52):
            box("cooling_slot", (.96, .053, .028), (0, y, z+face*.08), h.black(), 0)
        for side in (-1, 1):
            box("shoe_end", (.44, .67, .17), (side*2.78, .409, z), steel(), .043)
            h.bands(side*2.78-.16, side*2.78+.16, .16, .63, z+face*.089,
                    .329, .22, paint())
            h.bolt(side*.697, .405, z+face*.094, .069)
            for offset in (1.31, 2.13):
                x = offset * side
                cyl("tyre", .38, .24, (x, .38, z-face*.07), h.black(), "z", 16, .024)
                cyl("wheel", .25, .05, (x, .38, z+face*.048), steel(), "z", 12, 0)
                cyl("boss", .185, .022, (x, .38, z+face*.075), h.iron(), "z", 10, 0)
                cyl("hub", .092, .018, (x, .38, z+face*.095), paint(), "z", 8, 0, False)
        box("rail", (6, .17, .36), (0, .838, z-face*.078), steel(), .026)


def optics():
    # Wrap the warning element over the lip. A runner on a taller van can
    # see it even when the van itself obscures the vertical face.
    box("strip_channel", (5.976, .22, .51), (0, 2.47, -.353), h.black(), .015)
    cross = [(-.282, 2.404), (-.044, 2.404), (-.023, 2.429), (-.023, 2.495),
             (-.101, 2.598), (-.25, 2.598), (-.282, 2.574)]
    bar = prism("light_face_strip", cross, 6, (0, 0, 0), amber(), "x", 0)
    bar.data.materials.append(kit.mat("hot_filament", "FF6A19", .3, .04, 5.6))
    for p in bar.data.polygons:
        if .4 < p.normal.z < .8:
            p.material_index = 1
    jaw = [(-.76, 2.09), (-.61, 2.355), (.61, 2.355), (.76, 2.09),
           (.425, 2.09), (.30, 1.92), (-.30, 1.92), (-.425, 2.09)]
    prism("eye_guard", jaw, .097, (0, 0, -.082), paint(), "z", .016)
    well = [(-.365, 2.361), (.365, 2.361), (.23, 1.981), (-.23, 1.981)]
    prism("optic_well", well, .044, (0, 0, -.047), h.black(), "z", .014)
    cyl("optic_ring", .165, .03, (0, 2.168, -.033), steel(), "z", 16, 0)
    cyl("gasket", .128, .024, (0, 2.168, -.024), h.black(), "z", 16, 0)
    lens = kit.lathe("light_sensor", [(0, .1), (.008, .098), (.011, .075), (.014, .038)],
                     (0, 2.168, -.014), kit.mat("sensor_ice", "23EDFF", .22, .18, 3.4), "z", 16)
    lens.data.materials.append(kit.mat("sensor_glass", "06629E", .22, .14, .91))
    for p in lens.data.polygons:
        if p.index//16 == 2:
            p.material_index = 1
    for label, x in (("l", -1.5), ("r", 1.5)):
        box("saddle", (.708, .236, .73), (x, 2.389, -1.628), steel(), .026)
        cyl("socket", .264, .059, (x, 2.524, -1.628), h.black(), "y", 14, 0)
        lens = kit.lathe("light_beacon_"+label, [(0, .233), (.04, .227), (.056, .212),
                         (.099, .209), (.118, .219), (.138, .207), (.181, .164), (.201, .097)],
                         (x, 2.54, -1.628), amber(), "y", 14)
        lens.data.materials.append(kit.mat("tinted_ring", "B41F0B", .33, .09, 1.4))
        lens.data.materials.append(bar.data.materials[1])
        for p in lens.data.polygons:
            if p.index//14 in (1, 3, 6):
                p.material_index = 1
            elif p.index % 7 in (1, 2, 3):
                p.material_index = 2


def push_face():
    box("press", (5.946, 1.74, .54), (0, 1.62, -.394), h.iron(), .032)
    for x in (-2, 0, 2):
        pad = [(-.97, .98), (-.90, .91), (.90, .91), (.97, .98),
               (.97, 1.84), (.89, 1.92), (-.89, 1.92), (-.97, 1.84)]
        prism("strike_pad", pad, .138, (x, 0, -.092), h.black(), "z", .021)
        h.bands(x-.922, x+.922, .95, 1.88, -.0187, .94, .659, paint())
        for dx in (-.82, .82):
            for y in (1.03, 1.79):
                h.bolt(x+dx, y, -.011, .046)
    # Exposed metal on the three projecting impact pads.
    for x, y, w in [(-2.58, 1.18, .238), (-2.45, 1.149, .083), (-1.45, 1.81, .153),
                  (-.67, 1.71, .083), (-.285, 1.224, .18), (.31, 1.444, .119),
                  (1.19, 1.31, .136), (1.505, .962, .197), (2.58, 1.08, .164)]:
        prism("scuff", [(0, 0), (w*.371, .028), (w, .036), (w*.643, .021),
              (w*.741, .012)], .004, (x, y, -.0125), h.rim(), "z", 0)
    box("brow", (5.946, .45, .54), (0, 2.149, -.357), steel(), .034)
    for x in (-2.12, -1.07, 1.07, 2.12):
        box("tie", (.282, .35, .092), (x, 2.2, -.079), h.iron(), .024)
        h.bolt(x, 2.129, -.027, .047)
    for x in (-1.593, 1.593):
        box("vent", (.65, .192, .032), (x, 2.131, -.078), h.black(), .01)
        for k in range(5):
            box("fin", (.044, .182, .034), (x+(k-2)*.113, 2.131, -.057), steel(), 0,
                rot=(0, 0, -.31))


def piston(x, y, radius):
    chrome = kit.mat("chrome", "BCC9D6", .27, .66, .056)
    rod = cyl("piston", radius, 1.53, (x, y, -1.45), chrome, "z", 14, 0)
    rod.data.materials.append(kit.mat("polished_flat", "EAF2F9", .3, .57, .23))
    # One facet along the exposed crown, on either end and on the deck.
    for facet in rod.data.polygons:
        if abs(facet.normal.x) > .85 and -.49 < facet.normal.y < -.15:
            facet.material_index = 1


def hydraulics():
    box("shoe_bar", (5.964, .288, .40), (0, 2.456, -.56), h.iron(), .021)
    box("counterweight", (5.81, 1.82, .786), (0, 1.669, -2.533), h.iron(), .046)
    for x in (-2.25, -.75, .75, 2.25):
        box("runway", (.533, .07, 1.425), (x, 2.455, -1.405), h.black(), 0)
        piston(x, 2.45, .147)
        for z in (-.78, -2.103):
            box("collar", (.49, .36, .26), (x, 2.42, z), paint(), .036)
        for z in (-.94, -1.95):
            cyl("wiper", .186, .076, (x, 2.41, z), h.black(), "z", 12, 0)
    for side in (-1, 1):
        for y in (1.24, 1.97):
            piston(side*2.862, y, .129)
            for z in (-.67, -2.16):
                box("collar", (.226, .43, .34), (side*2.88, y, z), paint(), .04)
            for z in (-.866, -1.969):
                cyl("wiper", .162, .071, (side*2.834, y, z), h.black(), "z", 12, 0)
        # A deep guard kicks up from the shoe to the jaw. Keep the lamp
        # visible from the end when the tiles form a long moving wall.
        cheek = [(-.49, .917), (-.164, .917), (-.062, 1.021), (-.062, 2.272),
                 (-.175, 2.385), (-.489, 2.385), (-.62, 2.238), (-.407, 1.839)]
        prism("jaw_guard", cheek, .123, (side*2.929, 0, 0), paint(), "x", .025)
        for y in (1.16, 2.22):
            h.bolt(side*2.988, y, -.276, .052, "x")
            h.bolt(side*2.988, y, -2.732, .052, "x")
        for y in (1.46, 1.56, 1.66):
            box("oil_vent", (.02, .05, .28), (side*2.99, y, -2.737), h.black(), 0)


def deck():
    for x in (-1.5, 0, 1.5):
        box("pump_lid", (.859, .147, 1.441), (x, 2.422, -1.448), steel(), .035)
        box("lid_vent", (.641, .041, .244), (x, 2.491, -1.045), h.black(), 0)
        for k in range(5):
            box("slot", (.046, .036, .233), (x+(k-2)*.116, 2.503, -1.045), steel(), 0)
        # Rear service hatches stepped down below the lenses.
        box("hatch", (1.364, .088, .642), (x, 2.552, -2.568), steel(), .025)
        for dx in (-.46, .46):
            box("hinge", (.125, .089, .319), (x+dx, 2.554, -2.6), h.iron(), .015)
    box("centre_plate", (.626, .091, .677), (0, 2.502, -1.61), paint(), .019)
    for z in (-1.76, -1.619, -1.478):
        box("relief", (.431, .026, .055), (0, 2.542, z), h.black(), 0)


def motor():
    for sign in (-1, 1):
        x = 2.88 * sign
        box("guide", (.218, .292, 1.83), (x, 2.432, -1.535), steel(), .026)
        shoe = [(-2.88, .098), (-2.81, .585), (-2.65, .827), (-.39, .827),
                (-.174, .605), (-.08, .098)]
        prism("shoe", shoe, .112, (sign*2.931, 0, 0), steel(), "x", .031)
        box("shoe_recess", (.024, .366, 2.19), (sign*2.983, .426, -1.594), h.black(), 0)
        h.bands(-2.68, -.522, .25, .60, sign*2.995, .55, .224, paint(), "x")
        corner = [(-2.99, .86), (-2.71, .86), (-2.5, 1.16), (-2.5, 2.05),
                  (-2.26, 2.33), (-2.26, 2.6), (-2.87, 2.6), (-2.99, 2.47)]
        prism("motor_guard", corner, .24, (sign*2.866, 0, 0), paint(), "x", .034)
        panel = [(.52, .98), (.64, .872), (2.52, .872), (2.82, 1.155), (2.82, 2.308),
                 (2.62, 2.548), (.64, 2.548), (.52, 2.426)]
        prism("motor_door", [(u*sign, v) for u, v in panel], .076, (0, 0, -2.922), steel(), "z", .024)
        box("radiator", (1.81, .75, .043), (1.65*sign, 1.92, -2.955), h.black(), .013)
        for k in range(9):
            box("louvre", (.059, .68, .04), (sign*(.961+.171*k), 1.92, -2.979),
                steel(), 0, rot=(0, 0, -.302*sign))
        box("kick_strip", (1.81, .362, .043), (1.64*sign, 1.215, -2.955), h.black(), 0)
        h.bands(sign*1.64-.883, sign*1.64+.883, 1.05, 1.38, -2.979, .553, .22, paint())
    box("breaker", (.83, 1.652, .113), (0, 1.738, -2.914), paint(), .04)
    for x in (-.242, .242):
        for y in (1.043, 2.4):
            h.bolt(x, y, -2.979, .049)
    box("lock", (.465, .557, .039), (0, 1.71, -2.972), h.iron(), .015)
    box("handle", (.25, .092, .037), (0, 1.71, -2.98), steel(), 0)


def build():
    chassis()
    push_face()
    hydraulics()
    deck()
    optics()
    motor()
    finish_metal(steel(), "hz-crusher.png", (411, 193, 452, 254), .14)
    finish_metal(paint(), "hz-roadblock.png", (302, 331, 329, 372), .12)
    # LevelRam uses this same box for near misses during the warning
    # and for contact during the push. The deck is never a landing.
    size, center = (6, 2.6, 3), (0, 1.3, -1.5)
    kit.hull_box("ram", size, center)
    kit.volume("ram", "kill", size, center)
