"""Crest masonry and Dispatch spillway fittings in the Godot frame, travel -z."""
import math

import kit
from props import circuit, mesh

box, cyl, prism = kit.box, kit.cyl, kit.prism
PALETTE = {
    "concrete_old": ((.66, .62, .56), .85),
    "concrete_stain": ((.45, .42, .39), .9),
    "asphalt_old": ((.42, .41, .42), .9),
    "paint_faded": ((.82, .78, .70), .8),
    "steel_galv": ((.60, .61, .62), .45),
    "steel_rust": ((.48, .24, .13), .8),
    "dispatch_charcoal": ((.10, .11, .13), .5),
    "dispatch_yellow": ((.95, .70, .08), .5),
    "leaf_orange": ((.92, .42, .08), .6),
    "sand": ((.80, .52, .30), 1.0),
}


def mat(key):
    return kit.mat(key, *PALETTE[key])


def lamp(color):
    colors = {"amber": (1, .62, .10), "red": (1, .25, .05),
              "cyan": (.2, .9, 1), "green": (.2, 1, .4)}
    return kit.mat("spillway_lens_" + color, colors[color], .28, .10, 1.15)


def solid(name, size, center, material, bevel=.025):
    kit.hull_box(name, size, center)
    return box(name, size, center, material, bevel)


def faces(name, polygons, material):
    vertices, indices = [], []
    for polygon in polygons:
        start = len(vertices)
        vertices.extend(polygon)
        indices.append(tuple(range(start, len(vertices))))
    return mesh(name, vertices, indices, material)


def paint(name, outlines, y, material):
    return faces(name, [[(x, y, z) for x, z in p] for p in outlines], material)


def road_lines(length, y, first=2, period=12):
    lines = []
    for x in (-4.30, 4.30):
        lines.append([(x-.08, 0), (x+.08, 0), (x+.08, -length), (x-.08, -length)])
    for start in range(first, length, period):
        end = min(length, start+4)
        lines.append([(-.08, -start), (.08, -start), (.08, -end), (-.08, -end)])
    if length == 20:
        import w1_marks as marks
        chips = [marks.scratch(x,z,.12,.53) for x,z in
                 ((-4.30,-1.1),(-4.32,-5.7),(-4.28,-13.6),(4.31,-3.6),(4.28,-8.7),
                  (4.34,-16.8),(.04,-4.0),(-.066,-15.8))]
        stencil = marks.paint(lines,chips,name="road_paint")
        stencil.data.materials[0] = mat("paint_faded")
        stencil.location.z = y-marks.PAINT_HEIGHT
    else:
        paint("road_paint", lines, y, mat("paint_faded"))


def van(x, z, y=0):
    box("review_van", (2.5, 3.2, 5.1), (x, y+1.6, z), kit.mat("review_van", "B8ABA0"), .09)


def approach(x=0, z=7):
    box("approach", (9, .38, 14), (0, -.191, 7), mat("concrete_old"))
    van(x, z)


def beacon(suffix, x, y, z, radius, height):
    """A cast socket and a separately switched, stepped Fresnel lens."""
    iron = mat("dispatch_charcoal")
    cyl("beacon_socket", radius, height*.20, (x, y+height*.10, z), iron,
        "y", 16, .012)
    profile = [(height*h, radius*r) for h,r in (
        (.20,.88), (.32,.92), (.37,.86), (.54,.89), (.59,.83),
        (.76,.85), (.89,.73), (.98,.53), (1.0,.32))]
    ruby = kit.mat("beacon_ruby", "F0190E", .24, .08, 1.65)
    lens = kit.lathe("light_beacon"+suffix, profile, (x,y,z), ruby, "y", 16)
    lens.data.materials.append(kit.mat("beacon_focus", (1,.50,.15), .24, .08, 4.0))
    for face in lens.data.polygons:
        level = face.center.z/height
        if .37 < level < .54 or level > .99:
            face.material_index = 1
    kit.hull_box("beacon"+suffix, (radius*1.42,height,radius*1.42),
                 (x,y+height/2,z))


def side_girder(side, suffix):
    iron, yellow = mat("dispatch_charcoal"), mat("dispatch_yellow")
    x = side * 4.8
    # Rake the hinge end back from the axis so the top flange clears the
    # pier parapet all the way to +30 degrees.
    head = .54
    def top(d):
        return .9 - .4 * max(0, d-head) / (16-head)

    web = [(0,0), (-head,.78), (-16,.38), (-16,-.13), (0,-.13)]
    prism("side_web", web, .46, (x,0,0), iron, bevel=.018)
    flange = [(-head,.90), (-16,.50), (-16,.37), (-head+.075,.77)]
    prism("cap_flange", flange, .598, (x,0,0), iron, bevel=.016)
    box("heel_flange", (.60,.12,16), (x,-.09,-8), iron, .012)
    # Four short boxes approximate the continuously tapered top to 0.05 m.
    for i in range(4):
        start = head if i == 0 else 4*i
        end = 4*(i+1)
        middle = (start+end)/2
        h = top(middle)
        kit.hull_box(f"side_girder{suffix}_{i}", (.6,h+.15,end-start),
                     (x,(h-.15)/2,-middle))
    kit.hull_prism("hinge_heel"+suffix, [(0,-.15),(0,.0),(-head,.9),(-head,-.15)],
                   .60,x)
    # A sloping upper and lower edge on the same painted web gives every
    # band a clean termination under both flanges.
    for face_x in (x-.231, x+.231):
        bands = []
        for i in range(10):
            d = .20+i*1.52
            bands.append([(face_x,-.025,-d), (face_x,-.025,-(d+.78)),
                          (face_x,top(d+1.25)-.13,-(d+1.25)),
                          (face_x,top(d+.47)-.13,-(d+.47))])
        faces("web_bands", bands, yellow)
        normal = 1 if face_x>x else -1
        # Return the stripes over the exposed lip and both shoulders. The
        # charcoal crown stays continuous between them in the lifted pose.
        returns = []
        for i in range(10):
            d = .67+i*1.52
            edges = []
            for a,b,lift,inset in ((d,d+.78,-.125,.2995),
                                    (d+.04,d+.82,-.016,.2995),
                                    (d+.08,d+.86,.001,.279),
                                    (d+.26,d+1.04,.001,.046)):
                edges.append([(x+normal*inset,top(j)+lift,-j) for j in (a,b)])
            returns.extend([*a,*reversed(b)] for a,b in zip(edges,edges[1:]))
        faces("flange_bands", returns, yellow)
        for d in (4.1, 8.65, 12.95):
            h = top(d)-.18
            box("splice_plate", (.037,h,.44), (face_x+normal*.017,h/2,-d),
                mat("steel_galv"), .012)
            for dz in (-.126,.126):
                for bolt_y in (.09,h-.09):
                    cyl("splice_nut", .052,.033, (face_x+normal*.047,bolt_y,-d+dz),
                        iron, "x", 6, 0)
    # The wide outer cheek carries the sector below the two flanges.
    # Its tooth roots, raised rim and radial webs read as one casting.
    teeth = [(0,0)]
    for i in range(33):
        a = i*math.pi/64
        r = 1.19 if i%4 in (1,2) else 1.05
        teeth.append((-r*math.cos(a),-r*math.sin(a)))
    gear_x = side*4.92
    prism("drive_sector", teeth,.34,(gear_x,0,0),yellow,bevel=.005)
    core = [(0,0)] + [(-1.10*math.cos(i*math.pi/16),-1.10*math.sin(i*math.pi/16))
                      for i in range(9)]
    kit.hull_prism("quadrant"+suffix,core,.34,gear_x)
    inset = [(0,0)] + [(-.91*math.cos(i*math.pi/16),-.91*math.sin(i*math.pi/16))
                       for i in range(9)]
    prism("sector_web",inset,.018,(side*5.089,0,0),iron,bevel=0)
    for a in (.28,.79,1.30):
        rib = [(-r*math.cos(t),-r*math.sin(t)) for r,t in
               ((.23,a-.12),(.94,a-.07),(.94,a+.07),(.23,a+.12))]
        prism("sector_rib",rib,.016,(side*5.092,0,0),mat("steel_galv"),bevel=.004)
    beacon(suffix,x,top(15.62),-15.62,.29,.34)


def trunnion(side, suffix):
    """Split cast bearing case on a bedplate, with an exposed downstream pinion."""
    iron, yellow, steel = mat("dispatch_charcoal"), mat("dispatch_yellow"), mat("steel_galv")
    x = side*5.80
    z = -58.42
    solid("trunnion_foot"+suffix, (1.4,.24,3.16), (x,.12,z), iron, .045)
    # The broad shoulder carries the bearing and tapers out into anchor feet.
    casting = [(-1.41,.22), (1.42,.22), (1.21,.73), (.74,1.80),
               (.49,2.04), (-.47,2.04), (-1.02,1.36), (-1.36,.96)]
    prism("trunnion_casting",casting,.99,(x,0,z),iron,bevel=.052)
    kit.hull_prism("trunnion_case"+suffix,[(z+dz,y) for dz,y in casting],.99,x)
    cover = [(-.82,.76),(.95,.76),(.64,1.64),(.40,1.94),(-.39,1.94),(-.77,1.39)]
    for cheek in (-1,1):
        prism("bearing_cheek",cover,.08,(x+cheek*.51,0,z),yellow,bevel=.026)
        cyl("journal_flange",.47,.08,(x+cheek*.58,1.31,z+.11),iron,"x",16,.018)
        cyl("journal_cap",.27,.085,(x+cheek*.63,1.31,z+.11),steel,"x",12,.008)
        kit.hull_box("bearing"+suffix+str(cheek),(.18,.67,.67),
                     (x+cheek*.575,1.31,z+.11))
        for i in range(6):
            a = i*math.tau/6
            cyl("journal_nut",.057,.045,
                (x+cheek*.636,1.31+.365*math.sin(a),z+.11+.365*math.cos(a)),steel,"x",6,0)
    box("split_seam",(1.12,.10,1.72),(x,.76,z+.04),steel,.014)
    for end in (-1,1):
        for offset in (-.535,.535):
            cyl("hold_down",.116,.115,(x+offset,.281,z+end*1.19),steel,"y",6,.007)
    # The wheel sits on the side facing the leaf. The cutaway guard wraps
    # around its upper teeth, leaving the downstream part of the rim exposed.
    gear_z = -59.30
    gear_y = .98
    face_x = side*5.29
    teeth = []
    for i in range(14):
        for phase,r in ((.0,.52),(.20,.65),(.52,.65),(.74,.52)):
            a = (i+phase)*math.tau/14
            teeth.append((r*math.cos(a),r*math.sin(a)))
    prism("drive_pinion",teeth,.26,(face_x,gear_y,gear_z),steel,bevel=0)
    circle = [(.59*math.cos(i*math.tau/16),.59*math.sin(i*math.tau/16)) for i in range(16)]
    kit.hull_prism("pinion"+suffix,[(gear_z+dz,gear_y+y) for dz,y in circle],.26,face_x)
    cyl("pinion_web",.425,.045,(side*5.15,gear_y,gear_z),iron,"x",16,.008)
    cyl("keyed_spindle",.182,.047,(side*5.123,gear_y,gear_z),yellow,"x",8,.011)
    guard = []
    for r,angles in ((.71,range(0,151,15)),(.79,range(150,-1,-15))):
        guard.extend((r*math.cos(math.radians(a)),r*math.sin(math.radians(a))) for a in angles)
    prism("pinion_guard",guard,.31,(face_x,gear_y,gear_z),yellow,bevel=.009)
    for i in range(5):
        a, b = math.radians(i*30), math.radians((i+1)*30)
        pad = [(gear_z+r*math.cos(t),gear_y+r*math.sin(t)) for r,t in
               ((.70,a),(.79,a),(.79,b),(.70,b))]
        kit.hull_prism(f"pinion_guard{suffix}_{i}",pad,.31,face_x)
    # Vertical stripes on the upstream shoulder face the queue.
    bands = []
    for dx in (-.38,.10):
        bands.append([(x+dx,.80,z+1.18),(x+dx+.20,.80,z+1.18),
                      (x+dx+.36,1.68,z+.797),(x+dx+.16,1.68,z+.797)])
    faces("casting_bands",bands,yellow)
    # Offset the lamp toward the outside of the cap; the 5 m signal mast
    # otherwise occludes it from the approaching trailer.
    lamp_x = side*6.11
    solid("beacon_saddle"+suffix,(.91,.085,.85),(side*6.025,2.038,z),iron,.023)
    beacon(suffix,lamp_x,2.08,z,.38,.52)


def leaf():
    orange, iron = mat("leaf_orange"), mat("dispatch_charcoal")
    # Three longitudinal frames divide the replaceable grate cassettes.
    for x in (-2.12, 0, 2.12):
        box("cassette_runner",(.15,.06,15.84),(x,-.032,-8),kit.mat("rail_gunmetal","504943",.48,.35),.009)
    for d in (4,8,12):
        box("transom_cover",(8.55,.09,.16),(0,-.046,-d),mat("steel_galv"),.009)
    # A recessed catch pan sits under the open bar grid. The road and pad
    # share a flat load-bearing surface but retain a real .07 m relief.
    box("catch_pan", (9, .16, 16), (0, -.15, -8), iron, .022)
    kit.hull_box("deck", (9, .23, 16), (0, -.115, -8))
    for i in range(27):
        x = -4.32 + i * (8.64/26)
        box("bearing_bar", (.10, .073, 15.90), (x, -.039, -8), orange, .008)
    for i in range(41):
        box("cross_tie", (8.86, .042, .071), (0, -.025, -.10-i*.395), orange, .005)
    for x in (-4.38, 4.38):
        box("curb_plate", (.24, .206, 16), (x, -.107, -8), iron)
    for x in (-3.72, -1.25, 1.25, 3.72):
        profile = [(0,-.20), (-16,-.20), (-16,-.43), (-3,-1.2), (0,-1.2)]
        prism("taper_web", profile, .32, (x,0,0), iron, bevel=.025)
        for i in range(8):
            d = 1+2*i
            bottom = -1.20 + .77*max(0,d-3)/13
            kit.hull_box(f"girder_{x}_{i}", (.32,-.20-bottom,2), (x,(bottom-.20)/2,-d))
    for d in (1.6, 5.6, 9.6, 13.6):
        solid("diaphragm_"+str(d), (7.44,.26,.16), (0,-.34,-d), iron)
    for side, suffix in ((-1,"_l"),(1,"_r")):
        side_girder(side, suffix)
    # Full-width chevrons point toward the free end. The dark inlay remains
    # when the level switches off the amber circuit.
    stripes, inlay = [], []
    for z in (-8.02,-10.56,-13.10):
        p = [(-3.97,z), (0,z-1.62), (3.97,z), (3.97,z-.80), (0,z-2.42), (-3.97,z-.80)]
        inlay.append([(x, zz + (.0 if i < 3 else -.45)) for i,(x,zz) in enumerate(p)])
        stripes.append(p)
    paint("enamel_recess", inlay, -.0005, iron)
    paint("light_pad", stripes, .012, lamp("amber"))
    for x in (-4.13,4.13):
        box("pad_frame", (.09,.035,8), (x,-.018,-12), mat("dispatch_yellow"), .006)
    for side in (-1,1):
        face_x = side*3.89
        for z in (-3,-6,-9,-12):
            cheek = [(z+.70,-.28),(z+.45,-.60),(z-.66,-.60),(z-.80,-.28)]
            cover = mat("dispatch_yellow") if z in (-3,-9) else mat("steel_galv")
            prism("web_stiffener",cheek,.08,(face_x,0,0),cover,bevel=.014)
    road_lines(16, 0)
    # A hazard-striped kickplate closes the leading edge and shields the
    # red cartridges; its own transverse beam ties the four girders.
    solid("nosing",(8.95,.27,.22),(0,-.235,-15.886),iron,.027)
    markings = []
    for i in range(14):
        x = -4.32+i*.62
        markings.append([(x,-.338,-15.998),(x+.24,-.338,-15.998),
                         (x+.39,-.153,-15.998),(x+.15,-.153,-15.998)])
    faces("lip_warning",markings,mat("dispatch_yellow"))
    for side in (-1,1):
        x = side*4.38
        for z in (-.20,-3.9,-7.9,-11.9,-15.65):
            cyl("frame_bolt",.048,.021,(x,-.011,z),mat("steel_galv"),"y",6,.003)
    lenses = []
    for x in (-3.8,-2.3,-.8,.8,2.3,3.8):
        box("edge_cartridge", (1.12,.20,.43), (x,-.101,-15.775), iron)
        lenses.append(box("lens", (.81,.046,.26), (x,.018,-15.78), lamp("red"), .014))
    circuit("light_edge", lenses)
    box("light_sensor", (.48,.03,.12), (-4.19,-.016,-.29), lamp("cyan"), .009)
    kit.top("deck",-4.5,4.5,-16,0,0)
    kit.top("pad",-4.5,4.5,-16,-8,0)


def post(x, z, side=""):
    """Shared five-metre traffic head. Two independent front glazing circuits."""
    iron, yellow = mat("dispatch_charcoal"), mat("dispatch_yellow")
    def footing(label, size, y, material, bevel=.025):
        solid(label+side, size, (x,y,z), material, bevel)

    footing("sole", (.81,.12,.80), .06, iron)
    footing("plinth", (.63,.76,.62), .49, yellow, .065)
    footing("collar", (.54,.13,.55), .915, iron)
    footing("mast", (.24,2.95,.24), 2.43, mat("steel_galv"))
    bands = []
    for dz in (-.312,.312):
        for dx in (-.22, .09):
            bands.append([(x+dx,.16,z+dz),(x+dx+.11,.16,z+dz),
                          (x+dx+.30,.77,z+dz),(x+dx+.19,.77,z+dz)])
    faces("base_stripes", bands, iron)
    footing("head", (.79,1.50,.32), 4.25, iron, .10)
    box("cast_bezel", (.72,1.40,.06), (x,4.25,z+.155), kit.mat("cast_alloy", "675F52", .55,.25), .10)
    for name,y in (("stop",4.58),("go",3.91)):
        cyl("socket", .297, .081, (x,y,z+.214), iron, "z", 20, .014)
        cyl("light_"+name+side, .25, .043, (x,y,z+.267), lamp("red" if name=="stop" else "green"),
            "z", 24, .015)
        # The half-cylinder peak shades the lens but leaves its face open.
        hood = []
        for i in range(10):
            a,b = math.pi*i/10, math.pi*(i+1)/10
            hood.append([(x+.30*math.cos(k),y+.30*math.sin(k),z+reach)
                         for k,reach in ((a,.19),(b,.19),(b,.425),(a,.425))])
        with kit.looks_only():
            faces("visor", hood, iron)
    for dx in (-.31,.31):
        for y in (3.64,4.87):
            cyl("cover_screw", .030, .020, (x+dx,y,z+.195), mat("steel_galv"),"z",6,0)
    box("rear_cover", (.61,1.26,.055), (x,4.25,z-.169), iron,.07)
    for y in (3.82,3.94,4.06):
        box("rear_louvre", (.38,.046,.043), (x,y,z-.205), mat("steel_galv"),.008)
    kit.hull_box("lens_bank"+side,(.59,1.26,.14),(x,4.25,z+.22))
    box("clamp_plate",(.30,.40,.09),(x,2.79,z+.106),iron,.026)
    for y in (2.70,2.88):
        cyl("mast_clamp", .034,.026,(x,y,z+.157),mat("steel_galv"),"z",6,0)
    # Behind the head, a cast flared bell and its mount.
    footing("bell_mount", (.40,.22,.42), 3.17, iron)
    bell_x = x + (-.31 if side=="_l" else .31)
    box("bell_hanger",(.43,.085,.10),((x+bell_x)/2,3.47,z-.16),iron,.016)
    bell_z = z-.16
    kit.lathe("bell", [(0,.25),(.036,.26),(.10,.20),(.23,.14),(.29,.085)], (bell_x,3.21,bell_z),
              mat("steel_galv"), "y", 16)
    kit.hull_box("bell"+side,(.39,.27,.38),(bell_x,3.34,bell_z))
    sensor_name = "mast_identity" if side else "light_sensor"
    box(sensor_name, (.11,.08,.026), (x,3.18,z+.214), lamp("cyan"), .008)


def pier():
    concrete = kit.mat("spillway_concrete", "C1B8A4", .82)
    iron, yellow = mat("dispatch_charcoal"), mat("dispatch_yellow")
    solid("monolith", (11.30,13.45,60), (0,-7.275,-30), concrete, .05)
    solid("coping", (13,.55,60), (0,-.275,-30), concrete, .04)
    solid("toe", (13,.62,60), (0,-13.69,-30), concrete, .055)
    for side, suffix in ((-1,"_l"),(1,"_r")):
        # Construction lift lines and two pairs of plugged tie holes per bay.
        for y in (-3.1,-6.6,-10.1):
            box("lift_joint", (.018,.047,59.9),(side*5.652,y,-30),mat("concrete_stain"),0)
        for z in range(-3,-60,-6):
            for y in (-2.2,-5.7,-9.2):
                cyl("tie_plug",.10,.016,(side*5.654,y,z),mat("concrete_stain"),"x",8,0)
        # Wide pitched face on a blade buttress, cast level with the footing.
        section = [(side*5.65,-13.7),(side*6.5,-13.7),(side*6.5,-9),
                   (side*5.96,-1.35),(side*5.65,-1.35)]
        for i in range(5):
            z = -6-12*i
            prism("buttress",section,.96,(0,0,z),concrete,axis="z",bevel=.07)
            kit.hull_prism(f"fin{suffix}_{i}",section,.96,z,"z")
            for end in (-1,1):
                box("drain_spout",(.35,.19,.32),(side*6.29,-.58,z+end*1.5),iron,.025)
                kit.hull_box(f"spout{suffix}_{i}_{end}",(.35,.19,.32),(side*6.29,-.58,z+end*1.5))
        for z in (-6,-18,-30,-42,-54):
            box("cap_shoe",(.59,.10,.58),(side*4.8,1.048,z),mat("steel_galv"),.014)
        solid("parapet"+suffix,(.60,1.1,60),(side*4.8,.55,-30),concrete,.045)
        ribbons = [[(side*4.498,.64,0),(side*4.498,.86,0),
                    (side*4.498,.86,-60),(side*4.498,.64,-60)],
                   [(side*5.102,.64,-60),(side*5.102,.86,-60),
                    (side*5.102,.86,0),(side*5.102,.64,0)]]
        faces("light_strip"+suffix, ribbons, yellow)
        trunnion(side, suffix)
        post(side*5.70,-56.45,suffix)
    box("wearing_course",(9,.075,60),(0,-.037,-30),mat("asphalt_old"),.003)
    road_lines(60,.002,first=4)
    kit.top("road",-4.5,4.5,-60,0,0)
    for side in (-1,1):
        x = side*4.8
        box("joint_guard",(.59,.042,2.2),(x,1.076,-58.89),iron,.013)
        polygons = []
        for i in range(4):
            z = -57.91-.5*i
            polygons.append([(x-.235,z),(x+.235,z-.19),(x+.235,z-.41),(x-.235,z-.22)])
        # Wrap the livery onto the vertical inside wall where it is visible
        # from the trailer roof during the queue, right up to the hinge.
        paint("warning_stripes",polygons,1.10,yellow)
        wall = [[(side*4.496,.09,-57.8),(side*4.496,.96,-57.8),
                 (side*4.496,.96,-60),(side*4.496,.09,-60)]]
        faces("hinge_warning",wall,iron)
        stripes = []
        for i in range(4):
            z = -57.82-i*.48
            stripes.append([(side*4.494,.13,z),(side*4.494,.13,z-.22),
                            (side*4.494,.91,z-.54),(side*4.494,.91,z-.32)])
        faces("hinge_stripes",stripes,yellow)


def dust_cards():
    """Four faces with feathered, scalloped rims, one at either end of each parapet."""
    from props import fade, optical_material
    vertices, polygons, opacity = [], [], []
    count = 18
    for side in (-1,1):
        for end, z in ((-1,-19.07),(1,-.93)):
            start = len(vertices)
            for ring,alpha in ((.06,.78),(.56,.57),(1,0)):
                for i in range(count):
                    a = math.tau*i/count
                    lobe = 1 + .15*math.sin(5*a+side)
                    t = math.cos(a)*ring*lobe
                    vertices.append((side*(4.35+1.02*t), .86+.76*ring*lobe*math.sin(a), z-end*.82*t))
                    opacity.append(alpha)
            polygons.append(tuple(start+i for i in range(count)))
            for j in (0,1):
                for i in range(count):
                    a,b = start+j*count+i,start+j*count+(i+1)%count
                    polygons.append((a,b,b+count,a+count))
    ash = optical_material("crest_spindrift","CFA887",1,0)
    fade(mesh("fx_dust",vertices,polygons,ash), opacity)


def fracture():
    # A fault trace takes one continuous path over the asphalt, up the inner
    # wall, across the coping, down the outer parapet and onto the cornice.
    track = [(-5.5,-7.40),(-5.0,-7.65),(-4.78,-7.50),(-4.50,-7.76),
             (-3.85,-7.96),(-3.12,-7.78),(-2.91,-8.21),(-1.78,-8.49),
             (-1.30,-8.25),(-.92,-8.57),(.16,-8.82),(.50,-9.27),
             (1.58,-9.63),(2.24,-9.35),(2.81,-9.96),(3.92,-10.21),
             (4.50,-10.06),(4.76,-10.38),(5.0,-10.24),(5.5,-10.63)]
    polygons = []
    def ribbon(points, widths):
        for (a,wa),(b,wb) in zip(zip(points,widths),zip(points[1:],widths[1:])):
            polygons.append([(a[0],a[1],a[2]-wa),(b[0],b[1],b[2]-wb),
                             (b[0],b[1],b[2]+wb),(a[0],a[1],a[2]+wa)])
    ribbon([(x,.011,z) for x,z in track],[.044+.017*(i%3) for i in range(len(track))])
    for sign, z_in, z_out, z_end in ((-1,-7.76,-7.65,-7.4),(1,-10.06,-10.24,-10.63)):
        for xx,z in ((4.496,z_in),(5.003,z_out)):
            ribbon([(sign*xx,.00,z),(sign*xx,.38,z-.12),(sign*xx,.61,z+.07),
                    (sign*xx,.905,z)], [.055,.062,.047,.055])
        ribbon([(sign*4.496,.905,z_in),(sign*4.76,.905,z_in-.15),(sign*5.003,.905,z_out)],
               [.055,.06,.055])
        ribbon([(sign*5.498,-.02,z_end),(sign*5.498,-.34,z_end-.27),
                (sign*5.498,-.68,z_end-.19)], [.063,.038,.009])
    for x,z,sign in ((-2.91,-8.21,1),(.50,-9.27,-1),(3.92,-10.21,1)):
        ribbon([(x,.011,z),(x+.19,.011,z+sign*.44),(x+.65,.011,z+sign*.68),
                (x+.58,.011,z+sign*1.15)], [.053,.037,.029,.005])
    faces("fx_crack",polygons,kit.mat("fault_shadow","1A1717",1))


def crest_block():
    mortar, stone = mat("concrete_stain"), mat("concrete_old")
    warm = kit.mat("crest_ashlar_warm","A99883",.91)
    cool = kit.mat("crest_ashlar_shale","8C8882",.95)
    box("dam_core",(10.78,5.92,20),(0,-3.04,-10),mortar,.014)
    kit.hull_box("dam_core",(11,6,20),(0,-3,-10))
    for side in (-1,1):
        box("old_walk",(.996,.08,20),(side*4.998,-.04,-10),stone,.012)
    # The two staggered faces bed into the core. The outside of each stone
    # stays within x = ±5.5 and every course stops at the release plane.
    for side in (-1,1):
        for course in range(5):
            bounds = [0] + list(range(2 if course%2 else 4,20,4)) + [20]
            for i,(a,b) in enumerate(zip(bounds,bounds[1:])):
                material = (stone,warm,cool,stone,warm)[(2*i+3*course)%5]
                box("quoin",(.20,1.012,b-a-.034),
                    (side*5.395,-5.485+1.04*course,-(a+b)/2),material,.031)
        # Proud drip ledge above two recessed courses and a saddleback cap.
        box("string_course",(.29,.22,20),(side*5.35,-.82,-10),warm,.034)
        box("cornice",(.42,.51,20),(side*5.29,-.30,-10),stone,.055)
        kit.hull_box("parapet_"+str(side),(.50,.90,20),(side*4.75,.45,-10))
        box("kerb",(.48,.20,20),(side*4.75,.10,-10),mortar,.018)
        for i in range(5):
            z = -2-4*i
            box("parapet_stone",(.46,.57,3.978),(side*4.75,.47,z),
                (stone,warm,stone,cool,stone)[i],.038)
            box("capstone",(.5,.16,3.976),(side*4.75,.82,z),stone,.038)
        for i in range(10):
            z = -.38-1.95*i
            bounds = [(z,.72),(z-.22,.73),(z-.18,.53),(z-.15,.24),
                      (z-.09,.29),(z-.04,.61)]
            faces("parapet_seep", [[(side*4.519,y,zz) for zz,y in bounds]], mortar)
        for i in range(4):
            z = -2.5-5*i
            # Projecting corbels die into the top course. The scupper throat
            # above each has a mineral apron below its mouth.
            corbel = [(side*5.32,-1.18),(side*5.49,-.88),(side*5.49,-.73),(side*5.32,-.73)]
            prism("corbel",corbel,.63,(0,0,z),warm,axis="z",bevel=.0)
            box("scupper_throat",(.012,.16,.42),(side*5.494,-.36,z),mortar,.007)
        drips = []
        for i in range(8):
            z = -1.05-2.4*i
            width = .60 + .27*(i%3)
            bottom = -.97-.34*(i%4)
            drips.append([(side*5.497,-.74,z),(side*5.497,-.74,z-width),
                          (side*5.497,bottom+.11,z-width*.91),(side*5.497,bottom-.10,z-width*.74),
                          (side*5.497,bottom+.23,z-width*.54),(side*5.497,bottom-.33,z-width*.31),
                          (side*5.497,bottom-.17,z-width*.21)])
        faces("mineral_wash",drips,kit.mat("crest_seep","857867",.95))
    box("wearing_course",(9,.085,20),(0,-.042,-10),mat("asphalt_old"),.004)
    # Silt gathers clear of the wheel paths against the old kerbs.
    for sign in (-1,1):
        silt = []
        for i in range(5):
            z = -.6-3.7*i
            silt.append([(sign*4.49,z),(sign*4.49,z-2.6),
                         (sign*4.12,z-1.6),(sign*4.26,z-.97)])
        paint("kerb_silt",silt,.0016,kit.mat("road_dust","82796E",.96))
    road_lines(20,.003,first=3,period=10)
    kit.top("road",-4.5,4.5,-20,0,0)
    fracture()
    dust_cards()


def jet_seam():
    path = [(-1.2,.12),(-.90,.05),(-.67,.18),(-.36,-.01),(-.13,.09),
            (.17,-.13),(.48,-.06),(.70,-.22),(.94,-.12),(1.2,-.24)]
    def cut(width):
        return [[(x,z+width*math.sin(math.pi*i/(len(path)-1))) for i,(x,z) in enumerate(path)] +
                [(x,z-width*math.sin(math.pi*i/(len(path)-1))) for i,(x,z) in reversed(list(enumerate(path)))]]
    paint("welt",cut(.11),.005,mat("concrete_stain"))
    paint("wet_seam",cut(.079),.007,mat("dispatch_charcoal"))
    paint("fx_glow",cut(.035),.010,lamp("cyan"))



def jet():
    from props import optical_material
    # A split in the surface with a narrow inner wet edge; approach sees
    # a rough seam even while all three timed FX circuits are off.
    jet_seam()
    water = optical_material("spillway_water","86B7BD",.53,.10)
    foam = optical_material("aerated_water","D5ECE5",.82,.20)
    # Tangled sheets with different vertical phases share one switch.
    jet_parts = []
    for strand in range(5):
        angle = math.tau*strand/5
        vertices, panels = [], []
        heights = [0,1.1,3.4,6.2,8.6,9.4+.24*strand,10.4+strand*.26]
        for j,y in enumerate(heights):
            drift = .16 + .10*math.sin(.81*y+angle)
            cx,cz = drift*math.cos(angle+.17*y),drift*math.sin(angle+.17*y)
            radius = (.26,.33,.25,.29,.21,.16,.045)[j]
            for k in range(7):
                a = math.tau*k/7 + angle + .13*y
                vertices.append((cx+radius*math.cos(a),y,cz+radius*math.sin(a)))
                if j:
                    q = 7*(j-1)+k
                    q2 = 7*(j-1)+(k+1)%7
                    panels.append((q,q2,q2+7,q+7))
        jet_parts.append(mesh("upwelling",vertices,panels,foam if strand==2 else water))
    # The coherent core breaks into pale, falling globules at its crown.
    # Long lower streaks blend into progressively shorter, separate droplets.
    for i in range(38):
        a = i*2.39996
        y = 5.3 + i*.222
        radial = .28+.14*((i*7)%11)/10
        h = .60-.42*i/37
        x,z = radial*math.cos(a),radial*math.sin(a)
        drop = [(x,y+h,z),(x+.071,y,z),(x,y,z+.071),(x-.071,y,z),(x,y,z-.071),(x,y-h*.54,z)]
        triangles = [(0,1+k,1+(k+1)%4) for k in range(4)]
        triangles += [(5,1+(k+1)%4,1+k) for k in range(4)]
        jet_parts.append(mesh("foam_bead",drop,triangles,foam))
    ribbons = []
    for i in range(17):
        a = i*2.39996
        y = .25+.53*i
        # Short, broken rivulets pick up light on the outside of the core.
        streak = []
        for r,h,turn in ((.36,0,0),(.43,.44,.14),(.45,1.25,.26),(.39,1.53,.33),
                         (.42,1.16,.38),(.41,.36,.27)):
            streak.append((r*math.cos(a+turn),y+h,r*math.sin(a+turn)))
        ribbons.append(streak)
    jet_parts.append(faces("fast_foam",ribbons,foam))
    column = circuit("fx_jet",jet_parts)
    # Keep the composite burst precisely in its API envelope as the spray parts evolve.
    vertices = [v.co for v in column.data.vertices]
    for axis,diameter in ((0,1.2),(1,1.2),(2,14)):
        lo,hi = min(v[axis] for v in vertices),max(v[axis] for v in vertices)
        origin = 0 if axis==2 else -diameter/2
        for v in vertices:
            v[axis] = origin + diameter*(v[axis]-lo)/(hi-lo)
    bursts = []
    for i in range(12):
        a = math.tau*i/12
        def radial(radius,y,angle):
            return (radius*math.cos(angle),y,radius*math.sin(angle))
        bursts.append([radial(.33,.025,a-.28),radial(.80,.28,a-.15),
                       radial(1.12,.49+(i%3)*.11,a+.08),radial(.76,.11,a+.06),radial(.38,.027,a+.32)])
    for i in range(24):
        a,b = math.tau*i/24,math.tau*(i+.84)/24
        r = .96+.095*math.sin(3*a)
        bursts.append([radial(r,.026,a),radial(r+.095,.023,a),
                       radial(r+.095,.023,b),radial(r,.026,b)])
    faces("fx_spray",bursts,foam)
    kit.volume("jet_throw","throw",(2.4,14,2.4),(0,7,0))
    kit.no_collision("Warning seam and water are visual effects. Only jet_throw acts on the runner.")


def wait_mark():
    import w1_marks as marks
    rings = [marks.rect(-1.69,-6,-1.53,6),marks.rect(1.53,-6,1.69,6)]
    for z in (-9,-6,-3,0,3,6,9):
        for sign in (-1,1):
            rings.append([(-1.62,z-sign*1.62-.145),(1.62,z+sign*1.62-.145),
                          (1.62,z+sign*1.62+.145),(-1.62,z-sign*1.62+.145)])
    cuts = [marks.rect(-2,-12,2,-6),marks.rect(-2,6,2,12)]
    cuts += [marks.scratch(x,z,.14,.66) for x,z in
             ((-.86,-3.85),(.90,-2.12),(.88,3.88),(-.87,2.16))]
    cuts.append(marks.fissure(-1.72,1.11,.22,.28,.045))
    cuts.append(marks.scratch(1.62,-4.35,.115,.73))
    rubs = [marks.scratch(x,z,.29,.96) for x,z in ((-.86,-3.85),(.90,-2.12),(-.87,2.16))]
    stencil = marks.paint(rings,cuts,tone="yellow",name="wait_box",rubs=rubs)
    stencil.data.materials[0] = mat("dispatch_yellow")
    kit.no_collision("Paint stencil on the pier road surface.")


def place_review(name, x, y, z, *, angle=0, hidden=()):
    """Use the exported hierarchy and its real pivot for a level-placement sheet."""
    from pathlib import Path
    import bpy

    library = Path(__file__).resolve().parents[2] / "assets" / "models"
    bpy.ops.import_scene.gltf(filepath=str(library / (name + ".glb")))
    objects = bpy.context.selected_objects
    root, = (o for o in objects if o.parent is None)
    root.location = kit.g(x,y,z)
    root.rotation_mode = "XYZ"
    root.rotation_euler.x = math.radians(angle)
    for child in root.children_recursive:
        if child.name.partition(".")[0] in hidden:
            child.hide_render = True
    bpy.context.view_layer.update()
    return root


def reservoir():
    water = kit.mat("review_reservoir","487174",.32,.21)
    box("reservoir",(98,.1,142),(-54.37,-4.05,-5),water,.018)
    glints = []
    for i in range(85):
        x = -8-(i*17.71)%90
        z = 60-(i*11.37)%134
        length = .56 + (i*.79)%3.3
        glints.append([(x-length,z),(x,z-.17),(x+length,z-.13),(x+.21,z+.06)])
    paint("reservoir_chop",glints,-3.995,kit.mat("review_water_glints","638886",.38))


def dam_scene(sagging=False, scale_van=True):
    # d 780 (the pier root) is the scene datum; d 720, 740 and 760 are the
    # last three upstream block origins. The side sheet exposes the middle joint.
    for z in (60,40,20):
        sag = sagging and z==40
        place_review("w2_crest_block",0,-.30 if sag else 0,z,
                     hidden=() if sag else ("fx_crack","fx_dust"))
    pier_root = place_review("w2_pier",0,0,0,hidden=("light_go_l","light_go_r"))
    leaf_root = place_review("w2_leaf",0,0,-60,angle=30)
    for x in (-1.8,1.8):
        for z in (-16,-28,-40,-52):
            place_review("w2_mark_wait",x,0,z)
    # J3 sits on L2 at d 740, the upstream end of the middle block.
    place_review("w2_jet",1.8,-.30 if sagging else 0,40,hidden=("fx_jet","fx_spray","fx_glow"))
    reservoir()
    box("approach_road",(9,.38,12),(0,-.191,66),mat("concrete_old"))
    if scale_van:
        van(1.8,19)
    kit.no_collision("Placement review of exported models; see each model's own hull.")
    return pier_root, leaf_root


def roof_view_context(roof_top=4.0, player_only=True, sky_offset=0):
    """Extend the sky and water to the horizon only in the level's approach view."""
    from pathlib import Path
    import bpy
    horizon = bpy.data.materials.new("review_dawn")
    horizon.use_nodes = True
    nodes = horizon.node_tree.nodes
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(Path(__file__).resolve().parents[1]/"inputs"/"w2-sky-b.png"))
    tex.extension = "EXTEND"
    emit = nodes.new("ShaderNodeEmission")
    # The published sky ends at the far buttes. Blend their bottom edge
    # into dusty air below the horizon instead of stretching the last row.
    uv_coord = nodes.new("ShaderNodeTexCoord")
    separate = nodes.new("ShaderNodeSeparateXYZ")
    haze = nodes.new("ShaderNodeMapRange")
    haze.inputs["From Min"].default_value = -.22
    haze.inputs["From Max"].default_value = .014
    mix = nodes.new("ShaderNodeMixRGB")
    mix.inputs[1].default_value = (.245,.195,.18,1)
    horizon.node_tree.links.new(uv_coord.outputs["UV"],separate.inputs[0])
    horizon.node_tree.links.new(separate.outputs["Y"],haze.inputs["Value"])
    horizon.node_tree.links.new(haze.outputs[0],mix.inputs[0])
    horizon.node_tree.links.new(tex.outputs["Color"],mix.inputs[2])
    horizon.node_tree.links.new(mix.outputs[0],emit.inputs["Color"])
    horizon.node_tree.links.new(emit.outputs[0],nodes.get("Material Output").inputs["Surface"])
    points = [(-400,-250,-215),(400,-250,-215),(400,220,-215),(-400,220,-215)]
    card = mesh("review_horizon",points,[(0,1,2,3)],horizon)
    uv = card.data.uv_layers.new()
    for loop in card.data.loops:
        x,y,z = points[loop.vertex_index]
        uv.data[loop.index].uv = ((x+400)/800+sky_offset,(y+12)/232)
    card.visible_shadow = card.visible_diffuse = card.visible_glossy = False
    # The water meets the matte at its low far rim. The right face stays open.
    water = box("distant_water",(342,.10,282),(-176.39,-4.065,-76),kit.mat("review_reservoir","487174",.32,.21),0)
    # Foreground roof of the double trailer carrying the camera at d 740.
    roof = box("camera_trailer",(2.5,.17,6.2),(-1.8,roof_top-.105,39.45),kit.mat("trailer_roof","A39990"),.045)
    ribs = [box("roof_seam",(.045,.021,6.12),(-1.8+i*.25,roof_top-.01,39.45),mat("steel_galv"),.008)
            for i in range(-4,5)]
    if not player_only:
        return
    context = [card,water,roof,*ribs]
    def select_view(scene, *args):
        visible = scene.camera.data.type == "PERSP" and scene.camera.data.lens == 18
        for obj in context:
            obj.hide_render = not visible
    bpy.app.handlers.render_pre.append(select_view)
