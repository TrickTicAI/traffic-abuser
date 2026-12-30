"""Hydraulic lane press from hz-crusher.png.

The square plate is shown at its raised stop. The narrower one-lane opening
and square press footprint take precedence over the perspective drawing.
The crosshead has a flat landing deck; all service hardware sits below it.
The 5.60 m datum is the pivot, giving 5.30 m clear beneath the raised die.
Four narrow looks-only rods telescope via one scale node as the plate drops.
Both approaches have a sensor eye. The projection uses translucent emissive
geometry so the outline and faint fill follow the plate in wet or dry levels.

Review: r1 established the square strike area, bolsters and four-cylinder layout.
r2 separated cast corner cheeks from the deck, recessed the beam vents and
slimmed the rods. r3 added paired bent hydraulic lines, pumps and clamps,
widened the warning band and fitted the walkable span to the flat casting.
r4 shaped the lower access shields, detailed the strike face, filled the
projection and brought the eye camera closer to the frame. r5 eased that
crop back to keep both crown castings in the perspective view.
r6 built deep, chamfered yellow corner castings, two-piece post jackets,
outside hydraulic feeds, a graphite deck and dark collars on the chrome rods.
r7 added striped diagonal ribs to the arches, stepped foot bindings and
polished flats to the four rods. The red guide wraps beneath the die lip.
r8 narrowed the chrome highlights and made the small cast louvre fins
square-edged to bring the complete press below the hazard triangle budget.
"""
import bmesh
import kit
from kit import box, cyl
import hazard_b as h

CLEAR = 4.0
PLATE = CLEAR - .12
STROKE = 5.3
THICK = .60
PIVOT = STROKE + THICK / 2
TOP = 8.0
BEAM_H = .94
BEAM_D = 2.12
GLAND = TOP - BEAM_H - .16
SHOE = PIVOT + THICK / 2 + .14
EYE_DISTANCE = 1.76
EYE_YAW = -26
EYE_HEIGHT = 3.2
PLAYER_VIEW = (1.6, 4.82, 10.8)


def posts():
    for sign in (-1, 1):
        side = "l" if sign < 0 else "r"
        shoulder = CLEAR / 2
        centre = sign * (shoulder + .57)
        h.solid_box(f"anchor_{side}", (1.35, .22, 2.65), (sign * (shoulder + .675), .11, 0), h.recess())
        foot = [(shoulder,.16), (shoulder + 1.35,.16), (shoulder + 1.35,.57),
                (shoulder + 1.05,1.28), (shoulder + .11,1.28), (shoulder,.98)]
        h.casting(f"plinth_{side}", [(x*sign,y) for x,y in foot], 2.46, h.iron())
        h.solid_box(f"upright_{side}", (1.0, 6.05, 1.86), (centre, 4.15, 0), h.iron(), .08)
        corner = [(shoulder,5.60), (shoulder + 1.12,5.60), (shoulder + 1.12,7.64),
                  (shoulder+.85,TOP), (shoulder-.22,TOP), (shoulder-.22,6.92)]
        # The inner lower edge is flush with the side of the clear lane.
        h.casting(f"kneecap_{side}", [(sign*x,y) for x,y in corner], BEAM_D, h.deck_steel())
        pump = [(3.06,.17),(3.67,.17),(3.67,.79),(3.43,1.31),(3.06,1.31)]
        h.casting(f"pump_housing_{side}", [(sign*x,y) for x,y in pump], 1.52, h.yellow())
        for z in (-.48,.48):
            route = [(sign*x,y,z) for x,y in [(3.49,1.23),(3.49,1.48),(3.43,1.63),
                     (3.32,1.76),(3.27,1.92),(3.27,6.59),(3.21,6.76),(3.04,6.89)]]
            with kit.looks_only():
                h.pipe("hydraulic_feed", route, .116, h.chrome(), 12)
        for y in (2.17,5.87):
            h.solid_box(f"pipe_saddle_{side}_{y}", (.37,.22,1.29),(sign*3.23,y,0),h.yellow(),.045)
        for wall in (-1, 1):
            for low,high in [(1.29,3.46),(3.53,5.73)]:
                wrap = [(-.90,low+.18),(-.66,low),(.69,low),(.90,low+.21),
                        (.90,high-.28),(.63,high),(-.59,high),(-.90,high-.24)]
                kit.prism("jacket_return", wrap,.095,(centre+wall*.497,0,0),
                          h.yellow(),axis="x",bevel=.039)
        for face in (-1, 1):
            crown = [(1.47,7.49),(1.96,7.98),(2.82,7.98),(3.16,7.62),
                     (3.16,6.33),(2.91,6.04),(2.59,6.04),(1.96,7.04),(1.47,7.13)]
            h.casting(f"corner_arch_{side}_{face}",[(sign*x,y) for x,y in crown],
                      .54,h.yellow(),z=face*.85,bevel=.063)
            for x,y in [(1.74,7.41),(2.80,7.69),(2.87,6.35)]:
                h.bolt(sign*x,y,face*1.134,.058)
            # Black ribs across the inside slope pick out the arch from below.
            for j in range(3):
                u, y = 2.02 + .185*j, 7.17 - .27*j
                rib = [(u,y),(u+.16,y+.21),(u+.25,y+.08),(u+.085,y-.13)]
                kit.prism("arch_rib",[(sign*x,height) for x,height in rib],.028,
                          (0,0,face*1.123),h.deck_steel(),axis="z",bevel=.008)

            for j in range(3):
                box("pump_slot", (.31,.046,.025),(sign*3.38,.39+j*.105,face*.76),h.recess(),.009)
            h.stripes(1.16, .61, (centre+.06*sign, .58, face*1.235), .50)
            box("plinth_binding",(1.17,.105,.074),(centre+sign*.09,.96,face*1.224),
                h.yellow(),.03)
            for low,high in [(1.23,3.48),(3.55,5.82)]:
                shield = [(-.48,low+.10),(-.31,low),(.41,low),(.52,low+.25),
                          (.52,high-.31),(.28,high),(-.31,high),(-.48,high-.21)]
                kit.prism("service_jacket",[(sign*u,y) for u,y in shield],.135,
                          (centre,0,face*.939),h.yellow(),axis="z",bevel=.054)
                inset = [(.01,low+.28),(.31,low+.28),(.37,low+.36),(.37,high-.29),
                         (.21,high-.17),(-.16,high-.17),(-.16,low+.63)]
                kit.prism("armour_inset",[(sign*u,y) for u,y in inset],.037,
                          (centre,0,face*1.012),h.iron(),axis="z",bevel=.015)
                h.bolt(centre-sign*.30,low+.23,face*1.024,.042)
                h.bolt(centre+sign*.25,high-.37,face*1.044,.040)


def build():
    kit.hull_info(0, (0, 0, 0))
    posts()
    h.solid_box("crosshead", ((CLEAR / 2 - .22)*2+.006, BEAM_H, BEAM_D-.02),
                (0, TOP-BEAM_H/2, 0), h.deck_steel(), .09)
    flat_half_width = CLEAR/2 + .74
    kit.top("crosshead", -flat_half_width, flat_half_width, -BEAM_D/2+.10, BEAM_D/2-.10, TOP)
    for sign in (-1, 1):
        for x in (-1.15,1.15):
            box("louvre_pocket", (1.24,.42,.048),(x,TOP-.44,sign*1.057),h.recess(),.045)
            for j in range(6):
                box("cast_louvre", (.062,.31,.054),(x+(j-2.5)*.173,TOP-.44,sign*1.09),
                    h.edge(),0,rot=(0,0,-.33))
        box("eye_shroud", (.74, .55, .08), (0, TOP-.43, sign*1.072), h.yellow(), .065)
        h.eye("light_sensor" if sign == 1 else "light_sensor_front",
              0, TOP-.43, sign*1.111, sign, .115)

    axes = [-1.47, -.49, .49, 1.47]
    for index, x in enumerate(axes):
        cyl("gland", .262, .27, (x, GLAND+.11, 0), h.yellow(), "y", 12, .018)
        kit.hull_box(f"gland_{index}", (.48, .27, .48), (x, GLAND+.11, 0))
        cyl("upper_wiper",.195,.12,(x,GLAND,0),h.recess(),"y",16,.014)
    exposed = GLAND - SHOE
    with kit.moving("ram_rods", (0, GLAND, 0), "scale", (0, 1, 0),
                    [1., round(1+STROKE/exposed, 4)], f"Y scale = 1 - plate offset Y / {exposed:.2f}."):
        for x in axes:
            mid = (x, (GLAND + SHOE)/2, 0)
            with kit.looks_only():
                rod = cyl("piston", .1249, exposed, mid, h.chrome(), "y", 16, 0)
                # Two polished longitudinal flats catch light under the closed gantry.
                rod.data.materials.append(kit.mat("honed_flats","D8E4EB",.34,.52,.24))
                for facet in rod.data.polygons:
                    if abs(facet.normal.y) > .76 and -.60 < facet.normal.x < -.15:
                        facet.material_index = 1
    with kit.moving("plate", (0, PIVOT, 0), "translate", (0, 1, 0), [-STROKE, 0],
                    "Raised is zero; negative Y lowers the strike surface to the road."):
        size = (PLATE, THICK, PLATE)
        center = (0, PIVOT, 0)
        h.solid_box("die", size, center, h.recess(), .055)
        for index, x in enumerate(axes):
            mid = (x, SHOE-.07, 0)
            cyl("rod_shoe", .24, .16, mid, h.recess(), "y", 12, .017)
            cyl("lower_wiper",.187,.082,(x,SHOE+.02,0),h.iron(),"y",16,.012)
            kit.hull_box(f"rod_shoe_{index}", (.42, .16, .42), mid)
        for x in (-1.26,0,1.26):
            box("strike_face_insert", (1.22,.018,PLATE-.16),(x,STROKE+.008,0),h.iron(),.008)
        for side in (-1, 1):
            h.stripes(PLATE-.16, .32, (0,PIVOT+.055,side*(PLATE/2+.002)), .54)
            h.stripes(PLATE-.16, .32, (side*(PLATE/2+.002),PIVOT+.055,0), .54, axis="x")
        h.rectangular_ring("light_plate", PLATE+.048, PLATE+.048, .145, .13,
                           STROKE+.042, h.red())
        kit.volume("plate_kill", "kill", size, center)
    marker = h.rectangular_ring("fx_floor_marker", PLATE, PLATE, .13, .012, .012, h.red())
    # One draw node controls the luminous border and its low-alpha interior.
    fill = kit.mat("projection_field", "FD0717", .72, 0., 2.2)
    fill.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = .16
    fill.diffuse_color = (*fill.diffuse_color[:3], .16)
    fill.surface_render_method = "BLENDED"
    marker.data.materials.append(fill)
    bm = bmesh.new()
    bm.from_mesh(marker.data)
    bm.verts.ensure_lookup_table()
    interior = bm.faces.new([bm.verts[i] for i in range(24,32)])
    interior.material_index = 1
    bm.normal_update()
    if interior.normal.z < 0:
        interior.normal_flip()
    bm.to_mesh(marker.data)
    bm.free()
