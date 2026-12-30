"""Quay tank farm with three fixed-roof shells, spiral stairs and a shared manifold.
R1 set the contrasting tank diameters, plate rings, cyan eaves and rack lamps.
R2 moved the partly hidden rack onto the apron, spread the tanks and replaced
full annular meshes with narrow rolled laps on the cylinder sides.
R3 connected pipe branches, added roof landings and hatch covers.
R4 widened the eye view to retain the nearest lamp and added faint spill to
the aluminium skin where the cyan roof line was the sole visible feature.
R5 raised three sodium poles above the manifold, added red markers to the
tank vents, widened the cyan rim bands and dotted the rack at each support."""

import math
import bpy
import kit
from props import mesh
from w1_skyline import charcoal, concrete, halo, steel, tube

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (-146, 34.82, 1.4)
PLAYER_VIEW = (-77, 34.82, 108)


def tank_stair(x, z, r, h, start):
    steps = 36

    def point(i, rad, up=0):
        f = i / steps
        a = start + f * math.pi * 1.23
        return (x + rad * math.cos(a), .55 + (h - .55) * f + up, z + rad * math.sin(a))
    pts = []
    faces = []
    for i in range(steps):
        y = point(i + 1, r)[1]
        v = [point(i, r + .13), point(i, r + 1.28), point(i + 1, r + 1.28), point(i + 1, r + .13)]
        n = len(pts)
        pts.extend(v[:2] + [(px, y, pz) for px, _, pz in v])
        faces.extend([(n, n + 1, n + 3, n + 2), (n + 2, n + 3, n + 4, n + 5)])
    mesh("galvanised_treads", pts, faces, steel())
    tube("stair_rail", [point(i, r + 1.25, 1.0) for i in range(0, steps + 1, 3)], .11, steel(), 5)
    for i in range(0, steps + 1, 6):
        tube("stair_standard", [point(i, r + 1.25), point(i, r + 1.25, 1)], .085, steel(), 4)


def build():
    kit.no_collision("Storage compound beyond the raised road.")
    tank_paint = kit.mat("harbour_aluminium", "78858A", .53, .4, .055)
    for i, (x, z, r, h, angle) in enumerate(((-14, 4, 12.3, 15.6, 1.25), (12, 9, 9.1, 12.5, -1.7),
                                            (6, -14, 10.6, 17.2, .35))):
        kit.cyl("ring_foundation", r + .48, .58, (x, .29, z), concrete(), "y", 28, 0)
        kit.cyl("storage_shell", r, h - .55, (x, (h + .55) / 2, z), tank_paint, "y", 28, 0)
        kit.cyl("drainage_roof", r, 1.75, (x, h + .86, z), steel(), "y", 28, 0, radius2=1.1)

        def band(name, y, thickness, radius, material):
            points = [(x + radius * math.cos(-k * math.tau / 28), y + dy, z + radius * math.sin(-k * math.tau / 28))
                      for dy in (0, thickness) for k in range(28)]
            faces = [(k, (k + 1) % 28, 28 + (k + 1) % 28, 28 + k) for k in range(28)]
            data = bpy.data.meshes.new(name)
            data.from_pydata([kit.g(*p) for p in points], [], faces)
            kit._obj(name, data, material, 0)
        for level in (.22, .5, .78):
            band("plate_lap", h * level, .14, r + .06, steel())
        band(f"light_strip_{i + 1}", h - .64, .51, r + .09,
             kit.mat("tank_rim_cyan", "4CE6F1", .35, emit=2.35))
        tank_stair(x, z, r, h, angle)
        a = angle + math.pi * 1.23
        kit.box("landing", (1.9, .22, 1.7), (x + (r + .6) * math.cos(a), h, z + (r + .6) * math.sin(a)),
                steel(), .06, rot=(0, -a, 0))
        kit.cyl("roof_hatch", 1.3, .45, (x + r * .47, h + 1.12, z), tank_paint, "y", 16, 0)
        kit.cyl("roof_vent", .67, 1.2, (x, h + 2.35, z), charcoal(), "y", 12, .06)
        kit.cyl(f"light_beacon_{i+1}", .42, .64, (x, h+3.22, z),
                kit.mat("tank_red", "FF3235", .32, emit=3), "y", 8, 0)
        halo(f"fx_glow_beacon_{i+1}", (x, h+3.22, z), 2.65, "FF3235")
    # The manifold faces the quay along +z, clear of the cylindrical tanks.
    for x in (-23, -10, 3, 16):
        for z in (22, 25.4):
            kit.box("rack_post", (.46, 4.4, .46), (x, 2.2, z), charcoal(), 0)
        kit.box("rack_crosshead", (.66, .55, 4.1), (x, 4.5, 23.7), steel(), .04)
    for i in range(3):
        z = 22.6 + i * 1.1
        tube("pipe_main", [(-24, 1, z), (-24, 4.4, z), (-23.4, 5.1, z), (15.6, 5.1, z),
                           (16.4, 4.35, z), (16.4, 1, z)], .33, steel(), 8)
    for x, start_z in ((-14, 16.1), (12, 18.0)):
        tube("manifold_branch", [(x, 2.2, start_z), (x, 2.2, 20), (x + .7, 2.9, 20.6),
                                 (x + .7, 4.5, 21.5), (x + .7, 5.1, 22.6)], .37, steel(), 8)
        kit.cyl("flange", .56, .18, (x, 2.2, start_z + .7), charcoal(), "z", 12, 0)
    sodium = kit.mat("sodium_vapour", "FFAD49", .4, emit=2.5)
    for i, x in enumerate((-23, -10, 16)):
        kit.box("yard_lamp_standard", (.33, 6.5, .33), (x, 7.75, 25.4), steel(), 0)
        kit.box("lamp_hood", (1.55, .45, 1.0), (x, 11.06, 25.5), steel(), .07)
        kit.box(f"light_lamp_{i + 1}", (1.46, .52, 1.0), (x, 10.8, 25.6), sodium, .05)
        halo(f"fx_glow_lamp_{i+1}", (x, 10.8, 25.6), 3.2, "FFB054")
    from props import circuit
    circuit("light_rack", [kit.box("rack_marker", (.65, .42, .48), (x, 4.58, 25.75), sodium, 0)
                           for x in (-23, -10, 3, 16)])
