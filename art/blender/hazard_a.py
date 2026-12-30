"""Fabricated steel, enamel and optical fittings used on the World 1 machinery."""
import math
import kit


def iron():
    return kit.mat("iron_graphite", "333640", .57, .57)


def rim():
    return kit.mat("machined_steel", "747983", .34, .78)


def black():
    return kit.mat("rubber_black", "202027", .72, .13)


def yellow():
    return kit.mat("safety_enamel", "EAA720", .42, .32)


def hot():
    return kit.mat("warning_vermilion", "FF370E", .31, .06, 3.8)


def solid_box(name, size, center, material, bevel=.035):
    kit.box(name, size, center, material, bevel)
    kit.hull_box(name, size, center)


def solid_prism(name, outline, depth, center, material, axis="z", bevel=.025):
    translation = (0, 0, center) if axis == "z" else (center, 0, 0)
    kit.prism(name, outline, depth, translation, material, axis, bevel)
    kit.hull_prism(name, outline, depth, center, axis)


def bands(x0, x1, y0, y1, z, pitch, shift, material=None, axis="z"):
    """Diagonals clipped to the edges of a vertical panel."""
    material = material or yellow()
    for i in range(-2, math.ceil((x1 - x0 + abs(shift)) / pitch) + 2):
        a = x0 + i * pitch
        outline = [(a, y0), (a + pitch * .52, y0),
                   (a + pitch * .52 + shift, y1), (a + shift, y1)]
        for bound, sign in ((x0, 1), (x1, -1)):
            clipped = []
            for start, end in zip(outline, outline[1:] + outline[:1]):
                inside = sign * (start[0] - bound) >= 0
                if inside:
                    clipped.append(start)
                if inside != (sign * (end[0] - bound) >= 0):
                    t = (bound - start[0]) / (end[0] - start[0])
                    clipped.append((bound, start[1] + (end[1] - start[1]) * t))
            outline = clipped
        # Clipping at a vertex can yield coincident points.
        outline = list(dict.fromkeys(outline))
        if len(outline) >= 3:
            center = (0, 0, z) if axis == "z" else (z, 0, 0)
            kit.prism("enamel_band", outline, .009, center, material, axis, 0)


def bolt(x, y, z, radius=.045, axis="z"):
    kit.cyl("hex_bolt", radius, .022, (x, y, z), rim(), axis, 6, 0, False)


def eye(x, y, z, sign=1, radius=.105):
    for label, r, d, offset, material in (
        ("optic_socket", 1.5, .06, 0, black()), ("optic_rim", 1.12, .04, .035, rim()),
        ("light_sensor", .83, .035, .06, kit.mat("sensor_ice", "32EDFF", .22, .18, 3.4))):
        kit.cyl(label, r * radius, d, (x, y, z + sign * offset), material, "z", 16, .006)


def signal():
    # The studio view clips bright channels. Keep green low enough that the
    # lenses still read red when their emission drives the game's glow.
    return kit.mat("signal_red", "FF160C", .34, .04, 5.2)


def dome(name, x, base, z, radius, height):
    """A ribbed warning lens with a shaded skirt and opposed reflector faces."""
    size = (radius * 1.63, height, radius * 1.63)
    kit.hull_box(name + "_housing", size, (x, base + height / 2, z))

    def turn(label, profile, material):
        return kit.lathe(label, [(t * height, r * radius) for t, r in profile],
                         (x, base, z), material, "y", 20)

    turn("beacon_socket", [(0, .96), (.06, 1), (.18, .95), (.22, .87)], black())
    lens = turn(name, [(.20, .82), (.25, .92), (.33, .95), (.36, .89),
                       (.50, .89), (.53, .94), (.57, .91), (.73, .86),
                       (.80, .82), (.90, .67), (.97, .45), (1, .18)], signal())
    lens.data.materials.append(kit.mat("ruby_glass", "CE170D", .28, .12, 1.5))
    lens.data.materials.append(kit.mat("reflector_hotspot", "FF3015", .28, .0, 7.0))
    for face in lens.data.polygons:
        tier, spoke = divmod(face.index, 20)
        if tier in (0, 2, 4, 10):
            face.material_index = 1
        elif tier in (3, 6, 7) and spoke % 10 in (1, 2, 3):
            face.material_index = 2
