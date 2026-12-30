"""Night Shift box van, built from the approved batch 1 ref-van.

R1. Fit the raked cab, folded sides, shutter and two walkable roofs to the
frozen seven-metre van. Keep the lamp groups separate for FleetLights.
R2. Give each roof sheet a perimeter fixing, seat the shutter in guide
rails, curl the grab bar down and bring the indicators round the corners.
R3. Frame the windscreen and lamps, bring out the wheel hardware and skirt
panels and wrap the red lenses onto the sides. Use the workshop's shared
support for the original chassis closures under the van.
R4. Turn the trailing end of the rear arch up into the quarter panel,
leaving the original low corner clear above the guard. Recess the rear
lamps and use low hexagonal crowns for the rivets.
R5. Bring the wheel liner back down behind the tyre before the upsweep.
Set off the livery fasteners against the ivory paint and darken the lugs.
"""

import json
import math
from pathlib import Path

import kit
import truck
from kit import box, cyl, mat, prism

FRONT, BACK = -1.60, 3.50
MID = (FRONT + BACK) / 2
TOP = 3.20
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -45, 3.17, 1.08
PLAYER_VIEW = (1.68, 4.82, 6.55)
SIDES = [(-1, "l"), (1, "r")]


def plate(name, width, height, thickness, centre, paint, cut, axis="z"):
    """Pressed panel with clipped corners, in the rear or side plane."""
    w, h = width / 2, height / 2
    outline = [(-w + cut, -h), (w - cut, -h), (w, -h + cut), (w, h - cut),
               (w - cut, h), (-w + cut, h), (-w, h - cut), (-w, -h + cut)]
    prism(name, outline, thickness, centre, paint, axis=axis, bevel=0)


def bolt(at, axis="z", radius=0.024, black=False):
    # A shallow six-sided head without a cylindrical shank. The outer tip
    # points away from the van on either side.
    r1, r2 = (0, radius) if axis == "x" and at[0] < 0 else (radius, 0)
    finish = truck.m_dark() if black else truck.m_steel()
    cyl("rivet", r1, 0.016, at, finish, axis=axis, verts=6, bevel=0,
        smooth=False, radius2=r2)


def cab(amber):
    paint, seal, steel = truck.m_cab(), truck.m_dark(), truck.m_steel()
    white = mat("lamp_white", "FFF6E0", 0.2, 0, 4)
    cyan = mat("lamp_cyan", "40F0FF", 0.2, 0, 5)
    shell = [(-1.60, 0.39), (-3.41, 0.39), (-3.52, 0.49), (-3.52, 1.10),
             (-3.20, 2.32), (-3.00, 2.50), (-1.60, 2.50)]
    prism("cab", shell, 2.40, (0, 0, 0), paint, bevel=0.083)
    # A single piece of glass wraps round the chamfered A pillars.
    glass = [(-3.545, 1.19), (-3.25, 2.31), (-2.18, 2.31),
             (-2.30, 1.41), (-2.51, 1.19)]
    visor = prism("visor", glass, 2.46, (0, 0, 0), mat("glass", "2C3747", 0.2, 0.36), bevel=0.11)
    visor.modifiers["bevel"].segments = 2
    lip = [(-3.54, 1.175), (-3.52, 1.238), (-2.49, 1.238), (-2.36, 1.32),
           (-1.65, 1.32), (-1.65, 1.27), (-2.38, 1.27), (-2.51, 1.175)]
    prism("windscreen_seal", lip, 2.436, (0, 0, 0), seal, bevel=0.009)
    box("bumper", (2.44, 0.41, 0.36), (0, 0.555, -3.39), paint, 0.065)
    plate("access_seal", 1.223, 0.37, 0.024, (0, 0.55, -3.564), seal, 0.067)
    plate("access", 1.19, 0.34, 0.046, (0, 0.55, -3.57), paint, 0.065)
    plate("nose", 1.24, 0.48, 0.06, (0, 0.96, -3.50), seal, 0.07)
    plate("nose_lid", 1.19, 0.44, 0.055, (0, 0.96, -3.512), paint, 0.07)
    for side, tag in SIDES:
        plate("cab_seam", 0.436, 0.96, 0.022, (side * 1.20, 1.791, -1.885), seal, 0.026, "x")
        plate("cab_return", 0.396, 0.925, 0.02, (side * 1.208, 1.794, -1.885), paint, 0.021, "x")
        x = side * 0.866
        plate("headlamp_frame", 0.616, 0.353, 0.086, (x, 0.886, -3.514), steel, 0.075)
        plate("headlamp_well", 0.567, 0.303, 0.044, (x, 0.886, -3.555), seal, 0.063)
        plate("light_head_" + tag, 0.409, 0.162, 0.039, (x, 0.885, -3.58), white, 0.034)
        box("signal_frame", (0.386, 0.183, 0.18), (side * 1.04, 0.567, -3.494), seal, 0.027)
        box("light_blink_" + tag + "_front", (0.167, 0.113, 0.114),
            (side * 1.148, 0.567, -3.54), amber, 0.012)
        for y, z in [(0.45, -3.594), (0.65, -3.594), (1.10, -3.54)]:
            bolt((side * 0.505, y, z))
    # The housing sits in the frozen sensor_bar decoration region. The cyan
    # strip and amber corner lenses stay individually switchable.
    with kit.looks_only():
        box("scanner", (2.345, 0.18, 0.45), (0, 2.54, -2.692), seal, 0.045)
        box("visor_cap", (1.81, 0.065, 0.42), (0, 2.615, -2.70), paint, 0.024)
        box("light_sensor", (1.725, 0.082, 0.053), (0, 2.551, -2.918), cyan, 0.017)
        for side, tag in SIDES:
            box("corner_pod", (0.28, 0.157, 0.468), (side * 1.05, 2.542, -2.703), paint, 0.032)
            box("light_blink_" + tag + "_roof", (0.13, 0.094, 0.055),
                (side * 1.06, 2.551, -2.92), amber, 0.014)


def chassis(axles):
    dark, paint = truck.m_dark(), truck.m_cab()
    box("chassis", (2.34, 0.41, 5.02), (0, 0.68, 0.92), dark, 0.025)
    for side, _ in SIDES:
        box("rail", (0.22, 0.22, 4.98), (side * 0.72, 0.43, 0.97), dark, 0.02)
        box("skirt", (0.115, 0.46, 3.305), (side * 1.17, 0.58, 0.01), dark, 0.015)
        for i in range(4):
            z = -1.20 + i * 0.80
            box("battery_cover", (0.16, 0.42, 0.793), (side * 1.175, 0.592, z), paint, 0.028)
            for y in (0.449, 0.726):
                bolt((side * 1.257, y, z + 0.319), "x", 0.021)
        for z in (-1.20, 1.20):
            box("side_marker_seal", (0.035, 0.124, 0.25), (side * 1.26, 0.553, z), dark, 0.012)
            box("side_marker", (0.02, 0.078, 0.177), (side * 1.28, 0.553, z), truck.m_amber_marker(), 0)
        box("quarter", (0.13, 0.316, 0.47), (side * 1.18, 0.688, 3.235), paint, 0.035)

    # Set the van's wheel finishes before kit.wheel requests these materials.
    mat("tyre", "262628", 0.89)
    mat("hub", "686B72", 0.45, 0.59)
    mat("rim", "414248", 0.42, 0.46)
    for axle in axles:
        z, r = axle["z"], axle["radius"]
        for side, _ in SIDES:
            kit.wheel("wheel", side * axle["half_track"], r, z, r, axle["width"], side)
            # Squared-off fold follows the angular guard in the side elevation.
            # The rearmost skirt stops short of the suspended guard.
            heel = 0.53 if axle["group"] == "rear" else 0.37
            well = [(-0.62, 0.37), (-0.62, 0.82), (-0.34, 1.135),
                    (0.34, 1.135), (0.62, 0.82), (0.62, heel)]
            if axle["group"] == "rear":
                well.append((0.51, 0.37))
            outside = [(-0.71, 0.37), (-0.71, 0.84), (-0.38, 1.20),
                       (0.38, 1.20), (0.71, 0.84), (0.71, heel)]
            inside = [(-0.55, 0.37), (-0.55, 0.77), (-0.29, 1.045),
                      (0.29, 1.045), (0.55, 0.77), (0.55, heel)]
            prism("liner", well, 0.13, (side * 1.204, 0, z), dark, bevel=0)
            prism("arch", outside + inside[::-1], 0.17, (side * 1.257, 0, z), paint, bevel=0.028)
            with kit.running_gear():
                cyl("hub_cover", 0.151, 0.045, (side * 1.35, r, z), truck.m_steel(),
                    axis="x", verts=12, bevel=0)
                for k in range(6):
                    a = k * math.tau / 6
                    bolt((side * 1.33, r + 0.21 * math.sin(a), z + 0.21 * math.cos(a)), "x", 0.034, black=True)


def body(post):
    shell = mat("livery_body", "D7D1C5", 0.6, 0.08)
    panel = mat("livery_panel", "E5E0D7", 0.54, 0.07)
    box("box", (2.39, 2.30, 4.995), (0, 1.965, 0.9275), shell, 0.026)
    for i in range(9):
        box("front_flute", (0.083, 0.57, 0.043), ((i - 4) * 0.247, 2.773, -1.5785), shell, 0)
    for side, _ in SIDES:
        # Each vertical rib is a folded strip with sloping returns.
        for i in range(21):
            section = [(side * 1.19, -0.072), (side * 1.226, -0.041),
                       (side * 1.226, 0.041), (side * 1.19, 0.072)]
            rib = prism("rib", section, 2.20, (0, 1.977, MID + (i - 10) * 0.228),
                        shell, axis="z", bevel=0)
            rib.rotation_euler.x = math.pi / 2
        plate("panel_border", 4.20, 1.22, 0.044, (side * 1.226, 2.145, MID), post, 0.086, "x")
        plate("blank_livery", 4.16, 1.18, 0.024, (side * 1.25, 2.145, MID), panel, 0.078, "x")
        for z in (MID - 1.975, MID, MID + 1.975):
            for y in (1.635, 2.655):
                bolt((side * 1.266, y, z), "x", 0.031, black=True)
        box("sill", (0.10, 0.14, 5.05), (side * 1.20, 0.875, MID), post, 0.012)
        for z in (-1.36, -0.33, 0.70, 1.73, 3.20):
            bolt((side * 1.252, 0.873, z), "x")
        for z in (-1.51, 3.41):
            box("corner", (0.135, 2.21, 0.18), (side * 1.18, 1.972, z), post, 0.019)


def roof():
    orange = mat("livery_trim", "EC6A1B", 0.47, 0.16)
    deck = mat("roof", "55565E", 0.70, 0.26)
    box("roof_pan", (2.48, 0.124, 5.085), (0, TOP - 0.08, MID), truck.m_dark(), 0.01)
    for i in range(6):
        z = MID + (i - 2.5) * 0.81
        box("roof_sheet", (2.204, 0.052, 0.787), (0, TOP - 0.026, z), deck, 0.009)
        for side, _ in SIDES:
            for end in (-1, 1):
                bolt((side * 1.027, TOP, z + end * 0.325), "y", 0.032)
    for side, _ in SIDES:
        box("edging", (0.14, 0.15, 4.91), (side * 1.193, TOP - 0.075, MID), orange, 0.015)
        for i in range(5):
            bolt((side * 1.267, TOP - 0.074, MID + (i - 2) * 0.81), "x", 0.03, black=True)
    for z in (FRONT + 0.055, BACK - 0.055):
        box("header", (2.54, 0.15, 0.11), (0, TOP - 0.075, z), orange, 0.016)
    for x in (-1.101, -0.56, 0, 0.56, 1.101):
        bolt((x, TOP - 0.077, BACK + 0.004), radius=0.03, black=True)


def rear(post, amber):
    dark, steel = truck.m_dark(), truck.m_steel()
    line = mat("door_line", "696564", 0.62, 0.3)
    door = mat("door", "D9D4C9", 0.53, 0.28)
    box("shutter_well", (2.25, 2.30, 0.073), (0, 1.912, 3.444), line, 0.013)
    for i in range(15):
        box("shutter", (2.036, 0.135, 0.043), (0, 0.886 + i * 0.147, 3.483), door, 0.008)
    box("top_gasket", (2.048, 0.05, 0.059), (0, 3.024, 3.489), dark, 0.007)
    box("kick_plate", (1.99, 0.169, 0.036), (0, 0.886, 3.508), post, 0.011)
    for x in (-0.901, 0, 0.901):
        bolt((x, 0.882, 3.529), radius=0.031)
    for side, tag in SIDES:
        x = side * 1.131
        box("track", (0.25, 2.32, 0.132), (x, 1.904, 3.462), post, 0.018)
        box("track_gasket", (0.052, 2.235, 0.035), (side * 1.001, 1.912, 3.506), line, 0.006)
        box("track_lip", (0.118, 2.25, 0.05), (side * 1.055, 1.905, 3.524), door, 0.008)
        for y in (1.308, 2.962):
            bolt((side * 1.058, y, 3.553))
        for y in (1.308, 2.705):
            bolt((side * 1.197, y, 3.532))
        box("tail_socket", (0.27, 0.466, 0.196), (side * 1.153, 1.002, 3.454), dark, 0.027)
        box("light_tail_" + tag, (0.153, 0.34, 0.12), (side * 1.219, 1.002, 3.503),
            mat("lamp_tail", "801010", 0.3, 0, 2), 0.011)
        box("light_brake_" + tag, (0.134, 0.273, 0.10), (side * 1.236, 1.002, 3.526),
            mat("lamp_red", "FF2010", 0.3, 0, 4), 0.011)
        box("blinker_seal", (0.171, 0.235, 0.153), (side * 1.203, 2.922, 3.463), dark, 0.015)
        box("light_blink_" + tag + "_rear", (0.128, 0.155, 0.114),
            (side * 1.232, 2.922, 3.497), amber, 0.014)
        cyl("socket", 0.058, 0.032, (side * 0.25, 1.174, 3.519), dark, axis="z", verts=10, bevel=0)
        cyl("handle_foot", 0.037, 0.08, (side * 0.25, 1.174, 3.553), steel, axis="z", verts=10, bevel=0)
        cyl("elbow", 0.036, 0.126, (side * 0.25, 1.129, 3.577), steel, axis="y", verts=10, bevel=0)
    cyl("grab", 0.036, 0.54, (0, 1.081, 3.577), steel, verts=10, bevel=0.008)
    box("threshold", (2.49, 0.115, 0.20), (0, 0.757, 3.434), dark, 0.02)
    for side, _ in SIDES:
        box("guard_mount", (0.16, 0.385, 0.16), (side * 0.75, 0.556, 3.388), steel, 0.015)
    box("underride", (2.38, 0.22, 0.14), (0, 0.401, 3.483), mat("guard_black", "16171A", 0.6), 0.019)
    for i in range(6):
        stripe = [(-0.17, -0.091), (0.009, -0.091), (0.17, 0.091), (-0.009, 0.091)]
        prism("stripe", stripe, 0.01, ((i - 2.5) * 0.38, 0.401, 3.556),
              mat("guard_yellow", "E8B320", 0.55, 0.2), axis="z", bevel=0)


def build():
    # Use the game's frozen collision data for both the wireframe and checks.
    path = Path(__file__).resolve().parents[3] / "assets/models/van.hull.json"
    kit.hull.update(json.loads(path.read_text()))
    amber = mat("lamp_amber", "FF690B", 0.3, 0, 3)
    post = mat("post_grey", "BAB7B2", 0.47, 0.35)
    cab(amber)
    chassis(kit.hull["axles"])
    body(post)
    roof()
    rear(post, amber)
