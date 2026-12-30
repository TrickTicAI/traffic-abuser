"""Dry Run road signals. Dimensions and locations use the Godot model frame."""
import math

import bpy

import kit
from hazard_a import bolt, solid_box, solid_prism
from props import chamfered, circuit, mesh, plate
from w1_lamps import rounded_panel
from w1_props import glow


def galv():
    return kit.mat("steel_galv", (.60, .61, .62), .45, .48)


def rust():
    return kit.mat("steel_rust", (.48, .24, .13), .8, .12)


def charcoal():
    return kit.mat("dispatch_charcoal", (.10, .11, .13), .5, .3)


def yellow():
    return kit.mat("dispatch_yellow", (.95, .70, .08), .5, .18)


def amber():
    return kit.mat("signal_amber", (1, .62, .10), .32, .05, 1.1)


def red():
    return kit.mat("signal_red_orange", (1, .25, .05), .32, .05, 1.4)


def faded():
    return kit.mat("paint_faded", (.82, .78, .70), .8)


def concrete():
    return kit.mat("concrete_old", (.66, .62, .56), .85)


def stain():
    return kit.mat("concrete_stain", (.45, .42, .39), .9)


def column(x, height):
    solid_box("casting", (1.14, .86, 1.34), (x,.43,0), concrete(), .07)
    solid_box("base_plate", (.96,.12,1.15), (x,.92,0), rust(), .025)
    # A rolled I section. Broad flanges shade a rusty recessed web from the side.
    for z in (-.35,.35):
        solid_box("mast_flange", (.68,height-.97,.13), (x,(height+.97)/2,z), galv(), 0)
    solid_box("mast_web", (.15,height-.97,.65), (x,(height+.97)/2,0), rust(), 0)
    for dx in (-.37,.37):
        for dz in (-.45,.45):
            kit.cyl("anchor_nut",.076,.085,(x+dx,1.022,dz),galv(),"y",6,0,False)
    for s in (-1,1):
        # Riveted triangular shoes spread the shear load to the holding-down plate.
        for z in (-.35,.35):
            outline = [(x+s*.21,.98),(x+s*.53,.98),(x+s*.53,1.27),(x+s*.25,2.04)]
            solid_prism("shoe_gusset",outline,.135,z,rust(),bevel=0)
    # Long, irregular zinc losses run down the exposed edges at each splice.
    # They are broad enough to survive a view from the neighbouring lane.
    for i,y in enumerate((4.0,10.5)):
        z = .427
        kit.box("splice",(.62,.46,.038),(x,y,z),rust(),0)
        for dx in (-.21,.21):
            for dy in (-.13,.13):
                bolt(x+dx,y+dy,z*1.07,.035)
        sign = -1 if (x<0) == (i==0) else 1
        run = [(x+sign*u,y+v) for u,v in ((.33,.75),(.29,.36),(.25,.11),
               (.19,-.13),(.23,-.48),(.21,-.70),(.28,-.62),(.29,-1.18),(.33,-1.45))]
        plate("zinc_loss",run,.006,.418,rust())
    # The pale salt line sits just above the sand line of the concrete casting.
    plate("buried_casting",[(x-.48,.09),(x+.48,.09),(x+.48,.22),
          (x+.24,.19),(x+.17,.22),(x-.10,.16),(x-.38,.21),(x-.48,.17)],.006,.671,stain())
    line = [(-.40,.72),(-.17,.42),(-.20,.35),(.10,.07),(-.23,.34),(-.21,.43)]
    plate("concrete_split",[(x+dx,y) for dx,y in line],.006,.671,stain())


def brace(x0,y0,x1,y1,z,width,depth,material):
    length = math.hypot(x1-x0,y1-y0)
    dx,dy = (y1-y0)*width/(2*length), -(x1-x0)*width/(2*length)
    points = [(x0+dx,y0+dy),(x1+dx,y1+dy),(x1-dx,y1-dy),(x0-dx,y0-dy)]
    solid_prism("truss_web",points,depth,z,material,bevel=0)


def truss(left,right,bays):
    bottom, crown = 14.12,16.10
    stations = [left+(right-left)*i/bays for i in range(bays+1)]
    for z in (-.35,.35):
        for y in (bottom,crown):
            solid_box("chord",(right-left+.2,.24,.17),((left+right)/2,y,z),galv(),.016)
        for i,(x0,x1) in enumerate(zip(stations,stations[1:])):
            a,b = (bottom+.12,crown-.12) if i%2==0 else (crown-.12,bottom+.12)
            brace(x0,a,x1,b,z,.15,.14,rust())
    for i,x in enumerate(stations):
        y = crown-.12 if i%2 else bottom+.12
        # Diamond splice plates make the riveted joints legible against the sky.
        plate("joint_plate",[(max(left-.10,x-.26),y),(x,y+.20),
              (min(right+.10,x+.26),y),(x,y-.16)],.052,.438,galv())
        for y in (bottom,crown):
            solid_box("tie",(.16,.19,.72),(x,y,0),rust(),0)


def canvas(x,y,z,width,angle):
    """One planar material and continuous UVs, including the dark spaces between diodes."""
    mat = kit.mat("amber_matrix", "FFFFFF", .79)
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    attr = mat.node_tree.nodes.get("Diodes") or mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.name,attr.layer_name = "Diodes","diodes"
    mat.node_tree.links.new(attr.outputs["Color"],bsdf.inputs["Base Color"])
    # Divide the glass in rows and columns. Each diode is an inset square
    # among black cells on the very same plane the message will occupy.
    cols,rows = (27,5) if width>5 else (16,4)
    def cuts(count):
        return [0] + [((i+off)/count) for i in range(count) for off in (.36,.64)] + [1]
    us,vs = cuts(cols),cuts(rows)
    coords = [(x+(u-.5)*width,y+(v-.5)*1.4*math.cos(angle),
               z+(v-.5)*1.4*math.sin(angle)) for v in vs for u in us]
    stride = len(us)
    faces = []
    for j in range(len(vs)-1):
        for i in range(stride-1):
            k = j*stride+i
            faces.append((k,k+1,k+1+stride,k+stride))
    # Build directly to retain face winding and the association of UV and colour.
    data = bpy.data.meshes.new("message_glass")
    data.from_pydata([kit.g(*p) for p in coords],[],faces)
    data.update()
    kit._obj("light_board",data,mat,0)
    uv = data.uv_layers.new(name="UVMap")
    colors = data.color_attributes.new(name="diodes",type="BYTE_COLOR",domain="CORNER")
    for poly in data.polygons:
        row,col = divmod(poly.index,stride-1)
        rgb = (.52,.29,.085) if row%2 and col%2 else (.12,.092,.077)
        for li in poly.loop_indices:
            j,i = divmod(data.loops[li].vertex_index,stride)
            uv.data[li].uv = (us[i],vs[j])
            colors.data[li].color_srgb = (*rgb,1)


def display(x,y,z,width,angle):
    """Bezel, gasket and optically flat display, pitched together around the case centre."""
    a = math.radians(angle)
    def local(dy,dz):
        return (x,y+dy*math.cos(a)-dz*math.sin(a),z+dy*math.sin(a)+dz*math.cos(a))
    def case(name,size,dy,dz,mat,bevel):
        at = local(dy,dz)
        kit.box(name,size,at,mat,bevel,(a,0,0))
        kit.hull_box(name,size,at,angle)
    case("controller",(width+.38,1.76,.50),0,0,charcoal(),.085)
    case("visor",(width+.48,.10,.69),.85,.07,charcoal(),.022)
    canvas(*local(0,.26),width,a)
    # Rear service doors and stand-off cleats fix the cabinet to the front chord.
    for side in (-1,1):
        _,by,bz = local(0,-.27)
        px = x+side*width*.255
        kit.box("service_door",(width*.46,1.40,.055),(px,by,bz),charcoal(),.023,(a,0,0))
        for offset in (-.43,.43):
            _,hy,hz = local(offset,-.314)
            kit.box("hinge",(.20,.08,.045),(px+side*width*.18,hy,hz),galv(),0,(a,0,0))
        _,fy,fz = local(-.48,-.32)
        kit.box("mount_cleat",(.20,.55,.21),(px,fy,fz),galv(),.015,(a,0,0))
        kit.hull_box("mount_cleat",(.20,.55,.21),(px,fy,fz),angle)
    # Read the steel lip by reflection instead of adding a second luminous band.
    _,ly,lz = local(.89,.19)
    kit.box("visor_bead",(width+.29,.027,.085),(x,ly,lz),galv(),.006,(a,0,0))
    # A pair of cast yellow crash cheeks frames the glass. The chamfer and
    # dark diagonal inlay read as Dispatch equipment from the adjacent lane.
    for side in (-1,1):
        px = x+side*(width/2+.10)
        _,py,pz = local(.16,.266)
        kit.box("corner_guard",(.14,1.24,.035),(px,py,pz),yellow(),.012,(a,0,0))
        for offset in (-.22,.22):
            _,by,bz = local(offset,.29)
            kit.box("guard_rib",(.15,.065,.012),(px,by,bz),charcoal(),0,(a,0,0))
    _,py,pz = local(-.79,.246)
    kit.box("sensor_seal",(.83,.165,.05),(x,py,pz),charcoal(),.024,(a,0,0))
    kit.box("sensor_window",(.66,.086,.035),(x,py,pz+.026),
            kit.mat("sensor_cyan",(.2,.9,1),.28,.06,1.4),.014,(a,0,0))


def lane_head(lane,x):
    y,z = 14.77,.79
    solid_box("head_mount",(.22,.31,.67),(x,15.46,.54),rust(),0)
    solid_prism("signal_head",chamfered(x,y,1.35,1.37,.11),.35,z,charcoal(),bevel=0)
    solid_box("eyebrow",(1.37,.09,.54),(x,y+.63,z+.08),charcoal(),0)
    arrow = [(-.12,.49),(.12,.49),(.12,-.015),(.35,.19),(.49,.025),
             (0,-.49),(-.49,.025),(-.35,.19),(-.12,-.015)]
    cross = [(-.46,.32),(-.32,.46),(0,.14),(.32,.46),(.46,.32),(.14,0),
             (.46,-.32),(.32,-.46),(0,-.14),(-.32,-.46),(-.46,-.32),(-.14,0)]
    for name,glyph,dz,mat in (("arrow",arrow,.182,amber()),("cross",cross,.195,red())):
        plate(f"light_{name}_{lane}",[(x+dx,y+dy) for dx,dy in glyph],.006,z+dz,mat)


def beacon(label,x):
    solid_box("beacon_cap",(.76,.14,.92),(x,16.57,0),rust(),.025)
    kit.cyl("beacon_socket",.19,.10,(x,16.67,0),charcoal(),"y",12,.012)
    kit.lathe("light_beacon_"+label,[(0,.153),(.11,.15),(.19,.118),(.22,.075)],
              (x,16.72,0),red(),"y",12)
    kit.hull_box("beacon",(.26,.30,.26),(x,16.79,0))


def board(lanes):
    post = lanes*1.8+1.5+.34
    for side,x in (("l",-post),("r",post)):
        column(x,16.58)
        beacon(side,x)
    truss(-post,post,2*lanes)
    # Every signal hanger bolts to this common channel, including between web nodes.
    solid_box("signal_carrier",(2*post,.17,.18),(0,15.50,.44),galv(),.014)
    display(0,16.33,.73,7.2,8)
    for i in range(lanes):
        lane_head(i+1,(i-(lanes-1)/2)*3.6)


def side_board():
    column(.9,16.24)
    truss(-4.90,.9,3)
    # The side arm gets a forked strut back to the outboard column.
    for z in (-.35,.35):
        brace(-1.83,14.11,.90,16.11,z,.25,.19,galv())
    display(-2.48,15.25,.73,4.8,0)
    for label,x in (("l",-4.65),("r",-.31)):
        solid_box("flasher_pod",(.49,.53,.36),(x,16.36,.70),charcoal(),.06)
        kit.cyl("light_flash_"+label,.172,.052,(x,16.36,.90),amber(),"z",16,.014)


def lane_states():
    """The level normally shows down arrows. Illustrate a single closure in sheet views."""
    for obj in bpy.data.objects:
        if obj.name.startswith(("light_arrow_","light_cross_")):
            closed = obj.name.endswith("_2")
            obj.hide_render = closed if obj.name.startswith("light_arrow_") else not closed


def witness(centre,lanes=3):
    """Road and one fleet-sized box for scale, created only after export."""
    width = 3.6*lanes+2.4
    kit.box("road",(width,.12,39),(centre,-.08,5),kit.mat("asphalt_old",(.42,.41,.42),.9),0)
    for side in (-1,1):
        kit.box("sand_verge",(5.2,.11,39),(centre+side*(width/2+2.6),-.09,5),
                kit.mat("sand",(.80,.52,.30),1),0)
    for x in (-width/2+.28,width/2-.28):
        kit.box("edge",(.14,.01,39),(centre+x,-.012,5),faded(),0)
    for i in range(1,lanes):
        for z in (-10,2,14):
            kit.box("dash",(.16,.012,4),(centre+(i-lanes/2)*3.6,-.009,z),faded(),0)
    kit.box("van_box",(2.5,3.2,5.1),(centre,1.6,-3.8),kit.mat("review_van","CEC9B9",.66),.055)
    lane_states()


def climb_sign():
    """A bolted under-deck bracket carrying an amber arrow and dipping round optic."""
    kit.no_collision("Hangs outside the kick lane from the upper terrace edge.")
    kit.box("soffit_flange",(1.26,.11,.54),(0,-.055,0),galv(),.035)
    for x in (-.44,.44):
        kit.box("drop_link",(.12,.32,.20),(x,-.20,0),rust(),.025)
    shield = [(-.65,-.22),(-.30,-.22),(-.18,-.12),(.18,-.12),(.30,-.22),(.65,-.22),(.77,-.36),(.77,-1.42),(.50,-1.72),
              (.41,-2.31),(.24,-2.5),(-.24,-2.5),(-.41,-2.31),(-.50,-1.72),
              (-.77,-1.42),(-.77,-.36)]
    plate("arrow_casting",shield,.32,0,charcoal(),.033)
    plate("pressed_face",[(x*.955,-1.31+(y+1.31)*.967) for x,y in shield],.04,.155,
          kit.mat("instrument_graphite","37383B",.62,.26),.008)
    for x in (-.57,.57):
        for y in (-.34,-1.34):
            bolt(x,y,.185,.035)
    for x in (-.39,.39):
        kit.box("back_stiffener",(.084,1.39,.10),(x,-1.03,-.19),galv(),.015)
        kit.cyl("hanger_pin",.078,.22,(x,-.19,-.02),galv(),"z",8,0)
    for x in (-.64,.64):
        kit.box("impact_guard",(.076,.48,.065),(x,-.96,.158),yellow(),.02)
    lamps = []
    lead = -.25
    centres = [(0,lead-i*(1.8-.18)/7) for i in range(8)]
    centres += [(s*.158*i,lead-.173*i) for s in (-1,1) for i in range(1,4)]
    for x,y in centres:
        kit.cyl("optical_well",.117,.046,(x,y,.181),charcoal(),"z",10,0)
        lamps.append(kit.lathe("diode",[(0,.09),(.024,.09),(.041,.065)],
                               (x,y,.201),amber(),"z",8))
    circuit("light_arrow",lamps)
    # A second optic is aimed down into the lower road so the lamp and
    # arrow stay distinct on the final approach to the kick.
    tilt = math.radians(23)
    cup = kit.cyl("lamp_cup",.239,.15,(0,-2.20,.16),galv(),"z",16,.015)
    cup.rotation_euler.x += tilt
    lamp = kit.lathe("light_lamp",[(0,.168),(.05,.168),(.095,.12),(.11,.06)],
                     (0,-2.23,.23),amber(),"z",16)
    lamp.rotation_euler.x = tilt
    glow("fx_glow",(0,-2.26,.36),.62,.46,"FF9E1A",.57)


def aged_face(width,height,radius,depth,seed):
    """Sample the steel's pitting, rim scours and long rust runs into mesh colours."""
    from mathutils import Vector, noise
    nx,ny = (33,16) if width>3 else (31,16)
    pts,faces,colors = [],[],[]
    drips = [(-.40,.44),(-.31,.21),(-.14,.08),(.09,.16),(.31,.38),(.43,.19)]
    def pigment(x,y):
        def grain(s):
            return noise.noise(Vector((x*s+seed,y*s,seed*.42)))
        coarse, fine = grain(2),grain(8)
        edge = min(width/2-abs(x),height/2-abs(y))
        weather = max(0,1-edge/(.09+.07*coarse+.055*fine))
        from_top = height/2-y
        for at,length in drips:
            dx = abs(x-at*width-.025*math.sin(4*from_top+at))
            weather = max(weather, max(0,1-dx/.072)*max(0,1-from_top/(length*height)))
        mottled = max(0,(coarse+.50*fine-.41)*1.14)
        rust_mix = min(.93,max(weather,mottled))
        dust = (.70+.07*coarse+.055*fine,.65+.065*coarse+.046*fine,.56+.06*coarse+.038*fine)
        iron = (.43+.06*fine,.245+.045*fine,.155+.04*fine)
        return tuple(a+(b-a)*rust_mix for a,b in zip(dust,iron))
    for j in range(ny+1):
        y = (j/ny-.5)*height
        corner = max(0,abs(y)-(height/2-radius))
        half = width/2-radius+math.sqrt(max(0,radius**2-corner**2))
        for i in range(nx+1):
            x = (i/nx*2-1)*half
            pts.append((x,y,depth))
            colors.append(pigment(x,y))
            if i and j:
                k = j*(nx+1)+i
                faces.append((k-nx-2,k-nx-1,k,k-1))
    # Close the folded skin behind its face. An open yawed sheet casts
    # one-sided parity rays through empty space in the solid hull check.
    stride = nx+1
    border = (list(range(nx+1)) + [j*stride+nx for j in range(1,ny+1)]
              + [ny*stride+i for i in range(nx-1,-1,-1)]
              + [j*stride for j in range(ny-1,0,-1)])
    back = len(pts)
    for j,front in enumerate(border):
        px,py,pz = pts[front]
        pts.append((px,py,pz-.014))
        colors.append(colors[front])
        nxt = (j+1)%len(border)
        faces.append((front,back+j,back+nxt,border[nxt]))
    faces.append(tuple(reversed(range(back,len(pts)))))
    mat = kit.mat("scoured_sign_paint","FFFFFF",.84,.1)
    data = bpy.data.meshes.new("weathered_field")
    data.from_pydata([kit.g(*p) for p in pts],[],faces)
    data.update()
    ink = data.color_attributes.new(name="patina",type="BYTE_COLOR",domain="POINT")
    for entry,rgb in zip(ink.data,colors):
        entry.color_srgb = (*rgb,1)
    nodes = mat.node_tree.nodes
    attr = nodes.get("Patina") or nodes.new("ShaderNodeVertexColor")
    attr.name,attr.layer_name = "Patina","patina"
    mat.node_tree.links.new(attr.outputs["Color"],nodes["Principled BSDF"].inputs["Base Color"])
    kit._obj("scoured_steel",data,mat,0)


def sign_frame(x,height,yaw,roll):
    from mathutils import Matrix
    return (Matrix.Translation(kit.g(x,height,0)) @ Matrix.Rotation(math.radians(yaw),4,"Z")
            @ Matrix.Rotation(-math.radians(roll),4,"Y"))


def roadside_sign(kind):
    """Mount in a local face frame. Collision slices follow the yawed or leaning plate."""
    chevron = kind=="chevron"
    width,height,cy,x,yaw,roll = {
        "blank_a":(5.,2.6,5.5,2.5,-12,0),
        "blank_b":(2.4,1.4,3.,1.65,-6,-5),
        "chevron":(2.4,.8,2.2,1.32,-20,0),
    }[kind]
    rad = .085 if chevron else width*.041
    mount = sign_frame(x,cy,yaw,roll)
    def world(u,v,w):
        p = mount @ kit.g(u,v,w)
        return (p.x,p.z,-p.y)
    if kind=="blank_b":
        supports = [0.]
    else:
        supports = [-width*.317,width*.317]
    for u in supports:
        px,py,pz = world(u,height*.32,-.158)
        bottom_x = px+math.tan(math.radians(roll))*py
        brace(bottom_x,.017,px,py,pz,.17 if chevron else .23,.19,rust())
        for zsign in (-1,1):
            # Zinc remains in the channels. The edges and fittings are exposed to dust.
            brace(bottom_x,.22,px,py,pz+zsign*.101,.195 if not chevron else .144,
                  .024,galv())
        middle = .63 if chevron else 1.00
        mid_x = bottom_x+(px-bottom_x)*middle/py
        kit.box("post_collar",(.265,.14,.25),(mid_x,middle,pz),rust(),.009)
        solid_box("stake_socket",(.29,.24,.29),(bottom_x,.12,pz),galv(),.018)
    start = len(kit.parts)
    plate("rolled_edge",rounded_panel(0,0,width,height,rad),.115,0,rust(),.014)
    inset = .034 if chevron else .062
    # Bare zinc along the rolled bead catches light against the oxidised outer edge.
    rim = rounded_panel(0,0,width-.038,height-.038,rad-.015)
    plate("bead_highlight",rim,.011,.059,galv(),.002)
    face = rounded_panel(0,0,width-2*inset,height-2*inset,rad*.80)
    if chevron:
        arrows = []
        sign_black = kit.mat("faded_black","363329",.84)
        sign_yellow = kit.mat("sunbleached_yellow","DBC379",.68,0,.15)
        for side in (-1,1):
            plate("marker_field",face,.008,side*.073,sign_black)
            for u in (-.72,0,.72):
                points = [(u+dx,dy) for dx,dy in ((.27,.277),(-.04,.277),(-.31,0),
                                                   (-.04,-.277),(.27,-.277),(-.003,0))]
                arrows.append(plate("chevron",points,.005,side*.082,sign_yellow))
                # The sun has chalked the top edge of each reflective film.
                edge = [(u+.269,.276),(u-.038,.276),(u-.087,.226),(u+.202,.206)]
                arrows.append(plate("chalked_edge",edge,.003,side*.087,
                                    kit.mat("chalked_yellow","EBD6A4",.77,0,.15)))
            for u in (-1.095,1.095):
                bolt(u,0,side*.091,.034)
        circuit("light_strip",arrows)
    else:
        aged_face(width-2*inset,height-2*inset,rad*.80,.072,len(supports)*7)
        plate("back_of_plate",face,.008,-.061,galv())
        for v in (-height*.32,height*.32):
            kit.box("back_channel",(width*.90,.08,.11),(0,v,-.108),galv(),.012)
        # Chipped paint descends from the top lip and runs below fasteners.
        # Keep the long central area empty, as in the foreground reference.
        for t,reach in ((-.43,.12),(-.365,.15),(-.08,.06),(.19,.09),(.34,.17)):
            px,py = t*width,height/2-inset-.012
            length = reach*height
            flake = [(px-.036,py),(px+.047,py),(px+.023,py-.065),
                     (px+.016,py-.68*length),(px,py-length),(px-.004,py-.12)]
            plate("rust_run",flake,.003,.076,rust())
        for u in (-width*.398,width*.398):
            for v in (-height*.416,height*.416):
                kit.cyl("oxide_washer",.061,.012,(u,v,.078),rust(),"z",10,0)
                bolt(u,v,.093,.034)
    bpy.context.view_layer.update()
    for obj in kit.parts[start:]:
        obj.matrix_world = mount @ obj.matrix_world
    slices = math.ceil(width/.42)
    for i in range(slices):
        u0,u1 = -width/2+width*i/slices,-width/2+width*(i+1)/slices
        pts = [world(u,v,0) for u,v in ((u0,-height/2),(u1,-height/2),
                                         (u1,height/2),(u0,height/2))]
        thick = .13
        solid = [(px,py) for px,py,pz in pts]
        kit.hull_prism("sign_plate_"+str(i),solid,thick,sum(p[2] for p in pts)/4,"z")
