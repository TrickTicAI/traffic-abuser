"""Fabricated port security fencing, acoustic screens and roll-formed guard rails.

Use the deck's cast concrete and galvanising so adjoining families weather alike.
All profiles are in Godot metres. The roadway lies on the negative-X side.
"""
import math

from mathutils import Vector

import kit
from props import circuit, mesh, optical_material
from w1_props import glow, reflective_yellow
from w1_deck import amber, concrete, loft, steel, toe


def charcoal():
    return kit.mat("powdercoat_basalt", "424951", .48, .36)


def zinc():
    return kit.mat("zinc_highlight", "A6B1B6", .36, .60)


def run(name, x0, x1, y0, y1, start, end, material):
    """Square-cut stock between stations. Its ends meet the next tile exactly."""
    return kit.box(name, (x1-x0, y1-y0, end-start),
                   ((x0+x1)/2, (y0+y1)/2, (start+end)/2), material, 0)


def wall_infill(start, end, bottom, top):
    # Keep the corrugation on the outside. A flush ribbed facing on the kick
    # side describes each valley in colour and keeps the contact plane intact.
    # Four metres contains an integral number of flutes, including the two
    # half bays at the tile ends. Avoid any reset of the pattern at a join.
    pitch = 4/12
    stations = [(start,.355)]
    for i in range(math.floor(start/pitch)-1, math.ceil(end/pitch)+1):
        for fraction, back in ((0,.355),(.23,.305),(.38,.305),(.55,.355)):
            z = (i+fraction)*pitch
            if start+.001 < z < end-.001:
                stations.append((z,back))
    stations.append((end,.355))
    rings = [[(0,bottom,z),(back,bottom,z),(back,top,z),(0,top,z)]
             for z,back in stations]
    obj = loft("fluted_absorber", rings, concrete())
    cement = kit.mat("fluted_cast", "C3B8A7", .85)
    colors = obj.data.color_attributes.new(name="cast",type="BYTE_COLOR",domain="CORNER")
    obj.data.materials[0] = cement
    nodes = cement.node_tree.nodes
    attr = nodes.get("Casting") or nodes.new("ShaderNodeVertexColor")
    attr.name, attr.layer_name = "Casting", colors.name
    cement.node_tree.links.new(attr.outputs["Color"],nodes["Principled BSDF"].inputs["Base Color"])
    cement.node_tree.links.new(attr.outputs["Color"],nodes["Principled BSDF"].inputs["Emission Color"])
    nodes["Principled BSDF"].inputs["Emission Strength"].default_value = .043
    for face in obj.data.polygons:
        phase = (-face.center.y/pitch)%1
        relief = .72 if .23 < phase < .38 else .89 if phase < .23 else 1.0
        for li in face.loop_indices:
            v = obj.data.vertices[obj.data.loops[li].vertex_index].co
            wash = relief*(.80+.20*(v.z-bottom)/(top-bottom))
            colors.data[li].color_srgb = (.81*wash,.78*wash,.72*wash,1)


def glass_pane(start,end,material):
    # The horizon tint is vertex colour in the laminated pane itself. Open
    # cuts at tile ends avoid a second layer of tinted glass at a buried seam.
    ys = (4.50,4.66,4.96,5.40,5.79)
    tints = ((.17,.25,.27),(.34,.47,.46),(.45,.59,.58),(.31,.42,.44),(.24,.32,.34))
    points, faces = [], []
    for x in (0,.285):
        base = len(points)
        for y in ys:
            points.extend(((x,y,start),(x,y,end)))
        for i in range(len(ys)-1):
            j = base+2*i
            q = (j,j+1,j+3,j+2)
            faces.append(q if x == 0 else q[::-1])
    obj = mesh("laminated_glass",points,faces,material)
    colors = obj.data.color_attributes.new(name="glass_tint",type="BYTE_COLOR",domain="POINT")
    nodes = material.node_tree.nodes
    attr = nodes.get("Lamination") or nodes.new("ShaderNodeVertexColor")
    attr.name, attr.layer_name = "Lamination", colors.name
    material.node_tree.links.new(attr.outputs["Color"],nodes["Principled BSDF"].inputs["Base Color"])
    for v,c in zip(obj.data.vertices,colors.data):
        row = min(range(len(ys)),key=lambda j: abs(ys[j]-v.co.z))
        c.color_srgb = (*tints[row],1)


def post_flange(start,end,bottom,top):
    # Mill scales and a bright rolled edge on coplanar strips. Nothing on
    # this side can interrupt the kick surface.
    run("flange_edge",0,.055,bottom,top,start,start+.036,steel())
    run("flange_face",0,.055,bottom,top,start+.036,end-.036,charcoal())
    run("flange_edge",0,.055,bottom,top,end-.036,end,steel())


def noise_wall():
    cyan = kit.mat("dispatch_cyan", "1BBDD7", .32, .05, 1.8)
    glass = optical_material("smoked_acoustic_glass","637D80",.64,0)
    run("spray_plinth",0,.4,0,.13,-6,6,toe())
    # Cast shoes flare where they take the flanges into the slab. Cutting
    # the concrete and shoe from the same planar profile avoids decals.
    for z0,z1 in ((-6,-4),(-4,0),(0,4),(4,6)):
        low_left = z0 if z0==-6 else z0+.31
        low_right = z1 if z1==6 else z1-.31
        high_left = z0 if z0==-6 else z0+.16
        high_right = z1 if z1==6 else z1-.16
        profile = [(low_left,.13),(low_right,.13),(high_right,.60),(high_left,.60)]
        kit.prism("precast_foot",profile,.40,(.20,0,0),concrete(),"x",0)
    for z in (-4,0,4):
        shoe = [(z-.31,.13),(z+.31,.13),(z+.16,.60),(z-.16,.60)]
        kit.prism("cast_shoe",shoe,.4,(.2,0,0),steel(),"x",0)
    run("optic_sill",0,.4,1.10,1.15,-6,6,charcoal())
    run("light_strip",0,.019,1.15,1.25,-6,6,cyan)
    run("optic_body",.019,.4,1.15,1.25,-6,6,charcoal())
    run("optic_head",0,.4,1.25,1.30,-6,6,charcoal())
    run("glazing_sill",0,.4,4.35,4.46,-6,6,zinc())
    run("glazing_seal",0,.36,4.46,4.50,-6,6,charcoal())
    run("parapet_cap",.055,.4,5.79,5.94,-6,6,charcoal())
    run("cap_drip",0,.4,5.94,6,-6,6,zinc())
    stations = (-6,-4.16,-3.84,-.16,.16,3.84,4.16,6)
    lamps = []
    for i,(start,end) in enumerate(zip(stations,stations[1:])):
        if i % 2:
            for y0,y1 in ((.60,1.10),(1.30,4.35),(4.50,5.79)):
                post_flange(start,end,y0,y1)
                run("rear_flange",.345,.40,y0,y1,start,end,charcoal())
                run("rolled_web",.055,.345,y0,y1,start+.12,end-.12,steel())
            run("cap_lip",0,.055,5.91,5.94,start,end,charcoal())
            lamps.append(run("crown_witness",0,.055,5.79,5.91,start,end,amber()))
        else:
            run("cap_facing",0,.055,5.79,5.865,start,end,charcoal())
            lamps.append(run("amber_capillary",0,.055,5.865,5.904,start,end,
                             kit.mat("warm_crown_lens","BD772F",.33,.08,1.15)))
            run("cap_facing",0,.055,5.904,5.94,start,end,charcoal())
            wall_infill(start,end,1.30,4.35)
            run("splash_course",0,.36,.60,1.10,start,end,concrete())
            glass_pane(start,end,glass)
    circuit("light_cap",lamps)
    kit.hull_box("kick_wall",(.4,6,12),(.2,3,0))


def pipe_between(name, a, b, width, depth, material):
    """Box section between points, keeping its first face towards the road."""
    direction = kit.g(*b)-kit.g(*a)
    center = tuple((lo+hi)/2 for lo,hi in zip(a,b))
    obj = kit.box(name,(width,direction.length,depth),center,material,0)
    obj.rotation_euler = Vector((0,0,1)).rotation_difference(direction.normalized()).to_euler()
    return obj


def mesh_panel(x, start, end, bottom, top):
    # Twelve zinc bars per 3 m bay. Half a pitch at each tile end also
    # preserves the pattern between the final half-bay and its neighbour.
    wire = kit.mat("galvanised_wire","9DAAAF",.54,.28,.085)
    count = round(4*(end-start))
    for i in range(count):
        z = start+(i+.5)*(end-start)/count
        run("weld_wire",x-.022,x+.022,bottom,top,z-.030,z+.030,wire)
    for h in (.17,.46,.78):
        y = bottom+(top-bottom)*h
        run("weld_rail",x-.029,x+.02,y-.033,y+.033,start,end,zinc())


def fence_kerb(start,end):
    profile = [(0,0),(.38,0),(.38,.12),(.31,.55),(.075,.55),(0,.12)]
    kit.prism("cast_kerb",profile,end-start,(0,0,(start+end)/2),concrete(),"z",0)


def security_run(start, end, posts, marked):
    fence_kerb(start,end)
    mesh_panel(.19,start,end,.54,2.51)
    run("mesh_header",.108,.27,2.47,2.60,start,end,steel())
    run("rolled_lip",.107,.27,2.60,2.65,start,end,kit.mat("galvanised_crown","AFBABE",.40,.48,.13))
    run("mesh_toe",.15,.24,.54,.63,start,end,charcoal())
    for i in range(3):
        y = 2.68+.145*i
        x = .162+.069*i
        run("crank_strand",x-.022,x+.022,y-.023,y+.023,start,end,zinc())
    red = kit.mat("security_ruby","FF2519",.28,.05,3.0)
    lenses = []
    for z in posts:
        run("box_stanchion",.075,.31,.41,2.73,z-.095,z+.095,charcoal())
        pipe_between("cranked_arm",(.10,2.52,z),(.318,2.983,z),.075,.14,charcoal())
        # A dark enamel insert sits proud of the kerb slope with short
        # diagonal safety flashes. The cast toe remains visible all around.
        def patch(label,coords,material,lift):
            points = [(.075*(y-.12)/.43-lift,y,z+dz) for dz,y in coords]
            mesh(label,points,[(0,1,2,3)],material)
        patch("toe_insert",[(-.52,.15),(.52,.15),(.52,.51),(-.52,.51)],charcoal(),.008)
        for k in (-.46,-.16,.14):
            patch("safety_slash",[(k,.17),(k+.15,.17),(k+.32,.49),(k+.17,.49)],
                  reflective_yellow(),.013)
        run("pillar_shoe",.055,.32,.54,.84,z-.14,z+.14,steel())
        run("stanchion_spine",.055,.075,.84,2.57,z-.048,z+.048,steel())
        for y in (.69,2.48):
            kit.cyl("fixing_boss",.042,.028,(.053,y,z),zinc(),"x",6,0)
        if z in marked:
            glow("fx_glow_"+str(len(lenses)+1),(.18,2.94,z),.93,.74,"FF2D1B",.95)
            run("lamp_mount",.09,.30,2.74,2.85,z-.13,z+.13,charcoal())
            lenses.append(kit.cyl("ruby_lens",.129,.15,(.18,2.919,z),red,"y",8,0))
        else:
            run("crank_ceramic",.158,.30,2.93,3,z-.105,z+.105,
                kit.mat("ceramic_witness","E3EBE5",.34,.08,.62))
    if lenses:
        circuit("light_marker",lenses)
    kit.hull_box("security_wall",(.14,3,end-start),(.205,1.5,(start+end)/2))


def fence():
    security_run(-6,6,(-4.5,-1.5,1.5,4.5),(-4.5,1.5))


def fence_gate():
    # The six-metre opening and its receiving fence share one twelve-metre
    # tile. The leaf rolls behind the fixed fence without crossing its hull.
    security_run(0,6,(1.5,4.5),())
    run("shoe_track",.37,.58,0,.078,-6,6,steel())
    kit.hull_box("track",(.21,.078,12),(.475,.039,0))
    with kit.moving("gate",(.51,0,-6),"translate",(0,0,1),[0,6],
                    "Slides into the six-metre fixed bay on the +z side."):
        mesh_panel(.51,-5.89,-.11,.42,2.73)
        run("bottom_box",.418,.607,.23,.47,-6,0,charcoal())
        run("header",.416,.61,2.72,2.89,-6,0,charcoal())
        run("steel_header_edge",.415,.61,2.89,2.94,-6,0,zinc())
        for z in (-5.89,-3,-.11):
            run("gate_style",.405,.615,.26,2.91,z-.107,z+.107,charcoal())
        for z in (-5.77,-2.85):
            pipe_between("raking_brace",(.413,.44,z),(.413,2.74,z+2.57),.073,.18,zinc())
        for z in (-5.28,-.72):
            kit.cyl("track_roller",.153,.16,(.505,.207,z),steel(),"x",12,0)
            guard = [(z-.23,.18),(z-.23,.29),(z-.17,.35),(z+.16,.35),
                     (z+.23,.29),(z+.23,.18)]
            kit.prism("wheel_guard",guard,.049,(.399,0,0),reflective_yellow(),"x",.009)
            kit.cyl("bearing_cap",.057,.03,(.365,.238,z),charcoal(),"x",8,0)
        yellow = kit.mat("signal_enamel","EEB233",.42,.18,.22)
        for i in range(5):
            y = .42+i*.45
            kit.prism("gate_stripe",[(-6,y),(-5.78,y+.18),(-5.78,y+.39),(-6,y+.21)],
                      .012,(.401,0,0),yellow,"x",0)
        kit.hull_box("leaf",(.19,2.71,6),(.51,1.585,-3))
        for i,z in enumerate((-5.28,-.72)):
            kit.hull_box(f"roller_{i}",(.16,.27,.27),(.505,.207,z))
    motor_z = .66
    drive_x = -.25
    kit.box("drive_case",(.48,.88,.72),(drive_x,.47,motor_z),steel(),.052)
    kit.hull_box("drive",(.48,.92,.72),(drive_x,.46,motor_z))
    kit.box("motor_plinth",(.52,.15,.75),(drive_x,.075,motor_z),charcoal(),.014)
    kit.box("service_door",(.04,.60,.55),(drive_x-.246,.48,motor_z),charcoal(),.012)
    for z in (motor_z-.315,motor_z+.315):
        run("door_frame",drive_x-.258,drive_x-.21,.22,.78,z-.025,z+.025,reflective_yellow())
    for y in (.31,.40,.49):
        run("vent_louvre",drive_x-.281,drive_x-.25,y,y+.038,motor_z-.16,motor_z+.16,steel())
    run("inspection_window",drive_x-.272,drive_x-.25,.600,.726,motor_z-.18,motor_z+.18,
        kit.mat("drive_window","6BA6AC",.25,.20,.22))
    run("drive_hood",drive_x-.27,drive_x+.263,.846,.912,motor_z-.355,motor_z+.355,reflective_yellow())
    run("drive_spindle",drive_x+.19,.365,.65,.84,motor_z-.08,motor_z+.08,steel())
    kit.hull_box("spindle",(.40,.19,.16),(.165,.745,motor_z))
    kit.cyl("flash_socket",.168,.086,(drive_x,.951,motor_z),charcoal(),"y",12,0)
    kit.cyl("light_flash",.148,.207,(drive_x,1.087,motor_z),amber(),"y",12,.015)
    glow("fx_glow",(drive_x,1.09,motor_z),1.23,.90,"FF8B24",1.1)
    kit.hull_box("flasher",(.24,.28,.24),(drive_x,1.05,motor_z))


W_SECTION = [(.157,.80),(.098,.777),(.004,.707),(0,.664),(.097,.610),
             (.097,.586),(0,.531),(.004,.488),(.098,.421),(.159,.40)]


def ribbon_section():
    return W_SECTION+[(x+.025,y) for x,y in reversed(W_SECTION)]


def beam_finish(obj):
    obj.data.materials.append(zinc())
    for face in obj.data.polygons:
        if face.center.z > .68 or .565 < face.center.z < .61:
            face.material_index = 1


def guard_beam(start,end):
    obj = kit.prism("roll_formed_beam",ribbon_section(),end-start,
                    (0,0,(start+end)/2),steel(),"z",0)
    beam_finish(obj)
    kit.hull_box("beam",(.18,.40,end-start),(.09,.60,(start+end)/2))


def guard_posts(stations,marked):
    lenses = []
    for i,z in enumerate(stations):
        run("anchor_foot",.082,.36,0,.055,z-.165,z+.165,steel())
        run("post_web",.158,.295,.05,.71,z-.034,z+.034,steel())
        for x in (.155,.271):
            run("post_flange",x,x+.026,.05,.71,z-.089,z+.089,zinc())
        kit.hull_box(f"anchor_{i}",(.19,.69,.18),(.228,.345,z))
        run("post_collar",.15,.30,.11,.21,z-.088,z+.088,reflective_yellow())
        for y,x in ((.72,.026),(.473,.046)):
            kit.cyl("carriage_bolt",.038,.025,(x,y,z+.22),zinc(),"x",8,0,False)
        for dz in (-.120,.120):
            kit.cyl("anchor_nut",.036,.040,(.23,.067,z+dz),charcoal(),"y",6,0,False)
        if z in marked:
            run("reflector_mount",.015,.105,.520,.682,z-.30,z+.30,charcoal())
            # The two slanted returns catch an approaching headlight from
            # either direction. Nothing passes the road face at x = 0.
            profile = [(0,.548),(0,.658),(.030,.666),(.030,.54)]
            rings = [[(x+shift,y,station) for x,y in profile]
                     for station,shift in ((z-.31,.076),(z-.20,0),(z+.20,0),(z+.31,.076))]
            lenses.append(loft("reflective_insert",rings,amber()))
    circuit("light_marker",lenses)


def guard_rail():
    guard_beam(-6,6)
    guard_posts((-5,-3,-1,1,3,5),(-5,-1,3))


def guard_rail_end():
    bend_z, radius = 3.62,.38
    guard_beam(0,bend_z)
    # The beam curls back into the verge. Each ring keeps the profile of the
    # straight rail, so its shoulder, valley and toe run around the nose.
    rings = []
    for i in range(13):
        angle = math.pi*i/12
        rings.append([(radius-(radius-x)*math.cos(angle), y,
                       bend_z+(radius-x)*math.sin(angle)-.018*math.sin(angle)**2) for x,y in ribbon_section()])
    beam_finish(loft("bullnose",rings,steel()))
    # The strike shoe bridges the valleys of the W around the bullnose.
    # Stripes follow its curvature and lean around the nose in plan view.
    strips = 7
    points, faces = [], []
    for i in range(strips+1):
        a = math.radians(22+17*i)
        for height,slant in ((.425,0),(.771,.31)):
            angle = a+slant
            points.append((radius-radius*math.cos(angle),height,bend_z+radius*math.sin(angle)))
        if i:
            j = 2*i
            faces.append((j-2,j-1,j+1,j))
    shoe = mesh("curved_strike_shoe",points,faces,charcoal())
    shoe.data.materials.append(reflective_yellow())
    for face in shoe.data.polygons:
        face.material_index = face.index % 2
    run("nose_cartridge",.175,.59,.423,.789,3.50,3.80,charcoal())
    kit.hull_box("cartridge",(.415,.366,.30),(.3825,.606,3.65))
    for i in range(6):
        a = (i+.5)*math.pi/6
        x = radius-(radius-.076)*math.cos(a)
        z = bend_z+(radius-.076)*math.sin(a)
        kit.hull_box(f"return_{i}",(.17,.38,.17),(x,.60,z))
    guard_posts((1,3),(1,))
