"""Night Shift toll equipment. All coordinates and pivots are in Godot metres."""
import kit
from kit import box, cyl, hull_box, mat, prism
from hazard_a import bands
from props import circuit, fade, mesh, optical_material


def materials():
    """Painted aluminium face, zinc roof, bituminous joints and safety optics."""
    return {
        "shell": mat("toll_pearlescent_enamel", "DEDACF", .37, .33),
        "face": mat("toll_lit_fascia", "DDDCD3", .39, .23, .17),
        "soffit": mat("toll_soffit", "868581", .51, .32),
        "cap": mat("toll_folded_aluminium", "A5A8A9", .37, .53),
        "roof": mat("toll_zinc", "A0AAB2", .47, .36, .063),
        "tread": mat("toll_brushed_tread", "99A5AD", .57, .44, .046),
        "seam": mat("toll_graphite", "303940", .60, .37),
        "shoe": mat("toll_cast_alloy", "727775", .46, .44),
        "kerb": mat("toll_precast", "A9A39A", .83, .04),
        "gold": mat("toll_road_yellow", "FFB025", .45, .15),
        "red": mat("toll_enamel_red", "B93229", .39, .18),
        "edge": mat("toll_edge_phosphor", "AFDEBE", .55, .15, .55),
        "green": mat("toll_fascia_tube", "16F842", .28, .10, 2.7),
        "go": mat("toll_green_led", "18FF49", .30, .04, 3.1),
        "stop": mat("toll_red_led", "FF2316", .30, .04, 3.0),
        "wait": mat("toll_amber_led", "FF990F", .30, .04, 2.2),
        "window": mat("toll_warm_glass", "F8AA56", .23, .32, .72),
        "down": mat("toll_sodium_diffuser", "FFA648", .31, .05, 4.5),
    }


def solid(name, size, at, material, bevel=0):
    obj = box(name, size, at, material, bevel)
    hull_box(name, size, at)
    return obj


# These are shapes, with colour as a second cue. A complete dark face behind
# each glyph masks the other two faces until the level chooses a state.
GLYPHS = {
    "go": [(-.32,.13),(-.12,.13),(-.12,.39),(.12,.39),(.12,.13),
           (.32,.13),(0,-.37)],
    "wait": [(-.35,-.105),(.35,-.105),(.35,.105),(-.35,.105)],
    "stop": [(-.32,.25),(-.20,.39),(0,.15),(.20,.39),(.32,.25),(.13,0),
             (.32,-.25),(.20,-.39),(0,-.15),(-.20,-.39),(-.32,-.25),(-.13,0)],
}


def signal(base, suffix, state, faces, m):
    """All paired displays on a lane's electrical circuit change together.

    Each face has an origin, horizontal and vertical axes and outward normal.
    Lens layers differ by 2.5 mm. Their opaque black surrounds give the GLB
    its default signal when all three nodes are loaded visibly.
    """
    for i, key in enumerate([k for k in GLYPHS if k != state] + [state]):
        objects = []
        for at, u, v, n in faces:
            for label, poly, depth, material in (
                ("matrix", [(-.50,-.50),(.50,-.50),(.50,.50),(-.50,.50)], 0, m["seam"]),
                ("diodes", GLYPHS[key], .001, m[key]),
            ):
                verts = [tuple(at[j] + a*u[j] + b*v[j] + (depth+.0025*i)*n[j]
                               for j in range(3)) for a,b in poly]
                objects.append(mesh(label, verts, [tuple(range(len(verts)))], material))
        circuit(base + key + suffix, objects)


def roof(x, width, m, outer=0):
    """Folded pans over a recessed core; the underside lamps finish at 4.5 m."""
    # Leave space for the wraparound facing at each exposed edge.
    core_width = width - (.16 if outer else 0)
    core_x = x - .08*outer
    box("sandwich", (core_width,.362,11.68), (core_x,4.713,0), m["seam"], 0)
    for col in (-1,1):
        cx = core_x + col*core_width/4
        for row in range(4):
            z = (row-1.5)*2.92
            box("roof_tray", (core_width/2-.017,.012,2.901),
                (cx,4.894,z), m["roof"], 0)
            # Recessed graphite joints stay visible under a runner's feet.
            for dz in (-1.32,1.32):
                box("seam_clip",(.078,.007,.145),
                    (cx+core_width/4-.08,4.902,z+dz),m["cap"],0)
    # A narrow, flush anti-slip band runs cross-lane at each drop edge.
    # Short diagonal grooves break its highlight when viewed along the roof.
    for sign in (-1,1):
        z = sign*4.89
        box("crossing_tread",(core_width,.007,.268),(core_x,4.903,z),m["tread"],0)
        grooves = round(core_width/.36)
        for i in range(grooves):
            cx = core_x + core_width*((i+.5)/grooves-.5)
            corners = [(cx-.051,4.907,z-.094),(cx-.032,4.907,z-.094),
                       (cx+.051,4.907,z+.094),(cx+.032,4.907,z+.094)]
            mesh("tread_groove", corners,[(3,2,1,0)],m["roof"])
    for z in (-3.89,0,3.89):
        box("soffit_liner",(core_width-.045,.025,3.86),
            (core_x,4.524,z),m["soffit"],0)


def approach_glow(x, width, suffix, outer):
    """A continuous transverse wash. Only the two ends fade sideways."""
    levels = [(-.60,0),(-.35,.010),(-.18,.035),(-.065,.11),(0,.18),
              (.065,.11),(.18,.035),(.35,.010),(.60,0)]
    left, right = x-width/2, x+width/2
    columns = [(left,1),(right,1)]
    if outer == 1:
        columns = [(left,1),(right-.22,1),(right,0)]
    elif outer == -1:
        columns = [(left,0),(left+.22,1),(right,1)]
    points, alpha, quads = [], [], []
    for r,(dy,power) in enumerate(levels):
        for c,(cx,taper) in enumerate(columns):
            points.append((cx,4.40+dy,5.9995))
            alpha.append(power*taper)
            if r and c:
                i = len(points)-1
                n = len(columns)
                quads.append((i-n-1,i-n,i,i-1))
    material = optical_material("toll_tube_scatter","26E758",1,2.8)
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["IOR"].default_value = 1
    fade(mesh("fx_glow_fascia"+suffix,points,quads,material),alpha)


def fascia(x, width, suffix, m, outer=None):
    """Roll-formed facing with a shadow reveal between the cap and apron."""
    lamps = []
    def rim(sign, half, across):
        # Profiles are in distance from the outside edge and height.
        # The narrow coping is outside the playable membrane.
        def strip(name, profile, material):
            points = []
            for end_sign in (-1,1):
                for inset,y in profile:
                    if across:
                        # The end bay has a 45-degree mitre on its outer side.
                        trim = inset if end_sign == outer else 0
                        points.append((x+end_sign*(width/2-trim),y,sign*(half-inset)))
                    else:
                        points.append((x+sign*(half-inset),y,end_sign*(6-inset)))
            count = len(profile)
            faces = [tuple(reversed(range(count))),tuple(range(count,2*count))]
            for i in range(count):
                j = (i+1)%count
                faces.append((i,j,j+count,i+count))
            return mesh(name,points,faces,material)

        strip("apron",[(.025,4.3),(.22,4.36),(.22,4.90),(.065,4.90),
                       (.065,4.99),(0,4.99),(0,4.91),(.012,4.90),
                       (.012,4.495),(.026,4.481),(.026,4.324)],m["face"])
        strip("cap_bead",[(0,4.997),(.065,4.997),(.065,4.99),
                          (.004,4.99),(.004,4.972),(0,4.972)],m["cap"])
        strip("lamp_rebate",[(.025,4.325),(.025,4.48),(.012,4.472),
                             (.012,4.338)],m["seam"])
        lamps.append(strip("tube",[(.013,4.352),(.013,4.455),(.004,4.449),
                                   (.004,4.359)],m["green"]))

    for sign in (-1,1):
        rim(sign,6,True)
        side_name = "front" if sign == 1 else "back"
        # Phosphor in a shallow groove just inboard of the eave coping.
        box("light_edge_"+side_name+suffix, (width,.006,.12),
            (x,4.904,sign*5.827), m["edge"], 0)
        hull_box("fascia", (width,.20,.22), (x,4.40,sign*5.89))
    if outer is not None:
        rim(outer,width/2,False)
        hull_box("return_lip", (.22,.20,11.56),
                 (x+outer*(width/2-.11),4.4,0))
    circuit("light_fascia"+suffix, lamps)
    approach_glow(x,width,suffix,outer)


def slab_hull(x, width):
    hull_box("slab", (width,.40,12), (x,4.70,0))
    kit.top("roof", x-width/2, x+width/2, -6,6,4.90)


def bay(x=0, suffix="", state="go", own_hull=True):
    m = materials()
    roof(x,3.6,m)
    fascia(x,3.6,suffix,m)
    if own_hull:
        slab_hull(x,3.6)
    faces = []
    for sign in (-1,1):
        # Fascia lamps are inset into the crown; repeat them in the roof skin.
        faces.extend([((x,4.722,sign*5.992), (1.12,0,0),(0,.355,0),(0,0,sign)),
                      ((x,4.902,sign*5.43), (1.12,0,0),(0,0,-sign*.54),(0,1,0))])
    signal("light_bar_",suffix,state,faces,m)
    for j,z in enumerate((-4.4,0,4.4)):
        box("flush_bezel",(1.06,.025,.55),(x,4.518,z),m["seam"],0)
        box(f"light_down_{j+1}{suffix}",(.92,.017,.40),(x,4.509,z),m["down"],0)


def column(x,z,suffix,m,ground=.25):
    size = (.50,4.5-ground,.70)
    solid("pillar"+suffix,size,(x,(ground+4.5)/2,z),m["cap"],.035)
    box("cast_socket",(.60,.37,.82),(x,ground+.185,z),m["shoe"],.043)
    box("head_plate",(.62,.12,.86),(x,4.44,z),m["shoe"],0)

    haunch = [(z-.88,4.5),(z-.88,4.40),(z-.33,3.96),
              (z+.33,3.96),(z+.88,4.40),(z+.88,4.5)]
    prism("cast_capital",haunch,.42,(x,0,0),m["cap"],bevel=0)
    kit.hull_prism("capital"+suffix,haunch,.42,x)


def island(x=0,suffix="",state="go"):
    m = materials()
    solid("kerb"+suffix,(.70,.25,16),(x,.125,0),m["kerb"],.065)
    column(x,4.35,suffix,m)
    # Operator cabin: a solid waist, dark window gaskets and a folded cap.
    z = .95
    hull_box("cabin"+suffix,(.68,2.6,2.40),(x,1.55,z))
    box("cabin_waist",(.68,1.23,2.38),(x,.865,z),m["shell"],.035)
    box("rain_cap",(.70,.29,2.40),(x,2.705,z),m["shell"],.038)
    box("window_sill",(.694,.085,2.392),(x,1.482,z),m["shoe"],0)
    glass = optical_material("toll_smoke_glass","A18362",.29,.04)
    for side in (-1,1):
        for dz in (-1.13, .26, 1.13):
            box("mullion",(.055,1.085,.057),(x+side*.306,2.026,z+dz),m["seam"],0)
        box("smoked_sidelight",(.008,1.057,2.25),(x+side*.325,2.04,z),glass,0)
        box("smoked_windshield",(.59,1.057,.008),(x,2.04,z+side*1.151),glass,0)
        box("access_panel",(.014,.86,1.37),(x+side*.342,.90,z+.27),m["cap"],0)
    # Warm interior wall/ceiling, a counter and terminal behind the tinted glass.
    lights = [box("lit_lining",(.60,1.09,.045),(x,2.045,z-1.10),m["window"],0),
              box("lit_headliner",(.65,.064,2.28),(x,2.535,z),m["down"],0)]
    circuit("light_booth"+suffix,lights)
    box("desk",(.62,.06,.82),(x,1.61,z+.64),m["roof"],0)
    box("terminal",(.25,.20,.16),(x-.075,1.73,z+.73),m["seam"],.024)
    # The near column otherwise occludes the booth signal from a straight queue.
    box("signal_clamp",(.49,.345,.049),(x,2.72,4.712),m["seam"],.012)
    signal("light_",suffix,state,[
        ((x,2.69,z+1.205),(.55,0,0),(0,.24,0),(0,0,1)),
        ((x,2.72,4.74),(.46,0,0),(0,.30,0),(0,0,1)),
    ],m)
    # Galvanised safety rail between the cabin and the bollard, inside the kerb.
    for j,rz in enumerate((5.16,6.10),1):
        solid(f"rail_post_{j}"+suffix,(.055,.63,.055),(x+.232,.565,rz),m["gold"],0)
    solid("handrail"+suffix,(.061,.064,1.00),(x+.232,.884,5.63),m["gold"],.014)
    solid("island_nose"+suffix,(.676,.40,1.70),(x,.45,7.04),m["seam"],.065)
    bands(x-.29,x+.29,.30,.60,7.887,.34,.145,m["gold"])
    for side in (-1,1):
        bands(6.28,7.80,.30,.60,x+side*.34,.37,.19,m["gold"],"x")
    solid("bollard"+suffix,(.23,.62,.28),(x,.94,7.05),m["shoe"],.027)
    box("marker_gasket",(.201,.472,.027),(x,.98,7.20),m["seam"],.01)
    box("light_marker"+suffix,(.172,.41,.028),(x,.98,7.22),m["wait"],.009)


def end(edge=0,side=1,suffix="",own_hull=True):
    m = materials()
    x = edge - side*.20
    roof(x,2,m,outer=side)
    fascia(x,2,suffix,m,outer=side)
    for j,z in enumerate((-3.50,3.50)):
        column(edge+side*.45,z,suffix+f"_{j+1}",m,ground=0)
    # A folded scupper and rain leader sit on the outer face of the rear post.
    pipe_x=edge+side*.745
    cyl("rain_leader",.042,4.30,(pipe_x,2.27,-3.50*side),m["shoe"],"y",8,0)
    for y in (.90,3.37,4.36):
        box("pipe_strap",(.10,.05,.135),(pipe_x,y,-3.50*side),m["cap"],0)
    if own_hull:
        slab_hull(x,2)


def boom(x=0,z=0,suffix=""):
    m = materials()
    px=x-1.60
    solid("operator"+suffix,(.38,1.17,.50),(px,.585,z-.31),m["gold"],.044)
    box("pedestal_shoe",(.42,.11,.55),(px,.055,z-.31),m["shoe"],.018)
    box("motor_cover",(.385,.32,.51),(px,.995,z-.31),m["seam"],.035)
    for side in (-1,1):
        box("access_gasket",(.012,.58,.36),(px+side*.193,.49,z-.31),m["seam"],0)
        box("access_hatch",(.015,.535,.327),(px+side*.20,.49,z-.31),m["cap"],0)
        for y in (.39,.44,.49):
            box("vent_slot",(.009,.015,.16),(px+side*.211,y,z-.31),m["seam"],0)
    pivot=(px,1,z)
    with kit.moving("boom"+suffix,pivot,"rotate",(0,0,1),(0,85),"Lift from horizontal or detach at the hinge."):
        blade=[(px,.884),(px+.43,.884),(px+3.20,.939),
               (px+3.20,1.069),(px+.44,1.113),(px,1.113)]
        prism("gate_blade",blade,.105,(0,0,pivot[2]),m["shell"],"z",.009)
        kit.hull_prism("gate_blade"+suffix,blade,.105,pivot[2],"z")
        lamps=[]
        for j in range(4):
            dx=.27+.77*j
            for side in (-1,1):
                face_z=pivot[2]+.055*side
                prism("reflector",[(dx-.12,-.068),(dx+.20,-.068),(dx+.29,.068),(dx-.03,.068)],
                      .008,(px,1,face_z),m["red"],"z",0)
                lamps.append(box("red_stud",(.126,.052,.010),(px+dx+.06,1,face_z+.01*side),m["stop"],0))
        circuit("light_boom"+suffix,lamps)
        cyl("clutch",.163,.172,pivot,m["seam"],"z",12,.009)
        cyl("spindle_cover",.111,.022,(px,1,pivot[2]+.087),m["cap"],"z",12,0)
        cyl("hex_drive",.049,.018,(px,1,pivot[2]+.106),m["shoe"],"z",6,0)
        box("shear_collar",(.083,.23,.134),(px+.43,1,pivot[2]),m["shoe"],.01)
        # Ferrule and two shear-pin heads remain on the breakaway blade.
        for side in (-1,1):
            cyl("shear_pin",.030,.014,(px+.43,1,pivot[2]+side*.07),m["gold"],"z",8,0)
        box("end_cap",(.087,.153,.12),(px+3.156,1.002,pivot[2]),m["red"],.010)


def plaza():
    for lane,(x,state) in enumerate(((-3.6,"go"),(0,"stop"),(3.6,"stop")),1):
        bay(x,f"_{lane}",state,own_hull=False)
    for x,suffix,state in [(-6.6,"_edge_1","go"),(-1.8,"_1","go"),
                           (1.8,"_2","stop"),(6.6,"_3","stop")]:
        island(x,suffix,state)
    # The fourth island repeats the left booth. Both faces follow the same
    # three lane-1 nodes, including when the level selects amber or stop.
    lane_lights = {obj.name:obj for obj in kit.parts if obj.name.startswith("light_")}
    for state in GLYPHS:
        label = "light_"+state
        circuit(label+"_1",[lane_lights[label+"_1"],lane_lights[label+"_edge_1"]])
    for side,suffix in ((-1,"_l"),(1,"_r")):
        end(6.6*side,side,suffix,own_hull=False)
    for lane in (1,3):
        boom((lane-2)*3.6,-6,f"_{lane}")
    slab_hull(0,14.8)
