"""Cast concrete and service hardware for the Night Shift viaduct, in Godot metres."""
import math

import kit
from props import circuit, mesh


def concrete():
    return kit.mat("port_precast", "AC9F8F", .88)


def toe():
    return kit.mat("spray_darkened_cast", "82786C", .83)


def steel():
    return kit.mat("galvanized_steel", "687071", .46, .54)


def gasket():
    return kit.mat("expansion_rubber", "33312F", .86)


def amber():
    return kit.mat("orange_reflector", "FF751E", .32, .13, 1.35)


def loft(name, rings, material):
    """Join matching cross-sections, retaining sharp longitudinal arrises."""
    n = len(rings[0])
    faces = [tuple(reversed(range(n)))]
    for j in range(len(rings)-1):
        for i in range(n):
            k = (i+1) % n
            faces.append((j*n+i, j*n+k, (j+1)*n+k, (j+1)*n+i))
    faces.append(tuple(range((len(rings)-1)*n, len(rings)*n)))
    return mesh(name, [v for ring in rings for v in ring], faces, material)


# Half-width at each break in the New Jersey section. The foot takes wheel
# strikes, the shoulder leans back, then the upper face is almost vertical.
PROFILE = [(0,.289),(.026,.300),(.146,.300),(.305,.207),
           (.350,.193),(.993,.166),(1.074,.166),(1.1,.142)]
JOINTS = (-4, 0, 4)


def barrier_section(cx, recess=0):
    right = [(cx+w-recess, max(0,y-recess)) for y,w in PROFILE]
    return right + [(2*cx-x,y) for x,y in reversed(right)]


def barrier_cast(cx):
    sections = [(-6,0)]
    for z in JOINTS:
        sections.extend([(z-1.22,0),(z-.98,0),(z-.045,0),(z-.015,.019),
                         (z+.015,.019),(z+.045,0),(z+.49,0),(z+.67,0)])
    sections.append((6,0))
    rings = [[(x,y,z) for x,y in barrier_section(cx,depth)] for z,depth in sections]
    # Cast surface colours are vertex data. A dark wash remains beneath the
    # arris at each joint and drains down in two uneven streaks per casting.
    cement = kit.mat("washed_precast", "AEA394", .86)
    body = loft("precast_barrier", rings, cement)
    colors = body.data.color_attributes.new(name="cast_tint",type="BYTE_COLOR",domain="POINT")
    nodes = cement.node_tree.nodes
    attr = nodes.get("Cast tint") or nodes.new("ShaderNodeVertexColor")
    attr.name, attr.layer_name = "Cast tint", colors.name
    shader = nodes["Principled BSDF"]
    cement.node_tree.links.new(attr.outputs["Color"], shader.inputs["Base Color"])
    for v,entry in zip(body.data.vertices,colors.data):
        z, y = -v.co.y, v.co.z
        local = (z+2)%4-2
        wash = (.11 if abs(local+.98)<.025 else .07 if abs(local-.49)<.025 else 0)
        shade = .74+.22*y - wash*min(y*3,1)
        if y > 1.07:
            shade = 1.07
        entry.color_srgb = (.72*shade, .67*shade, .60*shade, 1)

    body.data.materials.append(toe())
    body.data.materials.append(gasket())
    for p in body.data.polygons:
        if any(abs(-p.center.y-z) < .013 for z in JOINTS):
            p.material_index = 2
        elif p.center.z < .17:
            p.material_index = 1
    # Two convex prisms follow the shoulder break in the concrete profile.
    for name,levels in (("foot", PROFILE[:4]), ("wall", PROFILE[3:])):
        outline = [(cx+w,y) for y,w in levels]+[(cx-w,y) for y,w in reversed(levels)]
        kit.hull_prism(name,outline,12,axis="z")


def ribbon(name, cx, sign, height=.919):
    # Both ends have the same square cut so the rail continues across tiles.
    kit.box("reflector_channel",(.018,.155,12),(cx+sign*.177,height-.001,0),gasket(),0)
    lenses = []
    for start,end in zip((-6,-3.975,.025,4.025),(-4.025,-.025,3.975,6)):
        lenses.append(kit.box("prismatic_insert",(.019,.109,end-start),
                              (cx+sign*.189,height,(start+end)/2),amber(),0))
    for z in JOINTS:
        # Retroreflective tabs catch more headlight than the longitudinal
        # band. They give the eye a measured pulse without breaking the line.
        lenses.append(kit.box("reflector_tab",(.006,.105,.31),
                              (cx+sign*.200,height,z+.225),
                              kit.mat("amber_catseye","FFA944",.25,.12,2.8),0))
    circuit(name,lenses)


def deck_edge():
    barrier_cast(-.30)
    ribbon("light_strip",-.30,-1)
    # This is the outboard cladding of the level's structural deck. Its folded
    # skins and service line stay clear of the playable barrier hull.
    with kit.looks_only():
        kit.box("coping",(.50,.16,12),(.25,-.08,0),concrete(),0)
        kit.box("inside_return",(.095,1.66,12),(.0475,-.97,0),toe(),0)
        kit.box("fascia_skin",(.12,1.64,12),(.39,-.98,0),concrete(),0)
        kit.box("soffit_return",(.46,.09,12),(.23,-1.755,0),toe(),0)
        kit.cyl("conduit",.038,12,(.46,-1.13,0),steel(),"z",8,0)
        for z in JOINTS:
            kit.box("scupper_rebate",(.042,.23,.82),(.448,-.44,z),toe(),.010)
            kit.box("outlet",(.018,.145,.67),(.471,-.445,z),gasket(),.006)
            for off in (-.15,.15):
                kit.box("scupper_web",(.023,.14,.026),(.473,-.445,z+off),steel(),0)
            kit.cyl("conduit_saddle",.049,.085,(.45,-1.13,z+.46),steel(),"z",10,0)


def barrier():
    barrier_cast(0)
    ribbon("light_strip_l",0,-1)
    ribbon("light_strip_r",0,1)


def barrier_end():
    yellow = kit.mat("impact_yellow", "F6BD28", .43, .16)
    heights = [(0,1.1),(.35,1.1),(3.42,.31),(3.96,.30),(3.998,.29)]
    rings = [[(x,y*h/1.1,z) for x,y in barrier_section(0)] for z,h in heights]
    body = loft("terminal_casting",rings,concrete())
    body.data.materials.append(yellow)
    for p in body.data.polygons:
        if -p.center.y > 3.4:
            p.material_index = 1
    # A foot and a narrower sloping crown approximate the changing section.
    for i, (za,ha) in enumerate(heights[:-1]):
        zb,hb = heights[i+1]
        for name,w,level,low in (("foot",.56,.27,0),("crown",.355,1,.27)):
            kit.hull_prism(f"{name}_{i}",[(za,low*ha),(zb,low*hb),
                           (zb,level*hb),(za,level*ha)],w,axis="x")
    # The strip descends with the crown and terminates at the steel shoe.
    for sign in (-1,1):
        lens_rings = []
        for z,h in heights[:3]:
            lens_rings.append([(sign*x,y*h/1.1,z) for x,y in
                               ((.18,.86),(.194,.86),(.194,.973),(.18,.973))])
        loft("light_strip_"+("l" if sign<0 else "r"),lens_rings,amber())
        for z in (3.50,3.73):
            side = [(sign*.299,.029,z),(sign*.299,.029,z+.115),
                    (sign*.232,.078,z+.20),(sign*.232,.078,z+.084)]
            mesh("shoe_bar",side,[(0,1,2,3)],gasket())
    for sign in (-1,1):
        # Black chevrons fold over the impact shoe where a player on a van
        # sees its top before they see the face.
        for z in (3.47,3.70):
            points = []
            for dx,dz in ((0,.16),(.134,0),(.134,.080),(0,.24)):
                along = z+dz
                points.append((sign*dx,.315-.019*(along-3.42),along))
            mesh("shoe_crown_chevron",points,[(0,1,2,3)],gasket())
        # Converging black stripes on the removable yellow impact shoe.
        pts=[(sign*x,y,4) for x,y in [(.008,.088),(.149,.204),(.149,.129),(.008,.013)]]
        mesh("nose_chevron",pts,[(0,1,2,3)] if sign<0 else [(3,2,1,0)],gasket())
    for sign in (-1,1):
        kit.cyl("shoe_pin",.052,.014,(sign*.19,.14,3.60),steel(),"x",8,0)
    kit.box("lamp_shoe",(.26,.055,.26),(0,.397,3.19),gasket(),.022)
    kit.cyl("light_marker",.098,.080,(0,.448,3.19),amber(),"y",12,.012)


def paved_width(lanes):
    return 3.6*lanes+2.4


def span(lanes):
    w = paved_width(lanes)
    # A top flange and twin closed box webs share one continuous top surface.
    kit.box("deck_flange",(w,.38,12),(0,-.24,0),concrete(),0)
    kit.hull_box("deck_flange",(w,.38,12),(0,-.24,0))
    web_w = w*.33
    for sign,side in ((-1,"l"),(1,"r")):
        cx = sign*w*.238
        profile = [(-web_w/2-.09,-.425),(-web_w/2+.10,-1.72),(-web_w/2+.16,-1.8),
                   (web_w/2-.16,-1.8),(web_w/2-.10,-1.72),(web_w/2+.09,-.425)]
        kit.prism("box_girder",profile,12,(cx,0,0),concrete(),"z",0)
        kit.hull_box("box_"+side,(web_w,1.37,12),(cx,-1.115,0))
        lens = kit.mat("span_amber", "FF9539", .35, 0, 2.5)
        circuit("light_marker_"+side, [
            kit.box("marker_edge",(.014,.081,.30),(sign*(w/2-.008),-.27,0),lens,.003),
            kit.box("marker_soffit",(.11,.019,.30),(sign*(w/2-.18),-.445,0),lens,.004)])
        for z in JOINTS:
            # Locally thicken the sidewall at each diaphragm. The bottom
            # facet returns to the original elevation for the bearing seat.
            face = [(cx+sign*(web_w/2+u),y) for u,y in
                    ((.132,-.43),(.022,-1.60),(-.11,-1.77),(-.14,-1.74),(.042,-.43))]
            kit.prism("web_stiffener",face,.30,(0,0,z),toe(),"z",.012)
    # Shallow diaphragms reach between the box webs. Each has its own
    # underside silhouette without hanging lower than the bearing soffits.
    for z in JOINTS:
        gap = w*.476 - web_w
        kit.box("diaphragm",(gap+.22,.73,.28),(0,-.795,z),concrete(),.045)
        kit.hull_box("diaphragm_"+str(z),(gap+.22,.73,.28),(0,-.795,z))
        kit.box("cross_rib",(w-.18,.115,.29),(0,-.4875,z),toe(),.026)
    kit.cyl("storm_drain",.085,12,(w*.456,-.468,0),steel(),"z",10,0)
    for z in JOINTS:
        kit.cyl("split_collar",.099,.12,(w*.456,-.468,z+.31),steel(),"z",10,0)
    # A charcoal drip edge on the underside makes the slab lip legible at dusk.
    for sign in (-1,1):
        kit.box("drip_nosing",(.085,.055,12),(sign*(w/2-.052),-.441,0),toe(),0)


def pier(lanes):
    half = paved_width(lanes)/2
    profile = [(-half,-1.94),(-half,-2.43),(-half+.24,-2.66),
               (-1.46,-3.98),(1.46,-3.98),(half-.24,-2.66),(half,-2.43),(half,-1.94)]
    kit.prism("hammerhead",profile,2.2,(0,0,0),concrete(),"z",.055)
    kit.hull_prism("cap",profile,2.2,axis="z")
    # The shaft is poured in lifts. Grooves stop short of the broad chamfers
    # so the edges read as a single continuous column from the lower road.
    chamfer = [(-1.13,-.9),(1.13,-.9),(1.30,-.75),(1.30,.75),
               (1.13,.9),(-1.13,.9),(-1.30,.75),(-1.30,-.75)]
    levels = [(-34,1)]
    for y in (-31,-27,-23,-19,-15,-11,-7):
        levels.extend([(y-.028,1),(y-.010,.984),(y+.010,.984),(y+.028,1)])
    levels.append((-3.90,1))
    shaft = loft("lift_cast_shaft",[[(x*d,y,z*d) for x,z in chamfer] for y,d in levels],concrete())
    shaft.data.materials.append(toe())
    for face in shaft.data.polygons:
        if abs((face.center.z+1)%4-2) < .02:
            face.material_index = 1
    kit.hull_box("column",(2.6,30.1,1.8),(0,-18.95,0))
    for sign,side in ((-1,"l"),(1,"r")):
        x = sign*half*.476
        kit.box("bearing_pad",(1.39,.08,1.28),(x,-1.90,0),gasket(),.018)
        kit.box("bearing_plate",(1.48,.06,1.36),(x,-1.83,0),steel(),.012)
        # A red return on each corner of the cap reads on the approach as
        # well as directly abreast of the head, beneath the deck cladding.
        lenses = []
        red = kit.mat("obstruction_red","FF3020",.28,.05,4.1)
        for along in (-1,1):
            kit.box("cast_lamp_seat",(.63,.26,.035),
                    (sign*(half-.45),-2.27,along*1.10),gasket(),.014)
            lenses.append(kit.box("clearance_lens",(.48,.14,.023),
                                  (sign*(half-.45),-2.27,along*1.125),red,.009))
        circuit("light_marker_"+side,lenses)
        for along in (-1,1):
            kit.box("cap_drip",((half-.85),.067,.037),
                    (sign*(half/2-.12),-2.12,along*1.104),toe(),.009)


def retaining_wall():
    kit.box("precast_wall",(.37,8.2,12),(.185,-5.9,0),concrete(),0)
    for z in JOINTS:
        # The pilaster stops at the pocket on both sides of the reflector.
        for bottom,top in ((-10,-9.215),(-8.985,-2.02)):
            kit.box("pilaster",(.20,top-bottom,.427),(.39,(top+bottom)/2,z),toe(),.022)
    # Three stacked precast courses between the vertical ribs. Flush inside
    # faces meet the fill while the outboard side carries the runoff channels.
    for y in (-8.68,-6.015,-3.35):
        for start,end in ((-6,-4),(-4,0),(0,4),(4,6)):
            lo = start + (.018 if start > -6 else 0)
            hi = end - (.018 if end < 6 else 0)
            material = (kit.mat("splash_course","958D80",.88) if y < -8 else concrete())
            kit.box("course_face",(.043,2.61,hi-lo),(.386,y,(lo+hi)/2),material,0)
    for z in (-5.2,-1.2,2.8):
        # Damp runoff follows a tapered path from the drain, ending
        # in an uneven tongue down the darker splash course.
        track = [(z-.089,-8.015),(z+.095,-8.015),(z+.074,-8.49),
                 (z+.031,-8.73),(z+.008,-8.46),(z-.037,-8.95),(z-.058,-8.40)]
        kit.prism("lime_runoff",track,.002,(.410,0,0),
                  kit.mat("damp_trace","7D786A",.87),"x",0)
        kit.cyl("weep_sleeve",.10,.017,(.414,-8.0,z),steel(),"x",12,0)
        kit.cyl("weep_recess",.073,.018,(.424,-8.0,z),gasket(),"x",12,0)
    # A pair of cast lips shields the recessed lower-road lens from a
    # glancing wheel. Its glass, orange and 4 m pitch match the divider.
    kit.box("reflector_bed",(.063,.216,12),(.419,-9.1,0),toe(),0)
    for y in (-9.195,-9.005):
        kit.box("reveal_lip",(.085,.045,12),(.434,y,0),concrete(),0)
    ribbon("light_strip",.260,1,height=-9.1)
    coping = [(0,-2.03),(.446,-2.03),(.446,-1.985),(.478,-1.976),
              (.50,-1.953),(.50,-1.827),(.472,-1.8),(0,-1.8)]
    kit.prism("limestone_coping",coping,12,(0,0,0),
              kit.mat("pale_capstone","CDC5B4",.75),"z",0)
    kit.hull_box("wall",(.5,8.2,12),(.25,-5.9,0))


def joint(width):
    """Two interlocked steel combs above a continuous elastomer trough."""
    kit.no_collision("Flush expansion hardware; the level's road owns the surface.")
    kit.box("rubber_trough",(width,.007,.5),(0,.0035,0),gasket(),0)
    count = round(width/.30)
    pitch = width/count
    for sign in (-1,1):
        rail_end,root,tip = .249,.082,-.067
        verts, faces = [], []
        for j in range(count):
            x = -width/2 + j*pitch
            # Both halves end on a complete pitch. Rotating the comb 180°
            # places the second set of fingers in the first set of slots.
            profile = [(0,rail_end),(pitch,rail_end),(pitch,root),(.49*pitch,root),
                       (.44*pitch,tip),(.15*pitch,tip),(.10*pitch,root),(0,root)]
            pts = [(sign*(x+dx),.016,sign*z) for dx,z in profile]
            face = tuple(range(len(verts),len(verts)+len(pts)))
            verts.extend(pts)
            faces.append(face)
        mesh("finger_plate",verts,faces,kit.mat("finger_steel","565D60",.51,.57))
        for j in range(count):
            x = -width/2 + j*pitch
            # Polished contact patch runs along each tapered finger. It is
            # slightly narrower at the tip to keep the rubber gap showing.
            patch = [(sign*(x+pitch*a),.018,sign*b) for a,b in
                     ((.146,.065),(.444,.078),(.406,-.058),(.184,-.052))]
            mesh("polished_finger",patch,[(0,1,2,3)],
                 kit.mat("tyre_polished_steel","A4A69D",.46,.43))
        # Flush counterbores in the broad heel on each side of the trough.
        for j in range(1,count,3):
            x = sign*(-width/2+(j+.5)*pitch)
            points = [(x+.030*math.cos(k*math.tau/8),.017,
                       sign*.18+.030*math.sin(k*math.tau/8)) for k in range(8)]
            mesh("counterbore",points,[tuple(reversed(range(8)))],gasket())
