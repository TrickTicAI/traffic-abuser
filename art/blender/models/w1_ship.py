"""Waterline container ship, heading toward -z.
R1 built the flared dark hull, mixed cargo bays, bridge and mast lights.
R2 repaired the pinched transom, split the double-width stacks into real boxes,
stepped the white bridge decks and gave both masts crossarms.
R3 varied stack height by hatch, pressed channels into exposed container
sides and picked out the sheer line above the bow windlasses.
R4 lifted two hatch floods above the stacks and caught more reflected light
on the bridge house after it disappeared beside the tanks at night.
R5 lit six deck masts, the sheer, waterline and navigation stations, opened the
wheelhouse glazing and picked out the upper containers in reflected work light."""

import random
import kit
from props import circuit, mesh
from w1_skyline import Facades, beacon, charcoal, course, halo, steel, tube

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (-76, 34.82, 1.11)
PLAYER_VIEW = (-188, 34.82, 109)


def build():
    kit.no_collision("Moored in the distant harbour outside the course.")
    coal = kit.mat("blue_black_hull", "283B4B", .52, .32)
    red = kit.mat("oxide_boot_topping", "884537", .72, .20)
    cream = kit.mat("bridge_porcelain", "C9CCBF", .65, .12, .10)
    deck = kit.mat("deck_oxide", "815347", .76)
    # Stations run prow to transom. Three successive horizontal strakes rake
    # the stem and flare the hull up to its sheer.
    sections = [(-95, .35, 12), (-89, 5, 11.3), (-78, 12.4, 9.8), (-65, 15, 9.5),
                (53, 15, 9.5), (77, 13.7, 9.8), (91, 10.1, 10), (95, 7.5, 10)]

    def hull_band(name, lower, upper, material):
        pts = []
        for z, r, h in sections:
            for level in (lower, upper):
                y, width, length = [(0, .73, .965), (1.6, .86, .979), (h, 1, 1)][level]
                pts.extend([(-r * width, y, z * length), (r * width, y, z * length)])
        faces = []
        for i in range(len(sections) - 1):
            n = 4 * i
            faces.extend([(n, n + 4, n + 6, n + 2), (n + 1, n + 3, n + 7, n + 5),
                          (n + 2, n + 6, n + 7, n + 3), (n, n + 1, n + 5, n + 4)])
        end = len(pts) - 4
        faces.extend([(0, 2, 3, 1), (end, end + 1, end + 3, end + 2)])
        return mesh(name, pts, faces, material)
    hull_band("waterline", 0, 1, red)
    hull_band("hull", 1, 2, coal)
    colors = [kit.mat("box_" + key, tone, .75, .15, .08) for key, tone in [
        ("red", "954637"), ("petrol", "35696A"), ("marine", "384F6B"),
        ("bone", "A8A394"), ("oxide", "AD6247"), ("ochre", "A48A5E")]]
    tops = {}
    for paint in colors:
        top = paint.copy()
        top.name = paint.name + "_under_flood"
        shader = top.node_tree.nodes["Principled BSDF"]
        rgb = shader.inputs["Base Color"].default_value[:3]
        tint = tuple(min(1, ch*1.3+.035) for ch in rgb)
        shader.inputs["Base Color"].default_value = (*tint, 1)
        shader.inputs["Emission Color"].default_value = (*tint, 1)
        shader.inputs["Emission Strength"].default_value = .32
        tops[paint.name] = top
    rng = random.Random(481)
    for i in range(9):
        z = -65.5 + i * 12.48
        kit.box("hatch_coaming", (25, .8, 12.3), (0, 9.88, z), deck, .15)
        for j in range(10):
            x = (j - 4.5) * 2.47
            layers = (2, 3, 4, 3, 2, 4, 4, 3, 2)[i] - rng.choice((0, 0, 0, 1))
            for layer in range(layers):
                paint = rng.choice(colors)
                box = kit.box("cargo", (2.40, 2.50, 12.04), (x, 11.54 + layer * 2.6, z),
                              paint, 0)
                if layer == layers-1:
                    box.data.materials.append(tops[paint.name])
                    for face in box.data.polygons:
                        if face.normal.z > .9:
                            face.material_index = 1
                if j in (0, 9):
                    side = -1 if j == 0 else 1
                    points = []
                    for dz in (-4.8, -3.3, -1.8, -.3, 1.2, 2.7, 4.2):
                        points.extend([(x + side * 1.207, yy, z + dz + dd)
                                       for dd, yy in ((0, 10.42 + 2.6 * layer), (.12, 10.42 + 2.6 * layer),
                                                      (.12, 12.65 + 2.6 * layer), (0, 12.65 + 2.6 * layer))])
                    mesh("pressed_flute", points, [tuple(range(n, n + 4)) for n in range(0, len(points), 4)],
                         kit.mat("cargo_rib_shadow", "383B3C", .8))
    for side in (-1, 1):
        tube("sheer_strake", [(side * r, h - .38, z) for z, r, h in sections], .18, steel(), 5)
        kit.cyl("bow_windlass", 1.1, 2.3, (side * 3, 11.5, -79), charcoal(), "x", 12, .08)
    kit.box("house", (17, 4.5, 11), (0, 11.75, 59), cream, .35)
    windows = Facades("wheelhouse")
    for j in range(2):
        y = 14 + j * 2.8
        windows.storeys(0, 59, 16, 10, .7, y, y + 2.45, offset=5 * j, body=cream)
        course("deckhead", 0, 59, 18.2, 12, 1., y + 2.4, y + 2.83, cream)
    kit.box("bridge_wings", (26, 1.25, 10), (0, 20.15, 58), cream, .25)
    windows.storeys(0, 58, 22, 9, .9, 20.75, 23.15, body=cream)
    course("bridge_brow", 0, 58, 23.6, 10.4, 1.1, 23.15, 23.8, cream)
    windows.finish()
    kit.box("funnel", (6.5, 11.4, 6.2), (0, 15.45, 73), red, .85)
    for side in (-1, 1):
        kit.box("stack_fairing", (.8, 8.8, 4.1), (side * 3.13, 15.5, 73), cream, .24)
    kit.box("funnel_cap", (6.6, 1.6, 6.4), (0, 21.2, 73), coal, .45)
    beacon("bridge", 0, 23.8, 58, 6.1)
    beacon("fore", 0, 11, -84, 7, .56)
    kit.box("foreyard", (7.2, .42, .42), (0, 16, -84), steel(), .06)
    kit.box("radar_yard", (8, .45, .6), (0, 28.3, 58), cream, .08)
    white = kit.mat("quay_flood", "FFF1D8", .25, emit=4.2)
    for key, x, z, top in (("0", -11, -66, 22), ("hatch_0", 6, -48, 24.8), ("1", -10, -26, 22.6),
                           ("2", 10, -4, 24.4), ("hatch_1", -8, 20, 24.2), ("3", 11, 43, 22.1)):
        kit.cyl("flood_mast", .27, top-9.65, (x, (top+9.65)/2, z), cream, "y", 8, 0)
        kit.box("flood_crossarm", (3.6, .44, .56), (x, top, z), cream, .05)
        for side, label in ((-1, "p"), (1, "s")):
            kit.box(f"light_flood_{key}_{label}", (1.46, .65, 1.15), (x+side*.98, top-.28, z), white, .11)
        halo("fx_glow_flood_"+key, (x, top-.22, z), 4.2, "FFF1D8")
    amber = kit.mat("deck_amber", "FFB051", .32, emit=2.4)
    edge_lamps = [kit.box("deck_lantern", (.48, .42, 1.06), (side*14.8, 9.93, z), amber, 0)
                  for side in (-1, 1) for z in range(-63, 54, 7)]
    circuit("light_strip_deck", edge_lamps)
    reflected = kit.mat("waterline_amber", "BD774D", .55, emit=.6)
    circuit("light_strip_waterline",
            [tube("waterline_stripe", [(side*(r*.86+.11), 1.62, z*.979) for z, r, h in sections],
                  .19, reflected, 5) for side in (-1, 1)])
    for side, label, tint in ((-1, "port", "FF3438"), (1, "starboard", "38F58B")):
        kit.cyl("light_beacon_"+label, .55, .8, (side*12.2, 21.07, 58), kit.mat("nav_"+label, tint, .3, emit=3.2),
                "y", 10, .04)
        halo("fx_glow_nav_"+label, (side*12.2, 21.07, 58), 2.6, tint)
    kit.cyl("light_beacon_masthead", .46, .72, (0, 29.55, 58), white, "y", 10, 0)
    halo("fx_glow_masthead", (0, 29.55, 58), 2.6, "FFF1D8")
