"""Night Shift timber flatbed, built to the fleet's frozen flatbed.hull.json.

The empty 1.40 m deck and the loaded variant use the same truck. The load in
the sheet is thirteen instances of crate.glb after export, placed as in the
game. Unlike the reference's wide stack, this one has an aisle on each side.

R1 fitted the cab, sensor brow, steel rack, planks, side rails, three axles
and the striped rear guard, then sized the lamps against the rear view.
R2 brought the guard into the roof view, polished the wheel centres, broke
up the broad dark rear plate and fitted the upper cab trim and vented lockers.
R3 split the timber into staggered lengths with worn bevels, fastened each
end down and lit the side tie-downs to trace the empty deck at night.
R4 exposed the two scanner pods, inset amber tabs at the top corners of the
rack and thinned the deck lights to keep the turn signals distinct.
R5 retained some yellow in the dark guard tape after the night check and
simplified the small tie-down fittings repeated along both sides.
"""
import json
import math
from pathlib import Path
from random import Random

import bpy
import kit
import truck
from kit import box, cyl, mat, prism
from props import mesh

MODELS = Path(__file__).resolve().parents[3] / "assets/models"
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -46, 2.086, .96
PLAYER_EYE, PLAYER_LOOK = (2.05, 4.82, 10.56), (0, 1.92, 4.48)
SIDES = ((-1, "l"), (1, "r"))


def cab():
    paint = mat("cab_charcoal", "63676D", .47, .11)
    trim = truck.m_dark()
    amber = mat("lamp_amber", "FF6A06", .3, 0, 3.25)
    # Raked glass continues over both front corners to the blind cab sides.
    shell = [(-4.42, .32), (-6.96, .32), (-7.02, .43), (-7.02, 1.1),
             (-6.71, 2.7), (-6.5, 2.89), (-4.42, 2.89)]
    prism("cab", shell, 2.46, (0, 0, 0), paint, bevel=.075)
    screen = [(-6.956, 1.63), (-6.76, 2.625), (-5.28, 2.625), (-5.28, 1.77),
              (-6.23, 1.77), (-6.52, 1.63)]
    prism("wraparound", screen, 2.505, (0, 0, 0), truck.m_glass(), bevel=.047)
    box("brow", (2.51, .214, .36), (0, 2.719, -6.58), trim, .048)
    box("light_sensor", (1.79, .079, .047), (0, 2.714, -6.77),
        mat("lamp_cyan", "40F0FF", .2, 0, 5), .017)
    with kit.looks_only():
        box("radar", (1.29, .169, .423), (0, 2.954, -6.20), trim, .05)
        for s, _ in SIDES:
            cyl("base", .177, .099, (s*.928, 2.928, -6.19), trim, "y", 12, .008)
            cyl("scanner", .132, .081, (s*.928, 3.003, -6.19), paint, "y", 12, .012)
    for s, _ in SIDES:
        # Deep cladding beneath the wraparound and the flush service hatches
        # break up the cab flanks without opening a door or adding side glass.
        cowl = [(-6.943, 1.62), (-6.913, 1.26), (-6.42, 1.28),
                (-6.2, 1.395), (-4.485, 1.395), (-4.485, 1.75), (-6.22, 1.75), (-6.52, 1.62)]
        prism("cowl", cowl, .084, (s*1.218, 0, 0), paint, bevel=.023)
        box("header", (.103, .211, 2.004), (s*1.194, 2.723, -5.467), paint, .032)
        box("joint", (.024, 1.26, .019), (s*1.227, 2.03, -5.25), trim, 0)
        box("roof_trim", (.081, .05, 1.622), (s*.991, 2.891, -5.223), trim, .018)
        for z in (-4.97, -4.575):
            truck.fastener(s*1.264, 1.485, z, .021)
    box("hatch", (1.534, .033, 1.133), (0, 2.887, -5.227), paint, .011)
    box("cut_line", (2.416, .061, .072), (0, 1.214, -7.004), trim, .013)
    for y in (.826, .915, 1.005):
        box("vane", (1.093, .024, .036), (0, y, -7.044), paint, 0)
    box("bumper", (2.55, .424, .42), (0, .552, -6.87), paint, .053)
    box("bumper_plate", (1.15, .35, .06), (0, .56, -7.078), trim, .019)
    prism("intake", [(-.57, .77), (.57, .77), (.69, 1.086), (-.69, 1.086)],
          .057, (0, 0, -7.022), trim, axis="z", bevel=.023)
    for s, side in SIDES:
        for y in (.431, .678):
            cyl("bolt", .031, .026, (s*.47, y, -7.106), truck.m_steel(), "z", 6, 0)
        box("light_blink_"+side+"_roof", (.192, .087, .056), (s*1.075, 2.72, -6.755), amber, .012)
        box("light_blink_"+side+"_front", (.265, .071, .058), (s*1.009, .475, -7.079), amber, .013)
        for depth, material, name, z in (
                (.09, trim, "bezel", -7.021), (.04, mat("lamp_white", "FFF6E0", .2, 0, 4),
                                            "light_head_"+side, -7.071)):
            k = 1.0 if name == "bezel" else .77
            glass = [(s*(.908+x*k), .94+y*k) for x, y in
                     ((-.292, -.117), (.219, -.1), (.277, .133), (-.207, .09))]
            prism(name, glass, depth, (0, 0, z), material, axis="z", bevel=.014)
        box("step", (.083, .106, .53), (s*1.235, .466, -4.785), truck.m_steel(), .016)


def headboard():
    green = mat("livery_body", "40794B", .53, .22)
    surround = [(-1.3, 1.312), (1.3, 1.312), (1.3, 3.302),
                (1.16, 3.45), (-1.16, 3.45), (-1.3, 3.302)]
    prism("load_stop", surround, .25, (0, 0, -4.25), green, axis="z", bevel=.018)
    box("crown", (2.278, .083, .341), (0, 3.409, -4.237), green, .013)
    for y in (1.51, 2.135, 2.77, 3.31):
        box("transom", (2.398, .102, .328), (0, y, -4.27), green, .014)
    for s, _ in SIDES:
        post = [(s*1.143, 1.33), (s*1.30, 1.33), (s*1.30, 3.30), (s*1.143, 3.45)]
        prism("jamb", post, .36, (0, 0, -4.22), green, axis="z", bevel=.016)
        box("rib", (.081, 1.95, .35), (s*.732, 2.355, -4.228), green, .01)
        box("inset", (.273, .075, .022), (s*.941, 3.31, -4.099), truck.m_dark(), .008)
        box("reflector", (.222, .043, .017), (s*.941, 3.31, -4.087),
            truck.m_amber_marker(), .006)
        for y in (1.54, 2.44, 3.15):
            truck.fastener(s*1.306, y, -4.22, .028)
            cyl("rivet", .033, .021, (s*1.215, y, -4.037), truck.m_steel(), "z", 6, 0)


def planking():
    # Each section has its own tone. Sun-bleached high edges and grime in
    # the joints sit in vertex colours, so the whole bed uses one material.
    timber = mat("deck_timber", "765539", .79)
    tree = timber.node_tree
    colour = tree.nodes.new("ShaderNodeVertexColor")
    colour.layer_name = "grain"
    tree.links.new(colour.outputs["Color"], tree.nodes["Principled BSDF"].inputs["Base Color"])
    rng = Random(33)
    profile = [(-.134, 1.32, .49), (.134, 1.32, .49), (.134, 1.388, .63),
               (.126, 1.40, 1.1), (.109, 1.40, .88), (-.095, 1.40, 1),
               (-.126, 1.40, 1.12), (-.134, 1.388, .64)]
    n = len(profile)
    for i in range(9):
        x = (i-4)*.275
        joint = (-.47, 1.71, 3.89)[i % 3]
        for start, end in ((-4.03, joint-.009), (joint+.009, 6.923)):
            shade = rng.uniform(.82, 1.08)
            verts = [(x+u, y, z) for z in (start, end) for u, y, _ in profile]
            faces = [(k, (k+1)%n, n+(k+1)%n, n+k) for k in range(n)]
            faces += [tuple(range(n)), tuple(reversed(range(n, n*2)))]
            shades = [value*shade*rng.uniform(.93, 1.04) for _ in range(2)
                      for u, y, value in profile]
            for _ in range(3):
                u = x+rng.uniform(-.085, .085)
                z = rng.uniform(start+.44, end-.44)
                width = rng.uniform(.004, .012)
                length = rng.uniform(.14, .4)
                k = len(verts)
                verts.extend([(u, 1.401, z-length), (u-width, 1.401, z),
                              (u, 1.401, z+length), (u+width, 1.401, z+.06)])
                shades.extend([shade, .64, shade, .75])
                faces.append((k, k+1, k+2, k+3))
            board = mesh("board", verts, faces, timber)
            tint = board.data.color_attributes.new(name="grain", type="BYTE_COLOR", domain="POINT")
            for entry, value in zip(tint.data, shades):
                entry.color_srgb = (.55*value, .412*value, .295*value, 1)
            for z in (start+.096, end-.096):
                cyl("coach_bolt", .022, .017, (x, 1.395, z), truck.m_dark(), "y", 6, 0)


def deck():
    rail = truck.m_steel()
    trim = truck.m_dark()
    planking()
    box("bed", (2.59, .28, 11.052), (0, 1.189, 1.49), trim, .019)
    box("saddle", (2.175, .34, .45), (0, 1.177, -4.205), trim, .024)
    for s, _ in SIDES:
        box("cill", (.136, .294, 11.05), (s*1.296, 1.24, 1.49), rail, .02)
        with kit.looks_only():
            box("lip", (.083, .083, 11.044), (s*1.318, 1.566, 1.49), rail, .013)
        for i in range(11):
            z = -3.938 + i*1.086
            cyl("pin", .029, .02, (s*1.387, 1.232, z), trim, "x", 6, 0)
            with kit.looks_only():
                box("stake", (.106, .49, .119), (s*1.336, 1.367, z), rail, .011)
                cyl("pin", .029, .02, (s*1.387, 1.56, z), trim, "x", 6, 0)
        for z in (-3.45, -2.1, -.7, .7, 2.1, 3.5, 4.9, 6.61):
            box("tie", (.142, .028, .318), (s*1.19, 1.397, z), trim, 0)
            box("catch", (.054, .02, .151), (s*1.19, 1.411, z), truck.m_amber_marker(), 0)
        box("girder", (.183, .48, 10.948), (s*.613, .84, 1.45), trim, .024)
        box("battery", (.62, .49, 4.645), (s*.722, .771, .317), trim, .041)
        box("locker", (.576, .607, .996), (s*.995, .682, -3.518), truck.m_cab(), .032)
        for y in (.54, .61, .68):
            box("vent", (.02, .032, .296), (s*1.279, y, -3.335), trim, 0)
        for z in (-3.9, -3.12):
            truck.fastener(s*1.291, .888, z, .031)
        for y in (.414, .888):
            box("bar", (.097, .115, 6.515), (s*1.25, y, .355), rail, .015)
        for z in (-2.834, -1.312, .26, 1.87, 3.57):
            for h in (.414, .888):
                truck.fastener(s*1.304, h, z, .025)
            box("stanchion", (.118, .716, .119), (s*1.155, .7, z), trim, .008)
    truck.side_markers([-2.72, -.53, 1.64, 3.79, 6.68], 1.33, 1.035)


def rear():
    dark = truck.m_dark()
    yellow = mat("guard_yellow", "ECC028", .55, .2, emit=.155)
    box("backplate", (2.582, .796, .362), (0, .737, 6.803), dark, .032)
    box("end_rail", (2.608, .245, .145), (0, 1.268, 6.964), truck.m_steel(), .016)
    box("bumper_beam", (2.59, .223, .214), (0, .412, 6.947), mat("guard_black", "16171A"), .016)
    for i in range(8):
        x = (i-3.5)*.308
        stripe = [(x+u, y) for u, y in ((-.152, .32), (0, .32), (.152, .504), (0, .504))]
        prism("stripe", stripe, .012, (0, 0, 7.056), yellow, axis="z", bevel=0)
    box("recess", (.87, .316, .061), (0, .731, 6.969), truck.m_cab(), .025)
    box("socket", (.43, .089, .039), (0, .746, 7.013), dark, .013)
    for s, side in SIDES:
        x = s*.863
        box("stay", (.117, .631, .097), (s*.478, .827, 7.001), truck.m_cab(), .012)
        for y in (.596, 1.024):
            cyl("stay_bolt", .025, .013, (s*.478, y, 7.052), truck.m_steel(), "z", 6, 0)
        for x0 in (.455, 1.172):
            box("keeper", (.136, .283, .09), (s*x0, 1.264, 7.024), truck.m_cab(), .012)
            for y in (1.184, 1.339):
                cyl("keeper_bolt", .026, .018, (s*x0, y, 7.073), truck.m_steel(), "z", 6, 0)
        box("reflector", (.306, .061, .025), (s*.833, 1.268, 7.037),
            truck.m_amber_marker(), .007)
        box("cluster", (.594, .254, .109), (x, .939, 6.987), truck.m_cab(), .022)
        box("light_tail_"+side, (.512, .139, .045), (x, .945, 7.045),
            mat("lamp_tail", "A61A12", .3, 0, 2), .016)
        box("light_brake_"+side, (.45, .082, .028), (x, .945, 7.075),
            mat("lamp_red", "FF2010", .3, 0, 4), .01)
        box("light_blink_"+side+"_rear", (.112, .148, .124), (s*1.227, .944, 7.033),
            mat("lamp_amber", "FF6A06", .3, 0, 3.25), .014)


def chassis():
    chrome = mat("hub", "A6A8AA", .38, .47)
    mat("rim", "868989", .39, .51)
    mat("tyre", "262528", .86)
    for a in kit.hull["axles"]:
        for s, _ in SIDES:
            kit.wheel(a["group"], s*a["half_track"], a["radius"], a["z"],
                      a["radius"], a["width"], s)
            with kit.running_gear():
                cyl("dust_cap", .159, .026, (s*1.368, .5, a["z"]), chrome, "x", 12, 0)
                for k in range(8):
                    angle = math.tau*k/8
                    cyl("wheel_nut", .029, .03, (s*1.365, .5+.209*math.sin(angle),
                        a["z"]+.209*math.cos(angle)), truck.m_dark(), "x", 6, 0)
    for s, _ in SIDES:
        for z, half_span, paint in ((-5.8, 0, truck.m_cab()), (5.1, .7, truck.m_steel())):
            # The tandem shares one arch between the bed and its pair of tyres.
            top = 1.136 if half_span else 1.262
            path = [(-.695, .34), (-.695, .873), (-.38, top)]
            inner = [(-.56, .34), (-.56, .777), (-.302, 1.043)]
            outline = [(z-half_span+u, y) for u, y in path]
            outline += [(z+half_span-u, y) for u, y in reversed(path)]
            outline += [(z+half_span-u, y) for u, y in inner]
            outline += [(z-half_span+u, y) for u, y in reversed(inner)]
            prism("wheel_arch", outline, .177, (s*1.268, 0, 0), paint, bevel=.013)
        box("mudflap", (.407, .44, .051), (s*1.138, .489, 6.467), truck.m_dark(), 0)


def build():
    kit.hull.update(json.loads((MODELS / "flatbed.hull.json").read_text()))
    # Brighter brushed alloy for the bolted flatbed frame.
    mat("steel", "A9A8A6", .48, .47)
    cab()
    headboard()
    deck()
    rear()
    chassis()


def review_context():
    # Import just once, then link the meshes at their gameplay offsets.
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(MODELS / "crate.glb"))
    meshes = [o for o in set(bpy.data.objects) - before if o.type == "MESH"]
    for source in meshes:
        offset = source.location.copy()
        for i, cargo in enumerate(kit.hull["cargo"]):
            obj = source if i == 0 else source.copy()
            if i:
                bpy.context.collection.objects.link(obj)
            obj.location = offset + kit.g(*cargo["center"])
