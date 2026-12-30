"""Freight finish portal. The span is widened to leave the specified 16 x 8 m
clear rectangle. Checker squares and lamp housings are fitted to both approaches.

R1: solid tapered posts, tiled reversible banner, jamb and soffit lamps.
R2: deeper armoured feet, enamel shoulders and a curtain with localised light shafts.
R3: crown lamps recessed to pass the hull, larger checker squares, lamp housings and cooling slots.
R4: wraparound orange spine bands, plinth hazard slashes and a steel cap bead.
R5: close the spine-band backs and edges for outward-facing geometry along their full 15 mm thickness.
R6: mark the applied spine enamel as thin trim; keep the structural piers solid.
R7: build stepped cooling feet, tapered steel spines and full-depth orange armour;
recess tilted white floodlights into the header and fit a warm streaked veil.
R8: raise and rivet the lintel frame, enlarge the checks, split the shoulder
castings, and strengthen the floor spill and the fine orange shafts. The new
header and crown tops allow room for the frame above the full-height opening.
R9: rake the vent blades, deboss the frame bolts, seat the corner castings and
end the banner's walkable top where the sloped crown approach begins.
"""

import math

from kit import box, cyl, hull_box, hull_prism, mat, prism, top, volume
from props import fade, mesh, optical_material, plate

HALF_SPAN = 8.0
CLEAR = 8.0
HEADER_TOP = 10.52
PIER_TOP = 10.87
HEADER_DEPTH = 1.86
FLOODS = (-6.55, -4.37, -2.18, 0, 2.18, 4.37, 6.55)
EYE_YAW = -18
EYE_HEIGHT = 3.3
EYE_DISTANCE = 1.08
PLAYER_VIEW = (2.6, 4.82, 16.0)


def tower(sign, side, steel, iron, black, orange, white, sodium):
    # x increases outwards from the jamb. Each housing supplies its own hull.
    def coords(profile):
        return [(sign*(HALF_SPAN+x), y) for x,y in profile]

    def solid(name, profile, depth, material, bevel):
        outline = coords(profile)
        plate(name, outline, depth, 0, material, bevel)
        hull_prism(name+"_"+side, outline, depth, axis="z")

    def x_at(out):
        return sign * (HALF_SPAN + out)

    solid("pier", [(0.04,0.38),(2.54,0.38),(2.54,2.45),(2.00,8.05),
                   (1.23,9.87),(0.20,9.87),(0.04,9.55)], 1.98, iron, 0.09)
    solid("plinth", [(0,0),(2.96,0),(2.94,0.28),(2.66,1.00),
                     (2.44,1.17),(0.48,1.17),(0.12,0.94)], 3.18, steel, 0.09)
    solid("vent_foot", [(0.34,0.68),(2.45,0.68),(2.20,2.08),(1.93,2.34),
                        (0.78,2.34),(0.54,2.03)], 2.78, iron, 0.085)
    solid("greave", [(0.64,1.52),(1.08,1.53),(2.73,2.62),(2.63,4.21),
                     (2.33,4.60),(1.00,3.78),(0.64,3.19)], 2.39, orange, 0.10)
    solid("spine", [(0.58,3.62),(1.02,3.83),(2.53,4.84),(2.24,6.69),
                    (1.92,7.00),(0.60,6.36)], 2.26, steel, 0.085)
    solid("yoke", [(-1.28,9.41),(0.12,7.99),(1.10,7.05),(1.96,6.63),
                   (2.03,7.40),(1.62,9.30),(0.62,10.49),(-0.58,10.43)],
          2.38, iron, 0.09)
    solid("shoulder", [(-1.48,10.29),(-0.83,9.42),(-0.10,9.39),(0.60,9.65),
                       (1.11,10.00),(0.56,10.44),(-1.12,10.48)], 2.63, orange, 0.085)
    solid("outer_pauldron", [(-0.10,9.34),(0.78,8.30),(1.95,7.93),(2.07,8.07),
                             (1.98,8.96),(1.15,9.96)], 2.73, orange, 0.095)
    solid("crown", [(-0.65,10.42),(1.28,10.42),(1.15,10.68),(0.92,PIER_TOP),
                    (-0.29,PIER_TOP),(-0.55,10.70)], 2.56, steel, 0.06)
    x0, x1 = sorted([x_at(-0.22), x_at(0.86)])
    top("pier_"+side, x0, x1, -1.15, 1.15, PIER_TOP)

    for face in (-1,1):
        def panel(name, profile, depth, z, material, bevel=0.018):
            return plate(name, coords(profile), depth, face*z, material, bevel)

        # Black grille behind three projecting chamfered louvres; inset toe lamp below.
        panel("vent_well", [(0.79,1.20),(2.18,1.20),(1.98,2.03),(1.03,2.03)],
              0.045, 1.397, black)
        for j in range(3):
            y = 1.35+0.22*j
            slat = [(face*z,y+h) for z,h in ((1.41,0),(1.50,-0.035),(1.50,0.023),(1.41,0.093))]
            prism("louvre", slat, 1.18-0.12*j, (x_at(1.49),0,0), steel, axis="x", bevel=0)
        panel("bumper_insert", [(0.23,0.23),(2.68,0.23),(2.44,0.85),(0.45,0.85)],
              0.05, 1.59, black)
        box(f"light_foot_{side}_{face}", (0.91,0.21,0.065),
            (x_at(0.98),0.55,face*1.64), white, 0.032)
        for out in (1.65,2.03):
            panel("hazard_slash", [(out-0.18,0.31),(out+0.04,0.31),
                  (out+0.32,0.74),(out+0.10,0.74)], 0.026, 1.628, orange, 0)
        box("crown_gasket", (1.25,0.36,0.08),
            (x_at(0.31),10.63,face*1.30), black, 0.06)
        box(f"light_crown_{side}_{face}", (0.99,0.23,0.055),
            (x_at(0.31),10.63,face*1.35), white, 0.034)

        panel("spine_inset", [(0.75,4.17),(1.04,4.27),(2.29,5.08),(2.10,6.37),
                              (1.87,6.67),(0.76,6.18)], 0.065, 1.146, iron, 0.03)
        panel("knee_cheek", [(2.29,2.44),(2.63,2.67),(2.54,4.07),(2.34,4.37)],
              0.045, 1.21, orange)

        # The orange jamb climbs out of the brace and turns towards the first flood.
        panel("jamb_channel", [(0.08,1.08),(0.47,1.08),(0.47,7.25),
                               (0.08,7.53)], 0.09, 1.01, black)
        for j in range(6):
            y = 1.72 + 1.01*j
            box(f"light_jamb_{side}_{face}_{j}", (0.20,0.70,0.06),
                (x_at(0.26),y,face*1.078), sodium, 0.040)
        for j in range(2):
            out, y = 0.39-j*0.48, 7.93+j*0.52
            box(f"light_jamb_{side}_{face}_{j+6}", (0.21,0.43,0.06),
                (x_at(out),y,face*1.235), sodium, 0.035, rot=(0,0,sign*0.72))
        for out,y,z in [(0.82,2.28,1.20),(2.35,3.94,1.20),(0.84,4.30,1.14),
                        (2.10,6.44,1.14),(1.75,8.29,1.368),(0.05,9.76,1.32)]:
            cyl("armour_bolt",0.073,0.042,(x_at(out),y,face*z),
                black, axis="z", verts=6, bevel=0)


def header(steel, iron, black, white, ivory, sodium):
    bottom = CLEAR + 0.40
    size = (2*HALF_SPAN, HEADER_TOP-bottom, HEADER_DEPTH)
    ctr = (0, (bottom+HEADER_TOP)/2, 0)
    box("banner", size, ctr, iron, 0.055)
    hull_box("banner", size, ctr)
    top("banner", -HALF_SPAN+0.65, HALF_SPAN-0.65, -0.82, 0.82, HEADER_TOP)
    cell = 0.566
    columns = 24
    center_y = (bottom+HEADER_TOP)/2
    for face in (-1,1):
        z = face*(HEADER_DEPTH/2+0.023)
        # Black carrier shows in the grout and behind every alternate ivory square.
        box("chequer_carrier", (columns*cell+0.045,3*cell+0.04,0.058), (0,center_y,z), black, 0.026)
        for row in range(3):
            for col in range(row % 2, columns, 2):
                x = (col-(columns-1)/2)*cell
                y = center_y+(row-1)*cell
                box("enamel_tile", (cell-0.010,cell-0.010,0.035),
                    (x,y,face*(HEADER_DEPTH/2+0.066)), ivory, 0)
        for y in (bottom+0.10,HEADER_TOP-0.11):
            box("frame_rail", (13.98,0.24,0.14), (0,y,face*0.985), iron, 0.033)
            for x in (-5.43,-1.81,1.81,5.43):
                box("frame_plate", (2.82,0.25,0.068), (x,y,face*1.031), steel, 0.032)
                for end in (-1.21,1.21):
                    ring = [(x+end+0.046*math.cos(i*math.tau/6),
                             y+0.046*math.sin(i*math.tau/6),face*1.067) for i in range(6)]
                    mesh("rivet_socket",ring,[tuple(range(6))],black)

    # A shallow V-shaped underside carries one white down-facing box per bay.
    low, high = CLEAR+0.025, CLEAR+0.57
    dz, rise = 0.68, 0.30
    tilt = math.atan2(rise,dz)
    outline = [(-0.87,low+rise),( -0.19,low),(0.19,low),(0.87,low+rise),
               (0.87,high),(-0.87,high)]
    for j,x in enumerate(FLOODS):
        prism("flood_housing", outline, 1.18,(x,0,0), black, axis="x", bevel=0.048)
        hull_prism(f"flood_{j}", outline, 1.18, center=x, axis="x")
        for face in (-1,1):
            box(f"light_flood_{face}_{j}", (0.90,0.040,0.62),
                (x,low+rise/2-0.019,face*0.53), white, 0.014, rot=(-face*tilt,0,0))
            box(f"light_lintel_{face}_{j}", (0.80,0.095,0.045),
                (x,CLEAR+0.377,face*0.892), sodium, 0)


def light_curtain():
    veil = optical_material("sodium_haze", "FF6618", 1, 1.65)
    shader = veil.node_tree.nodes["Principled BSDF"]
    shader.inputs["IOR"].default_value = 1.0
    shader.inputs["Roughness"].default_value = 1.0
    # Separate the narrow filaments from the soft falloff under each flood.
    xs = [-HALF_SPAN]
    for x in FLOODS:
        xs.extend(x+dx for dx in (-1.00,-0.80,-0.74,-0.68,-0.44,-0.15,0,0.15,
                                   0.39,0.48,0.54,0.60,0.79,1.0))
    xs.append(HALF_SPAN)
    levels = [(0,1.0),(0.065,0.89),(0.23,0.62),(0.60,0.44),(2.1,0.23),
              (5.6,0.27),(7.35,0.46),(CLEAR+0.02,0.80)]
    pts, opacity, faces = [], [], []
    for row,(y,power) in enumerate(levels):
        for col,x in enumerate(xs):
            dx = x-min(FLOODS, key=lambda lamp: abs(x-lamp))
            spread = math.exp(-2.9*dx*dx)
            filament = (math.exp(-17*abs(dx)) + 0.35*math.exp(-35*abs(dx-0.54))
                        + 0.22*math.exp(-35*abs(dx+0.74)))
            pts.append((x,y,0))
            floor_glow = 0.66*math.exp(-y/0.17)
            opacity.append(min(0.97, floor_glow + (0.07 + 0.70*spread + 0.89*filament)*power))
            n = len(pts)-1
            if row and col:
                faces.append((n-len(xs)-1,n-len(xs),n,n-1))
    fade(mesh("fx_curtain",pts,faces,veil), opacity)


def build():
    steel = mat("cast_gunmetal", "687079", 0.38, 0.48)
    iron = mat("armour_charcoal", "494D55", 0.50, 0.42)
    black = mat("graphite", "27292E", 0.63, 0.18)
    orange = mat("safety_enamel", "FF7B21", 0.35, 0.26, 0.14)
    white = mat("flood_glass", "FFF2DB", 0.23, 0.04, 2.1)
    ivory = mat("check_ivory", "FFF3DC", 0.34, 0.12, 0.66)
    sodium = mat("amber_lens", "FF6415", 0.25, 0.06, 1.6)
    for sign,side in ((-1,"l"),(1,"r")):
        tower(sign, side, steel, iron, black, orange, white, sodium)
    header(steel, iron, black, white, ivory, sodium)
    light_curtain()
    volume("finish","finish",(2*HALF_SPAN,CLEAR,0.25),(0,CLEAR/2,0))
