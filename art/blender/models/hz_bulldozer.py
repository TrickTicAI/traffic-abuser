"""Counterflow crawler, with the cutting edge towards the approaching runner (+Z).

The open tread profile, high glazed cab and wide concave blade carry the
silhouette. The blade's painted lip and warning strip are visible from above.
"""
import math

import hazard_b as h
import kit
from kit import box, cyl, mat, prism

EYE_YAW = 146
EYE_HEIGHT = 4.4
EYE_DISTANCE = 1.70
PLAYER_EYE = (1.2, 4.82, 10.8)
PLAYER_LOOK = (0, 1.65, .3)


def running_gear(side):
    x = side * 1.16
    profile = [(-2.80, .56), (-2.43, .09), (1.06, .09), (1.63, .52),
               (1.63, .97), (1.22, 1.38), (-2.34, 1.38), (-2.80, 1.03)]
    prism("crawler_belt", profile, .63, (x, 0, 0), h.deck_steel(), bevel=.045)
    rim = mat("track_faces", "707885", .56, .45)
    for i, (z, y) in enumerate(profile):
        next_z, next_y = profile[(i + 1) % len(profile)]
        dz, dy = next_z - z, next_y - y
        length = math.hypot(dz, dy)
        count = max(1, round(length / .36))
        for j in range(count):
            t = (j + .5) / count
            box("track_shoe", (.70, .092, length / count * .74),
                (x, y + t * dy, z + t * dz), rim, .015,
                rot=(-math.atan2(dy, dz), 0, 0))
    for z, y, r in [(-2.12, .76, .54), (-1.25, .55, .35), (-.42, .55, .35),
                    (.40, .55, .35), (1.06, .78, .49)]:
        cyl("road_wheel", r, .067, (x + side*.32, y, z), h.iron(), verts=12)
        cyl("hub", r*.52, .081, (x + side*.35, y, z), h.yellow(), verts=10)
        cyl("axle", r*.20, .06, (x + side*.40, y, z), h.recess(), verts=8)


def tractor():
    for side in (-1, 1):
        running_gear(side)
    frame = [(-2.93, 1.06), (-2.93, 1.57), (-2.59, 1.82), (1.81, 1.82),
             (2.01, 1.61), (1.67, 1.13), (-1.81, .91)]
    prism("main_casting", frame, 2.78, (0,0,0), h.yellow(), bevel=.06)
    hood = [(-.44, 1.69), (1.72, 1.69), (1.72, 2.22), (1.42, 2.48),
            (-.39, 2.57)]
    prism("engine_hood", hood, 1.78, (0,0,0), h.yellow(), bevel=.06)
    box("grille", (1.48,.39,.08), (0,1.98,1.73), h.recess(), .04)
    for i in range(-4,5):
        box("grille_rib", (.055,.31,.09), (i*.147,1.98,1.766), h.iron(), .009)
    for side in (-1, 1):
        for i in range(7):
            prism("hood_slot", [(.0,.0),(.12,.0),(.21,.34),(.09,.34)], .03,
                  (.899*side,1.92,-.19+i*.202), h.recess(), bevel=.01)
    cab = [(-2.51,1.79), (-2.42,3.09), (-2.19,3.40), (-.79,3.40),
           (-.40,3.07), (-.55,1.79)]
    prism("cab_frame", cab, 1.91, (0,0,0), h.recess(), bevel=.055)
    glass = mat("harbour_glass", "527486", .25, .36)
    for side in (-1, 1):
        for outline in [
            [(-2.36,2.38),(-2.30,3.03),(-2.14,3.20),(-1.65,3.20),(-1.65,2.38)],
            [(-1.55,2.38),(-1.55,3.20),(-.86,3.20),(-.59,2.99),(-.66,2.38)]]:
            prism("cab_side_glazing", outline, .025, (side*.958,0,0), glass, bevel=.013)
        h.pipe("grab_rail", [(side*1.04,1.87,-2.31),(side*1.18,2.01,-2.31),
                             (side*1.18,2.56,-2.31),(side*1.04,2.61,-2.31)],
               .034, h.chrome(), 8)
    prism("windscreen", [(-.47,2.51),(-.395,3.058),(-.436,3.11),(-.486,2.51)],
          1.65,(0,0,.018),glass,bevel=.007)
    box("canopy", (2.16,.17,1.98), (0,3.40,-1.52), h.yellow(), .065)
    cyl("exhaust_stack", .12,.83,(.70,2.79,.02),h.recess(),axis="y",verts=10)
    cyl("rain_cap", .17,.075,(.70,3.21,.02),h.iron(),axis="y",verts=10)
    for side, name in ((-1,"l"),(1,"r")):
        box("work_light_casing",(.56,.31,.36),(side*.79,3.23,-.54),h.recess())
        box("light_head_"+name,(.42,.19,.052),(side*.79,3.23,-.339),
            mat("warm_work_lamp","FFE7AD",.33,.03,4), .035)
    h.eye("light_sensor", 0,3.28,-.44,1,.077)
    cyl("rotator_base", .205,.08,(-.67,3.53,-1.97),h.recess(),axis="y",verts=12)
    cyl("light_beacon", .147,.22,(-.67,3.67,-1.97),mat("beacon_amber","FF7D18",.28,0,3.4),
        axis="y",verts=10,radius2=.12)


def blade():
    for side in (-1, 1):
        x = side*1.34
        h.pipe("lift_cylinder", [(x,1.47,.55),(x*.91,1.04,2.04)], .16, h.yellow())
        h.pipe("lift_rod", [(x*.91,1.04,1.97),(x*.88,.83,2.59)], .095, h.chrome())
        h.pipe("push_arm", [(x,.68,.29),(x,.64,2.63)], .115, h.iron())
    # Concave face in three planes, with a forward cutting lip at ground level.
    plate = [(2.54,.12),(2.98,.10),(2.96,.24),(2.63,.57),(2.54,1.11),
             (2.67,1.68),(2.75,1.86),(2.42,1.82),(2.28,1.16),(2.31,.54)]
    prism("mouldboard", plate, 3.52, (0,0,0), mat("blade_steel", "929BA6", .51, .27), bevel=.035)
    cheek = [(2.35,.15),(3.09,.11),(3.04,.35),(2.91,1.60),
             (2.73,1.88),(2.41,1.86),(2.26,1.17)]
    for side in (-1,1):
        prism("blade_cheek", cheek, .11, (side*1.72,0,0),h.yellow())
    box("wear_edge", (3.51,.156,.18), (0,.18,2.99),h.edge(),.022)
    for i in range(-3,4):
        prism("replaceable_cutting_bit", [(2.72,.39),(3.00,.20),(3.07,.22),(2.81,.44)],
              .46,(i*.49,0,0),h.chrome(),bevel=.008)
    for i in range(-4,5):
        h.bolt(i*.35,.18,3.09,.035)
    box("upper_blade_nosing",(3.49,.33,.24),(0,1.73,2.69),h.recess(),.027)
    h.stripes(3.43,.293,(0,1.73,2.814),.59,h.yellow(),lean=.76)
    box("warning_rail",(3.42,.14,.20),(0,1.94,2.67),h.recess(),.02)
    box("light_blade_strip",(3.29,.087,.13),(0,1.953,2.733),h.red(),.018)
    for x in [-1.11,-.55,0,.55,1.11]:
        box("lens_divider",(.048,.105,.151),(x,1.953,2.735),h.recess(),.004)


def build():
    tractor()
    blade()
    kit.volume("blade_impact", "throw", (3.55,1.98,.85), (0,1.0,2.69))
