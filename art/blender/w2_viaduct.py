"""Dry Run's old highway. Geometry and collision use the road frame (Godot metres)."""
import math

import bpy
import kit
from props import circuit, fade, mesh
from w1_deck import loft


def steel():
    return kit.mat("steel_galv", (.60, .61, .62), .45, .27)


def rust():
    return kit.mat("steel_rust", (.48, .24, .13), .8, .14)


def cement():
    return kit.mat("concrete_old", (.66, .62, .56), .85)


def stain():
    return kit.mat("concrete_stain", (.45, .42, .39), .9)


def sand():
    return kit.mat("sand", (.80, .52, .30), 1)


def profile(name, outline, depth, z, material):
    return kit.prism(name, outline, depth, (0, 0, z), material, axis="z", bevel=0)


def solid_box(name, size, center, material, bevel=0):
    kit.hull_box(name, size, center)
    return kit.box(name, size, center, material, bevel)


# Folded sheet section, measured from the traffic-side crest and lower hem.
# The second lip faces away from the lane. Corrugations continue through joins.
W_FACE = [(.09, 0), (.09, .022), (.015, .07), (0, .09), (0, .119),
          (.085, .192), (.085, .215), (0, .283), (0, .31),
          (.022, .333), (.095, .372), (.095, .39)]
POST_Z = (-5, -3, -1, 1, 3, 5)


def rail_section(z, retreat=0, drop=0, scale=1):
    line = [(-.30 + retreat + x, .61 + drop + y * scale) for x, y in W_FACE]
    return [(x, y, z) for x, y in line] + [(x+.016, y, z) for x, y in reversed(line)]


# Sampled from the shared palette. Pigment and zinc variation live in mesh
# colours, so the little road modules do not carry image textures.
CAST = (.66, .62, .56)
DAMP = (.45, .42, .39)
OXIDE = (.48, .24, .13)
SILT = (.80, .52, .30)
ZINC = (.60, .61, .62)
BLEACHED = (.85, .83, .76)


def blend(a, b, t):
    return tuple(left + (right-left)*t for left, right in zip(a,b))


def paint_vertices(obj, colors, name="viaduct_patina", rough=.87, metal=0):
    mat = kit.mat(name, (1,1,1), rough, metal)
    if not mat.node_tree.nodes.get("Viaduct pigments"):
        source = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        source.name, source.layer_name = "Viaduct pigments", "pigment"
        mat.node_tree.links.new(source.outputs["Color"],
                                mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    obj.data.materials[0] = mat
    attr = obj.data.color_attributes.new(name="pigment", type="BYTE_COLOR", domain="POINT")
    for entry, rgb in zip(attr.data, colors, strict=True):
        entry.color_srgb = (*rgb, 1)


def sheet_wear(name, stations, islands):
    rings = [rail_section(*station) for station in stations]
    beam = loft(name, rings, steel())
    # Exposed zinc runs along the ridges, and darkens in each gutter. Its
    # colour at the two ends is identical, including where the terminal fits.
    colors = []
    for i,ring in enumerate(rings):
        t = i/(len(rings)-1)
        exposure = .47+.29*math.sin(math.tau*t-.24)
        for j in range(len(ring)):
            fold = j if j < len(W_FACE) else len(ring)-1-j
            ridge = .20 if fold in (3,4,7,8,10,11) else -.11
            colors.append(blend(ZINC, BLEACHED, exposure+ridge))
    paint_vertices(beam, colors, "weathered_zinc", .50, .23)
    with kit.looks_only():
        for z,extent,station in islands:
            # Use the broad sloping fold as canvas. Both vertices on each row
            # sit on the same metal plane. The oxide islands break at the hem.
            dz, drop, scale = station
            points, colors = [], []
            for h,dx,lo,hi,tint in ((.37,.091,-.06,.21,.75),(.333,.022,-.56,.47,1),
                                    (.310,0,-.39,.70,.97),(.282,0,-.52,.60,.90),
                                    (.260,.031,-.47,1,.93),(.239,.057,-.79,.43,.79),
                                    (.216,.085,-.28,.12,.32)):
                for frac, strength in ((lo,.46),((lo+hi)/2,1),(hi,.56)):
                    points.append((-.303+dz+dx,.61+drop+h*scale,z+extent*frac))
                    colors.append(blend(ZINC,OXIDE,tint*strength))
            faces = [(3*i+j,3*i+j+1,3*i+j+4,3*i+j+3)
                     for i in range(len(points)//3-1) for j in range(2)]
            patch = mesh("oxide_island",points,faces,rust())
            face_out(patch,(-1,0,0))
            paint_vertices(patch,colors,"weathered_zinc",.50,.23)


def face_out(obj, normal):
    outward = kit.g(*normal)
    for polygon in obj.data.polygons:
        if polygon.normal.dot(outward) < 0:
            polygon.flip()
    obj.data.update()


def runoff(name, point, width, depth, normal, strength=1):
    """A dark mineral fan with an iron-rich core and an uneven, thinning tail."""
    verts, colors = [], []
    for t, offsets, load in ((0,(-1,-.32,.12,.43,1),1),
                             (.46,(-.79,-.30,.08,.40,.72),.96),
                             (1,(-.46,-.26,-.08,.22,.40),.33)):
        for k,(x, intensity) in enumerate(zip(offsets,(0,.86,1,.77,0))):
            # Two different fall lengths interrupt the outline at the bottom.
            length = (1,.67,1,.55,.83)[k] if t == 1 else 1
            verts.append(point(x*width,t*depth*length))
            pigment = OXIDE if k in (1,3) else DAMP
            colors.append(blend(CAST,pigment,intensity*load*strength))
    faces = [(5*i+j,5*i+j+1,5*i+j+6,5*i+j+5) for i in (0,1) for j in range(4)]
    patch = mesh(name,verts,faces,cement())
    face_out(patch,normal)
    paint_vertices(patch, colors)


def sanded_foot(obj, x, radius):
    """Retain the footprint and slope while cutting in a variable-height tide mark."""
    rings, colors = [], []
    for y, bare in ((-40,0),(-39.55,.04),(-38.92,.20),(-38.24,.46),
                    (-37.27,.92),(-36.80,1),(-30,1)):
        ring = []
        for dx,dz in ((-1,-1),(0,-1),(1,-1),(1,0),(1,1),(0,1),(-1,1),(-1,0)):
            v = math.sin(2.1*x+1.7*dx+3*dz)
            rise = .23*v if -39.4 < y < -37 else 0
            actual_y = y+rise
            half_width = radius+.21*min(1,(-30-actual_y)/9.55)
            ring.append((x+dx*half_width, actual_y, dz*.93))
            dry = max(0,min(1,bare+.10*v*(1-abs(2*bare-1))))
            colors.append(blend(blend(OXIDE,SILT,.72),CAST,dry))
        rings.append(ring)
    paint_vertices(loft(obj,rings,cement()),colors)


def stained_slab(width, drains):
    """Insert colour samples only on the exposed fascia. The boundary section,
    top and soffit are the very same six planes along all twelve metres."""
    half = width/2
    section = [(-half,-.05),(half,-.05),(half,-.38),(half-.09,-.45),
               (-half+.09,-.45),(-half,-.38)]
    points, faces, colors = [], [], []
    def patch(vertices, tints):
        base = len(points)
        faces.append(tuple(range(base,base+len(vertices))))
        points.extend(vertices)
        colors.extend(tints)

    for z in (-6,6):
        patch([(x,y,z) for x,y in section],[CAST]*6)
    for i,a in enumerate(section):
        b = section[(i+1)%6]
        if abs(a[0]-b[0]) < .001:
            continue
        color = DAMP if max(a[1],b[1]) <= -.38 else CAST
        patch([(a[0],a[1],-6),(b[0],b[1],-6),(b[0],b[1],6),(a[0],a[1],6)],[color]*4)
    # Ends are half joints. Additional joints inside the tile keep its pitch
    # from reading as a sequence of separate twelve-metre blocks.
    for sign in (-1,1):
        stripes = [(-6,DAMP,0),(-5.966,CAST,0),(5.966,CAST,0),(6,DAMP,0)]
        for z in (-2,2):
            stripes.extend([(z-.047,CAST,0),(z,DAMP,0),(z+.047,CAST,0)])
        for z in drains:
            stripes.extend([(z-.42,CAST,.19),(z-.13,OXIDE,.08),
                            (z+.045,DAMP,-.03),(z+.32,CAST,-.17)])
        stripes.sort()
        base = len(points)
        for z, tint, taper in stripes:
            for y, t in ((-.05,0),(-.38,1)):
                points.append((sign*half,y,z+t*taper))
                colors.append(blend(tint,CAST,.33*t if taper else 0))
        for j in range(len(stripes)-1):
            idx = base+2*j
            faces.append((idx,idx+1,idx+3,idx+2))
    slab = mesh("aged_slab",points,faces,cement())
    inside = kit.g(0,-.25,0)
    for polygon in slab.data.polygons:
        if polygon.normal.dot(polygon.center-inside) < 0:
            polygon.flip()
    slab.data.update()
    paint_vertices(slab, colors)


def rail_post(z, base=0, top=.956, x=-.095):
    # Bent steel channel, opening away from the carriageway.
    section = [(-.068, -.10), (.075, -.10), (.075, -.076), (-.042, -.076),
               (-.042, .076), (.075, .076), (.075, .10), (-.068, .10)]
    rings = [[(x+u, y, z+v) for u,v in section] for y in (base, top)]
    loft("driven_channel", rings, steel())
    kit.hull_box("post_%d" % round(z*10), (.14, top-base, .20),
                 (x+.003, (top+base)/2, z))
    kit.box("spacing_block", (.082, .20, .17), (x-.104, top-.153, z), rust(), .009)


def wear_from_splice(z, retreat=0, drop=0, scale=1, direction=1):
    """A narrow oxide wash follows the folds below the lap bolts."""
    for offset,length in ((-.055,.096),(.061,.033)):
        rings = []
        for y, x, w in ((.331,.022,.40),(.314,.002,.73),(.289,0,1),
                        (.25,.040,.53),(.218,.082,.27),(.192,.085,.10)):
            at = z+offset+direction*(.331-y)*.16
            rings.extend([(-.302+retreat+x, .61+drop+y*scale, at-w*length),
                          (-.302+retreat+x, .61+drop+y*scale, at+w*length)])
        faces = [(i,i+1,i+3,i+2) for i in range(0,len(rings)-2,2)]
        mesh("rust_bleed", rings, faces, rust())


def rail():
    stations = [(-6,0,0), (-2.6,0,0), (-1.92,.033,-.016), (-1.5,.020,-.009),
                (-.9,0,0), (6,0,0)]
    sheet_wear("pressed_w_beam", stations,
               [(-4.35,.71,(0,0,1)),(.76,.83,(0,0,1)),(4.62,.38,(0,0,1))])
    kit.hull_box("rail", (.11,.39,12), (-.24,.805,0))
    for z in (-4.86, .98, 4.9):
        wear_from_splice(z)
    # The curled top hem catches the sun. Broad patches of bare galvanising
    # alternate with oxide along the lip, leaving the actual seam unmarked.
    for z,length in ((-4.15,1.03),(-.15,.63),(2.75,1.76),(5.23,.44)):
        mesh("rubbed_hem",[(-.283,.941,z-length/2),(-.283,.941,z+length/2),
             (-.207,.981,z+length*.35),(-.210,.980,z-length*.38)],[(0,1,2,3)],
             kit.mat("zinc_polish",(.76,.74,.68),.39,.24))
    lenses = []
    for z in POST_Z:
        rail_post(z)
        kit.cyl("splice_bolt", .036, .023, (-.218,.809,z), rust(), "x", 8, 0)
        if z in (-3,3):
            # Back-to-back prisms return light to either approach.
            for side in (-1,1):
                lens = kit.box("glass", (.027,.104,.116),
                               (-.302,.903,z+side*.052),
                               kit.mat("amber_reflector", (1,.62,.10), .34,.12,.22),
                               .008, rot=(0,side*.38,0))
                lenses.append(lens)
    circuit("light_strip", lenses)


def deck_edge():
    rail()
    kerb = [(-.60,0), (0,0), (0,.25), (-.55,.25), (-.60,.20)]
    profile("cast_kerb", kerb, 12, 0, cement())
    kit.hull_box("kerb", (.60,.25,12), (-.30,.125,0))
    # Folded skins of the underlying structure. The span meets the inside return.
    with kit.looks_only():
        kit.box("overhang", (.47,.18,12), (.235,-.09,0), cement(), 0)
        kit.box("fascia", (.15,1.57,12), (.355,-.955,0), cement(), 0)
        kit.box("soffit_lip", (.45,.14,12), (.225,-1.73,0), stain(), 0)
        for z in (-4,0,4):
            kit.box("scupper", (.025,.13,.45), (.435,-.24,z), stain(), .01)
            runoff("scupper_rust", lambda across,down:(.432,-.27-down,z+across),
                   .33, {0:1.32,-4:1.11,4:.91}[z], (1,0,0))
        for z,length in ((-3.46,.94),(.77,1.31),(4.30,.65)):
            bed = [(-.548,.252,z-length),(-.39,.253,z-.37*length),
                   (-.37,.255,z+.13*length),(-.548,.252,z+length),
                   (-.587,.217,z+.46*length),(-.582,.221,z-.65*length)]
            patch = mesh("sand_on_chamfer",bed,[(0,1,2,3),(0,3,4,5)],sand())
            face_out(patch,(0,1,0))
            paint_vertices(patch,[CAST,SILT,blend(SILT,CAST,.17),CAST,SILT,SILT])
        for z in (-4,0,4):
            kit.box("kerb_joint", (.502,.003,.034), (-.26,.2509,z), stain(), 0)
            mesh("chamfer_joint",[(-.5998,.201,z-.015),(-.5502,.2505,z-.015),
                 (-.5502,.2505,z+.015),(-.5998,.201,z+.015)],[(0,1,2,3)],stain())
        kit.box("back_of_edge",(.095,1.57,12),(.0475,-.955,0),cement(),0)


def guard_rail():
    rail()
    # A shallow, wind-built lip before the shoulder drops to the wash.
    section = [(-.27,-.015), (0,.055), (.24,.13), (.47,.085),
               (1.5,-.55), (1.5,-.60), (0,-.075), (-.27,-.06)]
    # Cross-sections agree at both ends. Shallow scallops between the posts
    # catch sand on the crest without changing the plane of the downhill toe.
    stations = [(-6,0),(-4.8,.06),(-3.6,-.04),(-2.1,.05),
                (-.7,-.037),(1.1,.063),(2.6,-.032),(4.45,.040),(6,0)]
    rings = [[(x+(shift if i in (2,3) else 0),
               y+(shift*.70 if i in (1,2,3) else 0),z)
              for i,(x,y) in enumerate(section)] for z,shift in stations]
    loft("wind_piled_verge", rings, sand())
    # Small flat stones settle into the sand ridge, well below the steel.
    for z,x,r in ((-4.61,.44,.073),(-4.43,.47,.053),(-2.48,.22,.082),
                  (.73,.30,.063),(3.84,.45,.077),(4.02,.41,.041)):
        height = .125 if x < .40 else .095
        kit.cyl("washed_gravel",r,.038,(x,height,z),
                kit.mat("rock_ochre",(.76,.47,.24),.9),"y",5,0,False,r*.68)
    for i,(a,b) in enumerate(zip(section[:4],section[1:5])):
        hull = [a,b,(b[0],b[1]-.055),(a[0],a[1]-.055)]
        kit.hull_prism("verge_%d" % i, hull, 12, axis="z")


def guard_rail_end():
    # The terminal pulls away from traffic, rolling the tail into a ground anchor.
    stations = [(0,0,0,1), (.8,0,0,1), (1.65,.07,-.08,.95),
                (2.5,.21,-.24,.82), (3.3,.43,-.46,.63), (4,.66,-.61,.24)]
    sheet_wear("turned_down_beam", stations, [(.44,.33,(0,0,1))])
    for i, ((a,x0,y0,h0),(b,x1,y1,h1)) in enumerate(zip(stations, stations[1:])):
        # Split the long flare so its envelope follows both lateral and vertical bends.
        for j in range(2):
            f0, f1 = j/2, (j+1)/2
            z0,z1 = a+(b-a)*f0, a+(b-a)*f1
            low0,low1 = .61+y0+(y1-y0)*f0, .61+y0+(y1-y0)*f1
            high0 = low0+.39*(h0+(h1-h0)*f0)
            high1 = low1+.39*(h0+(h1-h0)*f1)
            mid_x = -.24 + x0+(x1-x0)*(f0+f1)/2
            kit.hull_prism("flare_%d_%d" % (i,j), [(z0,low0),(z1,low1),
                           (z1,high1),(z0,high0)], .12, mid_x, "x")
    wear_from_splice(.70)
    wear_from_splice(2.50, .21, -.24, .82, -1)
    # The final folded hem enters a shoe with a raised keeper, cast into the soil.
    kit.box("keeper",(.25,.055,.09),(.355,.102,3.84),steel(),.015)
    kit.cyl("anchor_nut",.042,.026,(.430,.081,3.78),steel(),"y",6,0)
    kit.cyl("anchor_nut",.042,.026,(.218,.081,3.83),steel(),"y",6,0)
    # The pressed end is pinned to a bedded anchor shoe.
    solid_box("anchor_shoe", (.34,.065,.32), (.342,.0325,3.80),rust(),.024)
    for z in (.68,.84):
        kit.cyl("splice_head",.038,.025,(-.304,.910,z),rust(),"x",8,0)
    rail_post(.95, top=.93)
    rail_post(2.55, top=.65, x=.12)


def span(lanes):
    width = 3.6*lanes+2.4
    drains = {2:(-4.18,-.21,3.57),3:(-4.69,.66,4.12),4:(-3.76,-.71,3.73)}[lanes]
    stained_slab(width, drains)
    kit.hull_box("slab", (width,.40,12), (0,-.25,0))
    # Cast diaphragms brace the webs, inset below the top flange.
    for z in (-3,3):
        solid_box("diaphragm_%s" % z,(width-1.65,.57,.26),(0,-.73,z),cement(),.04)
    for sign in (-1,1):
        for z in drains:
            mesh("wet_arris", [(sign*(width/2-.005),-.385,z-.18),
                 (sign*(width/2-.005),-.385,z+.12),(sign*(width/2-.081),-.447,z+.095),
                 (sign*(width/2-.081),-.447,z-.12)],[(0,1,2,3)],stain())
    for i in range(lanes+1):
        pitch = (width-1.65)/lanes
        x = -pitch*lanes/2+i*pitch
        section = [(x-.71,-.44),(x+.71,-.44),(x+.28,-.72),
                   (x+.22,-1.54),(x+.16,-1.60),(x-.16,-1.60),
                   (x-.22,-1.54),(x-.28,-.72)]
        web = profile("t_web", section, 12, 0, cement())
        web.data.materials.append(stain())
        for polygon in web.data.polygons:
            if polygon.center.z < -1.53:
                polygon.material_index = 1
        if i in (0,lanes):
            outer = -1 if i == 0 else 1
            with kit.looks_only():
                for z in drains:
                    # Each iron bleed continues onto the outer inclined web.
                    def face(across,down):
                        return (x+outer*(.2825-.06*down/.82),-.72-down,z+across)
                    runoff("outer_web_runoff",face,.33,.76,(outer,0,0),.94)
        kit.hull_prism("web_%d" % i, section, 12, axis="z")
        for side in (-1,1):
            for z in (-4.4,-1.4,1.6,4.6):
                # Shallow pockets left behind by the shuttering ties.
                xface = x+side*.268
                kit.cyl("form_tie",.048,.012,(xface,-.92,z),stain(),"x",7,0)
        for z in (-3,3):
            # Water tracks down the web from the transverse diaphragm.
            for side in (-1,1):
                points = [(x+side*.284,-.72,z-.16),(x+side*.284,-.72,z+.16),
                          (x+side*.241,-1.28,z+.085),(x+side*.231,-1.42,z-.04)]
                mesh("web_drain_wash",points,[(0,1,2,3)],stain())


def bent(lanes):
    half = 1.8*lanes+1.2
    count = 2 if lanes == 2 else 3
    outer = half-1.10
    centers = [-outer + 2*outer*i/(count-1) for i in range(count)]
    solid_box("cap", (2*half, .80, 2.4), (0,-2,0), cement(), .07)
    # Cap runoff leaves an uneven wash under the narrow drip course.
    for face in (-1,1):
        kit.box("cap_drip_course",(2*half-.14,.10,.05),(0,-2.21,face*1.166),stain(),.018)
    radius = .86
    spring = -6.9
    for i,x in enumerate(centers):
        solid_box("shaft_%d" % i,(radius*2,37.6,1.76),(x,-21.20,0),cement(),.095)
        # The shuttering lifts leave dark, broken horizontal pour joints.
        for y in (-7.1,-12.3,-17.5,-22.7,-27.9,-33.1,-38.3):
            kit.box("form_joint",(2*radius-.16,.047,1.782),(x,y,0),stain(),.014)
        with kit.looks_only():
            for sign in (-1,1):
                # Cap end and springing are distinct sources. The rain picks up
                # iron at the lip and leaves a cold dark run beside it.
                runoff("cap_end_run",lambda u,d:(x+u,-2.42-d,sign*.885),
                       .67,2.44+.50*((i+lanes)%3),(0,0,sign))
                for side in (-1,1):
                    if (i == 0 and side == -1) or (i == count-1 and side == 1):
                        continue
                    runoff("spring_run",lambda u,d:(x+side*.56+u,spring+.04-d,sign*.885),
                           .22,1.9+.71*((i+side)%3),(0,0,sign))
            # Each side receives a single wash. Keep both broad elevations clear
            # so the springing stains taper independently around the corner.
            for side in (-1,1):
                runoff("side_run",lambda u,d:(x+side*(radius+.003),spring+.16-d,u),
                       .64,2.7+.38*(i%2),(side,0,0))
        foot = [(x-radius,-30),(x+radius,-30),(x+radius+.21,-39.55),
                (x+radius+.21,-40),(x-radius-.21,-40),(x-radius-.21,-39.55)]
        sanded_foot("battered_foot",x,radius)
        kit.hull_prism("foot_%d" % i, foot,1.86,axis="z")
    for i,(x0,x1) in enumerate(zip(centers, centers[1:])):
        left,right = x0+radius,x1-radius
        mid,rx = (left+right)/2,(right-left)/2
        arc = [(mid-rx*math.cos(math.pi*j/12), spring+3.8*math.sin(math.pi*j/12))
               for j in range(13)]
        # Proud moulded band following the intrados on both elevations.
        trim = [(mid-(rx+.26)*math.cos(math.pi*j/12),
                 spring+4.10*math.sin(math.pi*j/12)) for j in range(13)]
        for face in (-1,1):
            for j in range(12):
                panel = [arc[j],arc[j+1],trim[j+1],trim[j]]
                profile("arch_border",panel,.095,face*.90,stain())
        for j,(a,b) in enumerate(zip(arc,arc[1:])):
            panel = [a,b,(b[0],-2.40),(a[0],-2.40)]
            concrete = profile("spandrel", panel, 1.76, 0, cement())
            concrete.data.materials.append(stain())
            for poly in concrete.data.polygons:
                if poly.normal.z < -.01:
                    poly.material_index = 1
            kit.hull_prism("arch_%d_%d" % (i,j), panel, 1.76, axis="z")


def sand_drift(variant):
    wide, long = (1.5,6) if variant == "a" else (2.2,10)
    rows = 40
    phase = .56 if variant == "a" else 1.96
    lobes = []
    for i in range(rows+1):
        t = i/rows
        crest = (.68 + .19*math.sin(2*math.tau*t+phase)
                 + .16*math.cos(3*math.tau*t-phase) + .06*math.sin(7*math.tau*t))
        lobes.append(max(.012,math.sin(math.pi*t)**.72*crest))
    peak = max(lobes)
    fractions = (0,.15,.40,.66,.82,1)
    points, alpha, faces = [], [], []
    for i,lobe in enumerate(lobes):
        t = i/rows
        for j,f in enumerate(fractions):
            x = -wide*lobe/peak*f
            z = long*(t-.5)
            y = .007+.018*(1-f)*math.sin(math.pi*t)
            points.append((x,y,z))
            alpha.append(min(1,(1-f)*4) * min(1,.16+i*.4,.16+(rows-i)*.4))
            if i and j:
                k = len(points)-1
                m = len(fractions)
                faces.append((k-1,k,k-m,k-m-1))
    mat = sand()
    mat.surface_render_method = "DITHERED"
    drift = fade(mesh("windblown_sand", points, faces, mat), alpha)
    # Wind combs a darker tail behind each ridge. The colour field follows the
    # sweeps diagonally while opacity breaks the blowout into fine streaks.
    for index, color in enumerate(drift.data.color_attributes.active_color.data):
        i,j = divmod(index,len(fractions))
        t,f = i/rows,fractions[j]
        sweep = math.sin(math.tau*(3.7*t-.61*f)+phase)
        ribs = max(0,math.cos(math.tau*(8*t-.28*f)-phase))**3
        shade = .92+.085*sweep+.045*ribs
        alpha_here = alpha[index] * (1-.43*ribs*f)
        color.color_srgb = (.80*shade,.52*shade,.30*shade,alpha_here)
    kit.no_collision("Thin surface dressing on the road shoulder; the road supplies collision.")


def road_context(width, z, length, road_x=0, height=0):
    """Road and van witnesses shown only by the truck-roof camera."""
    first = len(kit.parts)
    asphalt = kit.mat("asphalt_old", (.42,.41,.42), .9)
    paint = kit.mat("paint_faded", (.82,.78,.70), .8)
    kit.box("road_witness", (width,.08,length), (road_x,height-.041,z), asphalt, 0)
    for x in (-width/2+.65,width/2-.65):
        kit.box("edge_paint",(.12,.006,length),(road_x+x,height,z),paint,0)
    if width > 9:
        for x in (-1.8,1.8):
            for mark in range(-12,16,12):
                kit.box("lane_mark",(.16,.006,4),(road_x+x,height,mark),paint,0)
    vz = z-6
    kit.box("van_witness", (2.5,3.2,5.1), (road_x,height+1.6,vz),
            kit.mat("scale_van", (.74,.72,.67), .73),.065)
    for side in (-1,1):
        kit.box("van_tail_frame",(.07,3.11,.046),(road_x+side*1.19,height+1.59,vz+2.55),
                rust(),.008)
        kit.box("van_tail_lens",(.31,.12,.06),(road_x+side*.91,height+.45,vz+2.57),
                kit.mat("scale_tail",(.60,.18,.12),.5),.012)
    camera_only(kit.parts[first:])


def camera_only(witnesses):
    def camera_witnesses(scene, *_):
        for obj in witnesses:
            obj.hide_render = scene.camera.data.type != "PERSP" or scene.camera.data.lens != 18
    bpy.app.handlers.render_pre.append(camera_witnesses)


def side_context(name):
    from mathutils import Matrix
    road_context(13.2, -6, 60, road_x=-6.6)
    if name not in ("w2_guard_rail","w2_deck_edge"):
        # Continue the rail upstream of the joint or just beyond the sand toe.
        first = len(kit.parts)
        shape_count = len(kit.hull["shapes"])
        guard_rail()
        # hull_record shares this list with the wireframe renderer.
        del kit.hull["shapes"][shape_count:]
        delta_z = -6 if name == "w2_guard_rail_end" else 0
        for obj in kit.parts[first:]:
            obj.location += kit.g(0,0,delta_z)
        camera_only(kit.parts[first:])
        return
    # The other lengths are review-only linked copies of this exact export.
    # The near copy meets the piece under review at z=+6.
    root = bpy.data.objects[name]
    witnesses = []
    for x, yaw, stations in ((0,0,(-24,-12,12)),(-13.2,180,(-24,-12,0,12))):
        for z in stations:
            pose = Matrix.Translation(kit.g(x,0,z)) @ Matrix.Rotation(math.radians(yaw),4,'Z')
            for part in root.children:
                duplicate = bpy.data.objects.new("adjacent_tile",part.data)
                bpy.context.collection.objects.link(duplicate)
                duplicate.matrix_world = pose @ part.matrix_world
                witnesses.append(duplicate)
    camera_only(witnesses)
