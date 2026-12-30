"""Dry Run tipper. The reference illustrates a raised, walled skip; Tipper needs
a 6 x 2.4 m open-ended runner's tray down at 1.7 m. Its +x hinge at
(0, 1.7, 4.5) tips 0..35 degrees. Cab roof at 3.1, z -4.5..-1.5.
The player approaches from the next van roof, 12 m behind the rear lip.
R1 rebuilt the chassis, low ribbed tray, flat cab deck and hydraulic linkage.
R2 restored the cyan brow below the deck, trimmed the rear lamp mount,
pressed transverse joints into the liner and fitted the rear cab service hatch.
R3 fitted the sensor brow to its own collision box, gusseted the tray underside
and put a rolled wear edge at the launch end.
R4 retained the legacy suspension wheelbase inside the shorter nose and
painted the launch chevrons beneath their switchable light.
R5 deepened the moving side shells to 1.01 m, added full-height stakes, a
rolled rail, a hanging gate and a rounded nose with triangular corner webs.
R6 clipped the gate's lamp corners, strapped the hinges, and pressed thirteen
transverse tread joints into the liner after the first rear comparison.
R7–8 separated the fixed chassis rails and replaced the broad skirt with a
ram saddle and an upper clevis. The lowered hull encloses both tube ends.
R9 widened the rear lenses into low clusters visible below the closed flap.
"""
import math

import kit
import truck
import w2_burst as burst
from kit import box, cyl, mat

PLAYER_EYE, PLAYER_LOOK = (3.6, 4.8, 16.5), (0, 1.8, 1)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -51, 3.7, 1.10
FOOT, EYE = (0, 1.0, .60), (0, 1.48, 2.10)
HINGE = (0, 1.7, 4.5)


def hydraulic(name, pivot, other, segments):
    delta = tuple(b-a for a, b in zip(pivot, other))
    length = math.sqrt(sum(d*d for d in delta))

    def point(distance):
        return tuple(a+d*distance/length for a, d in zip(pivot, delta))

    with kit.moving(name, pivot, "rotate", (1, 0, 0), note="Aim along the line to the opposite ram eye."):
        for start, end, radius, metal in segments:
            burst.tube("ram_sleeve", point(start), point(end), radius, metal)
        cyl("clevis_pin", .13, .48, pivot, truck.m_steel(), axis="x", verts=14)


def build():
    ochre = mat("livery_body", "D7A12F", .56, .17)
    gold = mat("livery_trim", "F4BA49", .49, .22)
    liner = mat("bed_manganese", "77736C", .66, .37)
    chrome = mat("ram_chrome", "CAD0D2", .23, .62)
    cab_front = -4.40
    truck.fleet_cab(cab_front, -1.5-cab_front, 2.88, width=2.34)
    # The sensor belongs under the forward eave; its roof housing is inset
    # into the raised deck so the runner can use the entire cab.
    for obj in kit.parts:
        if obj.name in ("sensor_housing", "light_sensor"):
            obj.location.y += .64
            obj.location.z -= .14
        if obj.name.startswith("light_blink") and obj.name.endswith("_roof"):
            obj.location.z += .14
            obj.location.y += .46
    kit.hull_box("sensor_brow", (2.04,.16,.42), (0,2.80,-4.20))
    truck.solid_box("cab_deck", (2.40, .22, 3.0), (0, 2.99, -3), truck.m_cab(), .055)
    for x in (-.68,.68):
        box("back_panel", (.91,1.05,.036), (x,2.30,-1.493), truck.m_dark(), .045)
        for y in (2.05,2.24,2.43,2.62):
            box("cab_vent", (.75,.078,.045), (x,y,-1.465), truck.m_cab(), .013)
    kit.top("cab", -1.20, 1.20, -4.5, -1.5, 3.1)
    box("light_strobe", (.84, .084, .12), (0, 3.135, -1.58), burst.amber(), .031)
    burst.floor_plate("light_climb", [(-.39,-4.10),(0,-4.46),(.39,-4.10),
                      (.17,-4.10),(.17,-3.92),(-.17,-3.92),(-.17,-4.10)], 3.106, burst.amber())
    axles = [-3.78, 2.04, 3.55]
    truck.running_gear(axles, 1.015, radius=.54)
    # Tuck the leading sweep of the front mudguards behind the new 9 m
    # bumper. The suspension points, tyres and wheel track keep their sizes.
    for front_arch in (o for o in kit.parts if o.name.startswith("arch0")):
        for vertex in front_arch.data.vertices:
            ahead = vertex.co.y + axles[0]
            if ahead > 0:
                vertex.co.y -= .20 * ahead
    kit.hull_info(13500, (0, 1.11, .24), 1.015, axles[0], axles[-1])
    truck.solid_box("chassis", (2.25, .50, 5.86), (0, .72, 1.43), truck.m_dark(), .05)
    for side in (-1, 1):
        x = side * .80
        truck.solid_box("frame_rail_" + str(side), (.19,.34,5.70), (x,1.12,1.42), truck.m_cab(), .024)
        box("frame_flange", (.27,.055,5.70), (x,1.275,1.42), truck.m_steel(), .009)
    for i, z in enumerate((-1.21, .60, 2.09, 4.13)):
        truck.solid_box(f"frame_tie_{i}", (1.68,.20,.18), (0,1.05,z), truck.m_cab(), .016)
    truck.fleet_rear(4.45, 2.28, .84, blink_y=.92)
    # Repack the fleet lenses in a wide, low cluster between flap and guard.
    for obj in kit.parts:
        side = -1 if obj.location.x < 0 else 1
        if obj.name.startswith("lamp_housing"):
            obj.scale.x, obj.scale.z = 2.1, .43
            obj.location.x, obj.location.z = side*.92, .851
        elif obj.name.startswith(("light_tail_","light_brake_")):
            brake = obj.name.startswith("light_brake_")
            obj.scale.x, obj.scale.z = (1.65 if brake else .72), .34
            obj.location.x, obj.location.z = side*(.92 if brake else .738), .851
        elif obj.name.startswith("light_blink_") and obj.name.endswith("_rear"):
            obj.scale.x = .50
            obj.location.x, obj.location.z = side*1.104, .851
    truck.side_markers((-.97, .54, 3.96), 1.14, 1.13)
    for side in (-1, 1):
        box("toolbox", (.12,.57,1.78), (side*1.115,.88,-.34), truck.m_cab(), .06)
        box("service_latch", (.024,.07,.20), (side*1.18,1.02,-.27), chrome, .01)
    truck.solid_box("ram_saddle", (.44,.24,1.34), (0,1.077,1.20), truck.m_cab(), .035)
    hydraulic("ram_outer", FOOT, EYE, [(0,1.41,.147,truck.m_dark()), (1.28,1.43,.17,ochre)])
    with kit.moving("bed", HINGE, "rotate", (1,0,0), [0,35], "Rear hinge. Tip 30 degrees; kick 35."):
        truck.solid_box("tray", (2.40,.19,6.0), (0,1.605,1.5), ochre, .036)
        box("floor_liner", (2.39,.016,5.97), (0,1.693,1.5), liner, .008)
        for i in range(13):
            z = .63 + .30*i
            kit.prism("pressed_joint", [(z-.042,1.699),(z-.017,1.714),
                      (z+.014,1.714),(z+.037,1.699)], 2.31,(0,0,0),liner,bevel=0)
        for x in (-1.165, 1.165):
            box("liner_seam", (.033,.014,3.91), (x,1.707,2.49), truck.m_steel(),.004)
        # The side cheeks lie outside the full 2.4 m clear floor.
        wall = [(-1.5,1.65),(-1.23,1.09),(-.96,1.01),(4.29,1.01),
                (4.5,1.17),(4.5,1.88),(4.35,1.97),(-1.36,1.97),(-1.5,1.90)]
        for side in (-1,1):
            x = side*1.228
            truck.solid_profile("cheek_"+str(side), wall, .056, ochre, .02, x)
            cyl("rolled_rim", .046, 5.83, (side*1.25,1.954,1.49), gold,
                axis="z", verts=12, bevel=.006)
            truck.side_beam("bottom_flange", x, -1.05,1.055,4.28,1.055,.09,.094,gold)
            # Wide, folded hat sections throw a shadow along each pressed panel.
            for z in (-1.13,-.30,.54,1.38,2.22,3.06,3.91):
                truck.side_beam("rib_foot",side*1.256,z,1.92,z+.09,1.09,.034,.165,ochre)
                truck.side_beam("rib_crown",side*1.279,z,1.92,z+.09,1.09,.041,.105,gold)
            box("skid", (.18,.16,5.28), (side*.84,1.45,1.40), truck.m_dark(), .025)
            cyl("tail_pin", .10, .10, (side*1.245,1.59,4.37), chrome, verts=12)
            # A folded triangular corner welds the radiused front sill to the tub.
            kit.prism("corner_gusset", [(-1.5,1.51),(-1.16,1.51),(-1.5,1.77)],
                      .30,(side*1.04,0,0),gold,bevel=.014)
        for z in (-.99, .13, 1.25, 2.37, 3.49):
            box("underbed_crossmember", (2.37,.11,.13), (0,1.47,z), ochre, .018)
        box("nose_sill", (2.4,.22,.17), (0,1.66,-1.415), ochre,.052)
        cyl("lip_wear_edge", .044, 2.35, (0,1.729,-1.453), gold,axis="x",verts=14,bevel=.008)
        # Cropped lower corners leave a sightline to each fixed lamp cluster.
        flap = [(-1.18,1.685),(-1.18,1.14),(-1.01,1.01),(1.01,1.01),
                (1.18,1.14),(1.18,1.685)]
        kit.prism("hanging_flap",flap,.10,(0,0,4.37),ochre,axis="z",bevel=.024)
        kit.hull_prism("hanging_flap",flap,.10,center=4.37,axis="z")
        for x in (-1.07,-.54,0,.54,1.07):
            foot = x*.94
            hat = [(foot-.075,1.08),(foot+.075,1.08),(x+.083,1.62),(x-.083,1.62)]
            kit.prism("tailgate_press",hat,.06,(0,0,4.435),gold,axis="z",bevel=.018)
        box("tailgate_heel", (2.08,.095,.14), (0,1.063,4.416), gold, .025)
        for x in (-.88,.88):
            cyl("gate_hinge", .067,.32,(x,1.626,4.429), chrome,axis="x",verts=12,bevel=.009)
            box("hinge_strap", (.14,.21,.072), (x,1.548,4.448), ochre,.017)
        box("launch_insert", (2.396,.012,1.99), (0,1.705,-.50), burst.charcoal(), .005)
        marks = []
        for z in (-1.46,-.86,-.26):
            outline = [(0,z),(1.16,z+.32),(1.16,z+.53),(0,z+.21),
                       (-1.16,z+.53),(-1.16,z+.32)]
            burst.floor_plate("pad_enamel",outline,1.714,gold)
            marks.append(burst.floor_plate("launch_mark",outline,1.720,burst.amber()))
        truck.lamp_group("light_pad", marks)
        kit.top("bed",-1.2,1.2,-1.5,4.5,1.70)
        kit.top("pad",-1.2,1.2,-1.5,.5,1.70)
        # The clevis saddle descends from the floor and carries the upper pin.
        truck.solid_box("upper_clevis", (.49,.18,.43), (0,1.43,2.10), truck.m_steel(),.032)
        hydraulic("ram_inner", EYE, FOOT, [(0,1.42,.096,chrome),(0,.19,.13,truck.m_steel())])


def review_context():
    burst.road_context(van_z=None, length=60)
    burst.roof_witness()
