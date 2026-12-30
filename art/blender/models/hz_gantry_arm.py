"""Eight-metre sweep arm at its deployed stop. The gameplay clearance stretches
the tower above the reference; the scale van is level dressing.
R1-R5 established the arm, top, warning volumes, optic and roof beacon, then
refined the flared feet, lamp rails, cheek plates and collision.
R6 rebuilt the machine on four cast buttresses, enlarged the drum, and fitted
a chamfered girder with an octagonal impact cap and separate red lamp cells.
R7 recessed the optic, lightened the cast ribs, opened the side grille and
added the gearbox inspection cover, lamp hotspots and a raised beacon socket.
R8 fitted upper cheek armour, cooled the diffuser highlights back to red and
checked the underside from a sliding player's eye above a 3.2 m van roof.
Second look R9. The first ochre side hatch read as a plain rectangle and
the feet disappeared head-on. Added the hatch kick strip and sloping toe
crests, with a black return at each base.
R10. The second roof render showed different yellows on the new cheeks and
old toes, including a dark band through the middle of the tower. Matched
the tower paint and widened the foot crests. The boom kept its own finish.
R11. In the night render the solid bright side door and bulbous head merged.
Cut a diagonal black corner across the high access plate and kept the six
yellow regions distinct round the optic, gearbox, central spine and feet.
R12. The daylight close-up caught a pointed lip where the new foot plates
passed the casting shoulder. Ended each plate on the supported incline.
"""
import math
import os

import kit
import hazard_a as h
from w1_hazards2 import finish_metal

REACH, CLEAR, HEIGHT, DEPTH = 8.0, 4.4, .6, 1.02
PIVOT = (0, CLEAR + HEIGHT / 2, 0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 140, 2.75, 1.05
PLAYER_EYE = (4.2, 4.82, 18)
PLAYER_LOOK = (3.1, 3.25, 0)
if os.environ.get("TA_GANTRY_REVIEW_RANGE") == "1":
    PLAYER_EYE = (4.2,4.82,100)


def section(z, low, high, cut):
    return [(-z + cut, low), (z - cut, low), (z, low + cut),
            (z, high - cut), (z - cut, high), (-z + cut, high),
            (-z, high - cut), (-z, low + cut)]


def tower_armour():
    # Replaceable enamel cheek plates on both sides of each splayed foot.
    # Leave a dark casting margin around the coloured plate.
    enamel = kit.mat("reflective_armour","FFB629",.46,.24,.26)
    for sx in (-1,1):
        for sz in (-1,1):
            x = sx*1.27
            plate = [(1.12,.42),(1.50,.42),(1.49,.89),(1.03,2.17),
                     (.69,2.44),(.61,2.29),(.83,1.24)]
            kit.prism("buttress_armour",[(sz*u,y) for u,y in plate],.054,
                      (x+sx*.342,0,0),h.yellow(),"x",.020)
            # Face of the toe follows the outward slope. A diagonal black
            # return identifies the step at roof height and on approach.
            kit.prism("toe_return",[(sz*u,y) for u,y in
                      ((1.07,.24),(1.55,.24),(1.34,.58),(1.14,.58))],.024,
                      (x+sx*.377,0,0),h.black(),"x",0)
            strip=kit.prism("foot_crest",[(-.29,.89),(.29,.89),(.27,1.13),
                            (.19,1.98),(-.18,1.98),(-.27,1.13)],.042,
                            (x,0,sz*1.713),h.yellow(),"z",.012)
            for v in strip.data.vertices:
                v.co.y += sz*.34*(v.co.z-.17)
        # The side hatch leans with the tapered core; a separate lower grille
        # leaves open shadow lines even from the direction along the boom.
        hatch = [(-.69,1.34),(.69,1.34),(.73,1.55),(.71,3.45),
                 (.49,3.71),(-.54,3.71),(-.73,3.45)]
        panel=kit.prism("side_access_armour",hatch,.042,(sx*1.29,0,0),h.yellow(),"x",.023)
        for vertex in panel.data.vertices:
            vertex.co.x -= sx*(vertex.co.z-.20)*.41/3.93
        lip=[(-.69,1.44),(.69,1.44),(.69,1.69),(-.69,1.93)]
        mark=kit.prism("hatch_kick_strip",lip,.015,(sx*1.327,0,0),h.black(),"x",0)
        for v in mark.data.vertices:
            v.co.x -= sx*(v.co.z-.20)*.41/3.93
        shoulder=[(-.69,3.01),(-.69,3.40),(-.49,3.62),(-.13,3.62)]
        corner=kit.prism("access_hazard_corner",shoulder,.015,(sx*1.327,0,0),h.black(),"x",0)
        for v in corner.data.vertices:
            v.co.x -= sx*(v.co.z-.20)*.41/3.93
        for zz in (-.48,.48):
            h.bolt(sx*1.068,2.74,zz,.075,"x")
    for sz in (-1,1):
        for sx in (-1,1):
            # Strong black edge where the head cap meets the gearbox lid.
            seam=[(.63,4.18),(.85,4.19),(.85,4.32),(.72,4.36)]
            kit.prism("gear_heel",[(sx*u,y) for u,y in seam],.014,
                      (0,0,sz*1.102),h.black(),"z",0)
            # Chamfered corners extend the gearbox's yellow pivot collar
            # onto both faces. Keep the centre dark around the sensor.
            shoulder=[(.20,4.15),(.79,4.15),(.90,4.35),(.90,5.03),
                      (.71,5.25),(.22,5.25),(.39,5.03),(.39,4.38)]
            kit.prism("gear_cheek",[(sx*u,y) for u,y in shoulder],.034,
                      (0,0,sz*1.08),h.yellow(),"z",.014)

    # Keep each plate in the original yellow body batch. The arm and its
    # lamp rails retain their original finishes.
    for panel in kit.parts:
        if panel.data.materials[0] == h.yellow():
            panel.data.materials.append(enamel)
            for face in panel.data.polygons:
                face.material_index=1
    finish_metal(enamel,"hz-gantry-arm.png",(291,485,318,514),.08)


def tower():
    h.solid_box("foundation", (2.66, .23, 2.44), (0, .115, 0), h.iron(), .07)
    h.solid_prism("pedestal", [(-1.27,.20),(1.27,.20),(.86,4.13),(-.86,4.13)],
                  1.87, 0, h.iron(), bevel=.075)
    casting = kit.mat("cast_steel", "605F64", .54, .39)
    for sx in (-1, 1):
        for sz in (-1, 1):
            x = sx * 1.27
            z = sz * 1.40
            h.solid_box("anchor_pad", (1.04,.17,1.00), (x,.085,z), h.rim(), .056)
            # Four feet lean back from the corners into the central casting.
            for name, points, depth, mat in (
                ("buttress",[(.47,.17),(1.69,.17),(1.06,2.04),(.56,2.65),(.41,2.46)],.66,casting),
                ("toe_guard",[(1.12,.17),(1.77,.17),(1.53,.97),(1.24,.97)],.74,h.yellow())):
                h.solid_prism(name, [(sz*u,y) for u,y in points],depth,x,mat,"x",.046)
            h.bolt(x+sx*.378,.66,sz*1.43,.073,"x")
            for offset in (-.34,.34):
                kit.cyl("anchor_nut",.085,.07,(x+offset,.194,z+sz*.32),h.black(),"y",6,.007)
    for sign in (-1,1):
        z = sign*.95
        kit.box("service_frame",(1.22,2.88,.08),(0,1.97,z),h.black(),.054)
        h.bands(-.54,.54,.61,3.31,z+sign*.046,.81,2.24)
        kit.prism("optic_recess",[(-.40,3.34),(.40,3.34),(.32,3.79),(-.32,3.79)],
                  .12,(0,0,z),h.black(),"z",.036)
    for sx in (-1,1):
        # An inset access door follows the tapered central casing.
        for z in (-.64,.64):
            kit.prism("case_rib", [(sx*1.25,.29),(sx*1.08,.29),(sx*.78,3.88),(sx*.96,3.88)],
                      .13,(0,0,z),casting,"z",.024)
        for row in range(5):
            y = .46+row*.14
            x = 1.27 - (y-.2)*.41/3.93
            kit.box("cooling_louvre",(.06,.065,.81),(sx*(x+.005),y,0),h.black(),.014)
    h.eye(0,3.56,.995,radius=.16)
    h.solid_prism("gearbox",section(1.05,3.94,5.40,.22),1.88,0,h.iron(),"x",.048)
    for sx in (-1,1):
        kit.prism("gearbox_flange",section(1.075,3.99,5.37,.25),.12,
                  (sx*.91,0,0),h.yellow(),"x",.028)
        for z in (-.78,.78):
            h.bolt(sx*.985,5.02,z,.064,"x")
    for sz in (-1,1):
        for sx in (-1,1):
            cheek = [(sx*u,v) for u,v in ((.55,4.19),(.85,4.25),(.85,5.16),(.71,5.21),(.55,5.01))]
            kit.prism("cheek_armour",cheek,.061,(0,0,sz*1.04),h.yellow(),"z",.018)
            h.bolt(sx*.72,4.42,sz*1.08,.057)
    cover = section(.84,4.17,5.22,.19)
    kit.prism("inspection_cover",cover,.068,(-1,0,0),casting,"x",.02)
    for z in (-.59,.59):
        for cover_y in (4.31,5.08):
            h.bolt(-1.044,cover_y,z,.065,"x")
    h.solid_box("beacon_plinth",(.70,.13,.70),(0,5.455,.35),h.black(),.045)
    with kit.moving("beacon", (0,5.52,.35), "rotate", (0,1,0), [0,360], "Revolving reflector."):
        h.dome("light_beacon",0,5.52,.35,.275,.46)


def lamp_bank(name, profile, side):
    pitch, count = .54, 12
    first = 1.35
    lamp = kit.prism(name, [(side*z,y) for z,y in profile], pitch-.065,
                     (first+(pitch-.065)/2,0,0), h.signal(), "x", .009)
    highlight = kit.mat("lamp_reflector", "FF2010", .28, .05, 5.8)
    lamp.data.materials.append(highlight)
    for face in lamp.data.polygons:
        if abs(face.normal.x) < .1 and face.normal.z < -.4:
            face.material_index = 1
    repeat = lamp.modifiers.new("lamp_cells", "ARRAY")
    repeat.count = count
    repeat.use_relative_offset = False
    repeat.use_constant_offset = True
    repeat.constant_offset_displace = (pitch,0,0)


def build():
    tower()
    tower_armour()
    y = PIVOT[1]
    with kit.moving("arm",PIVOT,"rotate",(0,1,0),[-90,0],"Park at -90 degrees."):
        # The circular gearbox output and clamping bolts yaw with the girder.
        for label,x,r,d,material in (
            ("race",.945,.73,.20,h.black()), ("pivot_drum",1.065,.69,.23,h.rim()),
            ("gland",1.21,.55,.16,h.iron())):
            outline = [(r*math.cos(i*math.tau/24),y+r*math.sin(i*math.tau/24)) for i in range(24)]
            h.solid_prism(label,outline,d,x,material,"x",.018)
        for i in range(8):
            a = (i+.5)*math.tau/8
            h.bolt(1.19,y+.60*math.sin(a),.60*math.cos(a),.063,"x")
        # The inner shaft overlaps the fixed head and ends at the yaw axis.
        h.solid_prism("girder",section(DEPTH/2,CLEAR+.012,CLEAR+HEIGHT,.079),
                      REACH,REACH/2,h.black(),"x",.011)
        for sign,label,trim in ((1,"light_arm_strip","light_arm_trim_in"),
                                (-1,"light_arm_outer","light_arm_trim_out")):
            h.bands(1.30,7.80,CLEAR+.129,CLEAR+HEIGHT-.105,sign*.514,.87,.38)
            lamp_bank(label,[(.33,CLEAR),(.431,CLEAR),(.518,CLEAR+.077),
                             (.518,CLEAR+.142),(.505,CLEAR+.142)],sign)
            lamp_bank(trim,[(.51,CLEAR+.485),(.518,CLEAR+.485),(.518,CLEAR+.526),
                            (.460,CLEAR+.586),(.446,CLEAR+.586)],sign)
        tip = section(.535,CLEAR,CLEAR+HEIGHT,.119)
        h.solid_prism("impact_cap",tip,.18,REACH-.09,h.yellow(),"x",.016)
        kit.prism("impact_pad",section(.431,CLEAR+.056,CLEAR+HEIGHT-.056,.088),
                  .025,(REACH-.012,0,0),h.iron(),"x",.009)
        kit.top("arm",1.43,REACH-.09,-.40,.40,CLEAR+HEIGHT)
        kit.volume("arm_throw","throw",(REACH,HEIGHT,DEPTH),(REACH/2,y,0))
        kit.volume("arm_nearmiss","nearmiss",(REACH,HEIGHT+1.2,DEPTH+.8),(REACH/2,y,0))
