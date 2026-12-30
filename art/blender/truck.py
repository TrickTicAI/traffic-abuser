"""Parts shared by every Traffic Abuser vehicle, following the approved
reference sheets (art/inputs/ref-*.png): a blunt charcoal driverless cab with
a wraparound dark windscreen and a cyan sensor bar, white headlights, amber
corner blinkers, red tail and brake lamps, chunky wheels and a yellow-and-black
underride guard. Godot coordinates: front -z, origin on the road."""

import math
import kit
from kit import box, cyl, mat, prism

CHARCOAL = "5A5F67"


def m_cab():
    return mat("cab_charcoal", CHARCOAL, 0.5, 0.0)


def m_dark():
    return mat("trim_dark", "1C1E22", 0.7, 0.2)


def m_glass():
    return mat("glass", "1A2230", 0.05, 0.7)


def m_steel():
    return mat("steel", "6E747C", 0.4, 0.75)


def m_amber_marker():
    return mat("marker_amber", "FF7A08", 0.4, 0, emit=2.5)


def cab(zf, depth, h, w=2.4, roof_drop=0.0, nose=0.32):
    """Cab body from zf (front) back by depth, height h. Returns the roof top y."""
    zb = zf + depth
    bottom = 0.42
    # Side profile: bumper, a near-vertical grille, a raked windscreen and a rounded roof.
    outline = [
        (zb, bottom), (zf + 0.12, bottom), (zf, bottom + 0.12), (zf, 1.05),
        (zf + 0.06, 1.2), (zf + nose, h - 0.22), (zf + nose + 0.16, h - 0.04), (zf + nose + 0.34, h),
        (zb, h),
    ]
    prism("cab", outline, w, (0, 0, 0), m_cab(), axis="x", bevel=0.11)
    # Windscreen: a dark slab laid on the raked face, wrapping round onto the sides.
    a, b = (zf + 0.06, 1.2), (zf + nose, h - 0.22)
    length = math.hypot(b[0] - a[0], b[1] - a[1])
    angle = math.atan2(b[0] - a[0], b[1] - a[1])
    mid = ((a[0] + b[0]) / 2 - 0.03 * math.cos(angle), (a[1] + b[1]) / 2 + 0.03 * math.sin(angle))
    box("windscreen", (w - 0.12, length * 0.94, 0.06), (0, mid[1], mid[0]), m_glass(), 0.02, rot=(angle, 0, 0))
    for sx in (-1, 1):
        # Side glass: the wraparound continues along the upper cab side.
        side = [(zf + nose + 0.05, h - 0.25), (zf + 0.12, 1.25), (zf + depth * 0.62, 1.25), (zf + depth * 0.62, h - 0.25)]
        prism(f"sideglass{sx}", side, 0.03, (sx * (w / 2 + 0.005), 0, 0), m_glass(), axis="x", bevel=0.0)
        # Lower dark trim and a step.
        box(f"cabskirt{sx}", (0.04, 0.32, depth - 0.2), (sx * (w / 2 + 0.01), 0.62, zf + depth / 2 + 0.05), m_dark(), 0.01)
    # Grille and bumper.
    box("bumper", (w + 0.04, 0.34, 0.24), (0, 0.55, zf + 0.06), m_dark(), 0.05)
    box("grille", (w * 0.55, 0.26, 0.04), (0, 0.9, zf - 0.005), m_dark(), 0.01)
    box("crease", (w + 0.01, 0.05, 0.03), (0, 1.12, zf + 0.05), m_dark(), 0.0)
    for sx in (-1, 1):
        box(f"headpod{sx}", (0.56, 0.26, 0.1), (sx * (w / 2 - 0.36), 0.92, zf + 0.01), m_dark(), 0.04)
        box(f"light_head_{'l' if sx < 0 else 'r'}", (0.42, 0.14, 0.05), (sx * (w / 2 - 0.36), 0.92, zf - 0.02), mat("lamp_white", "FFF6E0", 0.2, 0, 4), 0)
        box(f"light_blink_{'l' if sx < 0 else 'r'}_front", (0.16, 0.16, 0.08), (sx * (w / 2 - 0.08), 0.6, zf - 0.03), mat("lamp_amber", "FF8A10", 0.3, 0, 4), 0)
        box(f"light_blink_{'l' if sx < 0 else 'r'}_roof", (0.18, 0.12, 0.14), (sx * (w / 2 - 0.12), h + 0.08, zf + nose + 0.45), mat("lamp_amber", "FF8A10", 0.3, 0, 4), 0)
    # The sensor housing and its cyan bar that marks every driverless vehicle.
    box("sensor_housing", (w - 0.3, 0.16, 0.42), (0, h + 0.06, zf + nose + 0.5), m_dark(), 0.05)
    box("light_sensor", (w - 0.7, 0.08, 0.06), (0, h + 0.08, zf + nose + 0.28), mat("lamp_cyan", "40F0FF", 0.2, 0, 5), 0.02)
    return h


def wheels(zs, x, radius=0.5, width=0.36, arch=True, arch_color=None):
    for i, z in enumerate(zs):
        for sx in (-1, 1):
            kit.wheel(f"w{i}{sx}", sx * x, radius, z, radius, width, side=sx)
            if arch:
                # A chunky angular arch frame over each wheel, in cab colour (as on the reference).
                r1, r2 = radius + 0.1, radius + 0.26
                angles = [math.pi * k / 4 for k in range(5)]
                inner = [(z + math.cos(a) * r1 / math.cos(math.pi / 8), radius + math.sin(a) * r1 / math.cos(math.pi / 8)) for a in angles]
                outer = [(z + math.cos(a) * r2 / math.cos(math.pi / 8), radius + math.sin(a) * r2 / math.cos(math.pi / 8)) for a in reversed(angles)]
                inner = [(a, max(b, 0.35)) for a, b in inner]
                outer = [(a, max(b, 0.35)) for a, b in outer]
                prism(f"arch{i}{sx}", inner + outer, 0.16, (sx * (x + 0.16), 0, 0), arch_color or m_cab(), axis="x", bevel=0.02)


def guard(zb, top, w=2.4):
    """Underride guard bar; its box matches the game's collision exactly (0.2 m to top, 0.18 m deep)."""
    h = top - 0.2
    yellow = mat("guard_yellow", "E8B320", 0.55, 0.2)
    black = mat("guard_black", "16171A", 0.6)
    box("guard", (w, h, 0.18), (0, 0.2 + h / 2, zb - 0.09), black, 0.02)
    n = 11
    for i in range(n):
        x0 = -w / 2 + (i + 0.5) * w / n


        box(f"stripe{i}", (w / n * 0.45, h * 0.9, 0.02), (x0, 0.2 + h / 2, zb + 0.005), yellow, 0.0, rot=(0, 0, 0.6))


def tail(zb, w=2.5, y=1.0, blink_y=None):
    """Tail lamps: an always-lit dim red lamp, a bright brake lamp the game
    switches on while braking, and amber blinkers above them."""
    red_dim = mat("lamp_tail", "801010", 0.3, 0, 2)
    red = mat("lamp_red", "FF2010", 0.3, 0, 4)
    amber = mat("lamp_amber", "FF8A10", 0.3, 0, 4)
    for sx in (-1, 1):
        s = "l" if sx < 0 else "r"
        x = sx * (w / 2 - 0.13)
        box(f"lamp_housing{sx}", (0.22, 0.56, 0.06), (x, y, zb + 0.01), m_dark(), 0.02)
        box(f"light_tail_{s}", (0.14, 0.44, 0.05), (x, y, zb + 0.03), red_dim, 0)
        box(f"light_brake_{s}", (0.15, 0.46, 0.06), (x, y, zb + 0.05), red, 0)
        box(f"light_blink_{s}_rear", (0.16, 0.16, 0.07), (sx * (w / 2 - 0.13), blink_y or (y + 0.4), zb + 0.04), amber, 0.01)


def side_markers(zs, x, y=0.75):
    for i, z in enumerate(zs):
        for sx in (-1, 1):
            box(f"marker{i}{sx}", (0.04, 0.07, 0.16), (sx * x, y, z), m_amber_marker(), 0.0)
def solid_box(name, size, center, material, bevel=0.035):
    box(name, size, center, material, bevel)
    kit.hull_box(name, size, center)


def solid_profile(name, outline, width, material, bevel=0.035, x=0):
    prism(name, outline, width, (x, 0, 0), material, axis="x", bevel=bevel)
    kit.hull_prism(name, outline, width, center=x)


def fleet_cab(zf, depth, height, width=2.36, nose=0.34, walkable=False):
    """Build the approved cab; follow the bumper and windscreen with its hull."""
    cab(zf, depth, height, width, nose=nose)
    back = zf + depth
    outline = [(back, 0.42), (zf + 0.1, 0.42), (zf, 0.54), (zf, 1.05),
               (zf + nose, height - 0.22), (zf + nose + 0.15, height - 0.04),
               (zf + nose + 0.34, height), (back, height)]
    kit.hull_prism("cab_shell", outline, width)
    if walkable:
        # The driverless sensor pod occupies the first strip of roof.
        kit.top("cab", -width / 2 + 0.06, width / 2 - 0.06, zf + nose + 0.75, back, height)
    box("bumper_insert", (width * 0.58, 0.085, 0.065), (0, 0.59, zf - 0.06), m_steel(), 0.02)
    for side in (-1, 1):
        box("cab_step", (0.10, 0.085, 0.47), (side * (width / 2 + 0.01), 0.61, back - 0.33),
            m_steel(), 0.018)
    for i in range(3):
        box("grille_blade", (width * 0.49, 0.022, 0.03),
            (0, 0.81 + i * 0.07, zf - 0.024), m_cab(), 0)
    for side in (-1, 1):
        box("service_handle", (0.035, 0.045, 0.20),
            (side * (width / 2 + 0.018), 1.16, back - 0.34), m_dark(), 0.009)


def running_gear(axles, track, radius=0.53, color=None):
    # Wheels and arches follow the fleet's ray-cast suspension.
    with kit.running_gear():
        wheels(axles, track, radius=radius, arch_color=color)
        for z in axles:
            for side in (-1, 1):
                x = side * (track + 0.216)
                for i in range(6):
                    angle = i * math.tau / 6
                    fastener(x, radius + radius * 0.40 * math.sin(angle),
                             z + radius * 0.40 * math.cos(angle), radius * 0.054)


def fleet_rear(z, width, lamp_y, guard_top=0.69, blink_y=None):
    guard(z, guard_top, width)
    # The visual guard extends to 0.20; leave the required road clearance.
    bottom = 0.31
    kit.hull_box("guard", (width, guard_top - bottom, 0.18),
                 (0, (guard_top + bottom) / 2, z - 0.09))
    tail(z - 0.04, width, lamp_y, blink_y)


def slope_strip(name, x, width, z0, z1, y0, y1, thickness, material):
    """Top face joins the two given heights, useful for edge paint and treads."""
    outline = [(z0, y0 - thickness), (z1, y1 - thickness), (z1, y1), (z0, y0)]
    prism(name, outline, width, (x, 0, 0), material, axis="x", bevel=0)


def chevron(name, width, tip_z, run, stroke, surface, material):
    """A forward arrow marking formed from two wings on one pitched plane."""
    pitch = math.atan2(surface(tip_z) - surface(tip_z + 1), 1)
    for side in (-1, 1):
        far = run / math.cos(pitch)
        thick = stroke / math.cos(pitch)
        tip = [(0, 0), (side * width / 2, far), (side * width / 2, far + thick), (0, thick)]
        wing = prism(name, tip, 0.005, (0, surface(tip_z) + 0.007, tip_z),
                     material, axis="z", bevel=0)
        wing.rotation_euler.x = math.pi / 2 + pitch

def side_beam(name, x, z0, y0, z1, y1, depth, breadth, material):
    length = math.hypot(z1 - z0, y1 - y0)
    pitch = math.atan2(y0 - y1, z1 - z0)
    return box(name, (depth, breadth, length), (x, (y0 + y1) / 2, (z0 + z1) / 2),
               material, min(0.016, breadth / 4), rot=(pitch, 0, 0))


def fastener(x, y, z, radius=0.045):
    cyl("hex_bolt", radius, 0.027, (x, y, z), m_steel(), axis="x", verts=6, bevel=0)

def lamp_group(name, objects):
    """Several faces/materials switched by the game as one named lamp."""
    import bpy
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
        kit.parts.remove(obj)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    lamp = bpy.context.view_layer.objects.active
    lamp.name = name
    kit.parts.append(lamp)
    return lamp

