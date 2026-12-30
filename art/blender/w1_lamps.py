"""Fabricated Night Shift road furniture. Dimensions are in Godot metres."""
import math

import bpy
import kit
import hazard_a as steel
from props import chamfered, circuit, fade, mesh, optical_material, plate


def zinc():
    return kit.mat("galvanized", "89919C", .46, .61)


def enamel():
    return kit.mat("blue_black_enamel", "374454", .43, .48)


def casting():
    return kit.mat("slate_cast_steel", "596574", .50, .48)


def reflector():
    return kit.mat("amber_retroreflector", "FFAD32", .36, .09, .48)


def warning_strip():
    return kit.mat("powered_warning_amber","FF871C",.38,.04,1.9)


def hex_nuts(x, z, half_x, half_z, height, radius):
    for dx in (-half_x, half_x):
        for dz in (-half_z, half_z):
            kit.cyl("anchor_nut", radius, .09, (x+dx, height+.045, z+dz),
                    zinc(), "y", 6, 0, False)


def lamp_optics(lens_x, suffix):
    # Crossed radial cards keep the hot core visible on approach and from the side.
    points, faces, opacity = [], [], []
    steps = 14
    for angle_y in (-.62,.62):
        start = len(points)
        for band, (radius, alpha) in enumerate(((.008,.54),(.24,.24),(.50,.082),(.76,.019),(1,0))):
            for i in range(steps):
                angle = math.tau*i/steps
                across = 1.60*radius*math.cos(angle)/math.cos(angle_y)
                up = 1.5*radius*math.sin(angle)
                points.append((lens_x+across*math.cos(angle_y),10.79+up,across*math.sin(angle_y)))
                opacity.append(alpha)
                if band:
                    a = start+(band-1)*steps+i
                    b = start+(band-1)*steps+(i+1)%steps
                    faces.append((a,b,b+steps,a+steps))
    haze = optical_material("sodium_scatter","FF701D",1,1.8)
    fade(mesh("fx_glow"+suffix,points,faces,haze),opacity)

    points, faces, opacity = [], [], []
    # Fade sideways as well as down the shaft. Transparent edges keep it soft
    # against the night sky and the hard silhouette of the following gantry.
    profile = ((10.76,.78,.055),(9.3,1.17,.030),(4.0,2.0,.010),(.025,2.8,0))
    falloff = ((-1,0),(-.52,.52),(0,1),(.52,.52),(1,0))
    for angle_y in (-.64,.64):
        start = len(points)
        for row,(y,radius,alpha) in enumerate(profile):
            for col,(u,weight) in enumerate(falloff):
                across = u*radius
                points.append((lens_x+across*math.cos(angle_y),y,across*math.sin(angle_y)))
                opacity.append(weight*alpha)
                if row and col:
                    i = start+row*len(falloff)+col
                    faces.append((i-len(falloff)-1,i-len(falloff),i,i-1))
    veil = optical_material("sodium_light_shaft","FF8A32",1,.85)
    fade(mesh("beam_cone"+suffix,points,faces,veil),opacity)


def lamp_arm(x, direction, suffix):
    def outline(points):
        return [(x+direction*u,y) for u,y in points]

    # Box-section crook with two mitres and a sloping top rail.
    arm = outline([(-.18,9.81),(.19,9.81),(.19,10.12),(.54,10.47),
                   (2.28,10.76),(2.28,11.04),(.41,10.77),(-.18,10.27)])
    plate("crook",arm,.33,0,casting(),.034)
    for name,indices in (("socket",(0,1,2,7)),("elbow",(7,2,3,6)),("arm",(6,3,4,5))):
        kit.hull_prism("crook_"+name+suffix,[arm[i] for i in indices],.33,axis="z")
    head = outline([(1.91,10.84),(2.06,10.78),(3.75,10.78),(3.91,10.86),
                    (3.75,11.04),(2.12,11.08),(1.91,10.98)])
    steel.solid_prism("lantern"+suffix,head,.79,0,enamel(),bevel=.045)
    with kit.looks_only():
        for u in (2.21,2.50):
            kit.box("cooling_rib",(.075,.05,.55),(x+direction*u,11.073,0),casting(),.009)
    ferrule = outline([(.33,10.42),(.63,10.48),(.65,10.82),(.39,10.80),(.26,10.68)])
    with kit.looks_only():
        for side in (-1,1):
            plate("arm_ferrule",ferrule,.026,side*.17,zinc())
    lens_x = x+direction*2.91
    glass = kit.mat("sodium_prismatic_glass","FF6917",.23,.04,5.3)
    hot = kit.mat("sodium_arc","FFCB92",.23,0,9)
    # A hex-section diffuser returns over the front and rear edges. At long range
    # the amber edge remains visible even when the hot underside is foreshortened.
    section = [(-.42,10.847),(.42,10.847),(.42,10.777),(.32,10.711),
               (-.32,10.711),(-.42,10.777)]
    diffuser = kit.prism("diffuser",section,1.76,(lens_x,0,0),glass,"x",.018)
    arc = kit.box("arc_tube",(1.55,.037,.64),(lens_x,10.709,0),hot,.014)
    circuit("light_lamp"+suffix,[diffuser,arc])
    lamp_optics(lens_x,suffix)


def lamp(double=False):
    x = 0 if double else .30
    steel.solid_box("shoe",(.90,.17,.96),(x,.085,0),enamel(),.035)
    hex_nuts(x,0,.35,.389,.17,.070)
    base = [(x-.394,.16),(x+.394,.16),(x+.394,1.49),
            (x+.235,1.76),(x-.235,1.76),(x-.394,1.49)]
    steel.solid_prism("cast_plinth",base,.70,0,casting(),bevel=.045)
    pole = kit.lathe("mast",[(1.62,.255),(1.82,.247),(6.93,.212),
                             (7.05,.197),(10.25,.176)],(x,0,0),zinc(),"y",10)
    for face in pole.data.polygons:
        face.use_smooth = False
    kit.hull_box("mast",(.39,8.60,.39),(x,5.95,0))
    for sign in (-1,1):
        kit.box("service_hatch",(.55,.86,.047),(x,.79,.35*sign),enamel(),.048)
        for y in (.53,1.04):
            kit.box("hatch_hinge",(.055,.12,.049),(x-.24,y,.384*sign),zinc(),0)
        kit.box("hatch_latch",(.10,.18,.03),(x+.17,.79,.385*sign),zinc(),.012)
    kit.box("reflector_band",(.824,.14,.75),(x,1.37,0),reflector(),.018)
    for y,r,h in ((1.77,.266,.17),(7.0,.24,.19),(9.94,.205,.14)):
        kit.cyl("swage_collar",r,h,(x,y,0),enamel(),"y",10,.008,False)
    if double:
        kit.cyl("fork_socket",.26,.32,(x,10.04,0),enamel(),"y",10,.016,False)
        for direction,suffix in ((-1,"_l"),(1,"_r")):
            lamp_arm(x,direction,suffix)
    else:
        lamp_arm(x,-1,"")


def mast_foot(x, height, width=.90, depth=.70):
    concrete = kit.mat("weathered_concrete","85847D",.91,.04)
    steel.solid_box("foundation",(1.50,.27,1.50),(x,.135,0),concrete,.065)
    steel.solid_box("plinth",(1.32,.90,1.29),(x,.70,0),concrete,.060)
    steel.solid_box("anchor_plate",(1.18,.12,1.12),(x,1.19,0),enamel(),.018)
    hex_nuts(x,0,.48,.44,1.25,.071)
    steel.solid_box("upright",(width,height-1.24,depth),(x,(height+1.24)/2,0),casting(),.045)
    for side in (-1,1):
        kit.box("strike_band",(1.31,.36,.022),(x,.70,side*.647),steel.black(),0)
        for offset in (-.43,0,.43):
            stripe = [(x+offset+u,.70+v) for u,v in
                      ((-.19,-.16),(-.04,-.16),(.16,0),(-.04,.16),(-.19,.16),(.0,0))]
            plate("plinth_chevron",stripe,.008,side*.665,reflector())
        profile = [(side*(depth/2-.02),1.25),(side*.54,1.25),
                   (side*.54,1.36),(side*(depth/2-.02),1.85)]
        kit.prism("stiffening_fin",profile,.13,(x,0,0),zinc(),"x",.009)


def diagonal(name, x0,y0,x1,y1,z, width,depth, material, solid=False):
    length = math.hypot(x1-x0,y1-y0)
    dx,dy = -(y1-y0)*width/(2*length), (x1-x0)*width/(2*length)
    outline = [(x0+dx,y0+dy),(x1+dx,y1+dy),(x1-dx,y1-dy),(x0-dx,y0-dy)]
    if solid:
        steel.solid_prism(name,outline,depth,z,material,bevel=.015)
    else:
        plate(name,outline,depth,z,material)


def lattice(left, right, bottom, tip_top, root_top, half_depth, bays):
    """Twin truss faces; the upper chord slopes on the cantilever."""
    # Short end bays keep a complete X exposed beside the coloured panels.
    width = right-left
    end_bay = min(width/bays,2.32)
    stations = [left]+[left+end_bay+(width-2*end_bay)*i/(bays-2) for i in range(bays-1)]+[right]
    for z in (-half_depth,half_depth):
        for y0,y1 in ((bottom,bottom),(tip_top,root_top)):
            diagonal("chord",left,y0,right,y1,z,.29,.29,casting(),solid=True)
        with kit.looks_only():
            for i in range(bays):
                x0,x1 = stations[i:i+2]
                f0,f1 = (x0-left)/width,(x1-left)/width
                h0,h1 = tip_top+(root_top-tip_top)*f0,tip_top+(root_top-tip_top)*f1
                diagonal("web",x0,bottom,x1,h1,z,.205,.18,zinc())
                diagonal("web",x0,h0,x1,bottom,z-.095,.205,.18,zinc())
                if i:
                    kit.box("kingpost",(.12,h0-bottom,.12),(x0,(h0+bottom)/2,z),casting(),0)
    with kit.looks_only():
        for x in stations:
            kit.box("cross_tie",(.21,.17,2*half_depth),(x,bottom,0),enamel(),0)


def rounded_panel(x,y,width,height,radius):
    points = []
    for sx,sy,start in ((1,1,0),(-1,1,90),(-1,-1,180),(1,-1,270)):
        cx,cy = x+sx*(width/2-radius),y+sy*(height/2-radius)
        for offset in (0,30,60,90):
            angle = math.radians(start+offset)
            points.append((cx+radius*math.cos(angle),cy+radius*math.sin(angle)))
    return points


def panel(x,y,z,width,height,side):
    outline = rounded_panel if width>2.0 else chamfered
    border = outline(x,y,width,height,.20 if width>2.0 else .16)
    edge = kit.mat("rolled_aluminium_edge","BBC7CA",.45,.51,.22)
    steel.solid_prism("guide_panel_"+side,border,.17,z,edge,bevel=.025)
    color = "18795E" if side=="green" else "2765A8"
    face = kit.mat("reflective_"+side,color,.46,.13,.38)
    inset = .13 if width <= 2.0 else .20
    plate("sign_enamel",outline(x,y,width-inset,height-inset,.12),.02,z+.091,face,.006)
    for inset in (-.28,.28):
        kit.box("hat_channel",(.115,height-.20,.095),(x+width*inset,y,z-.12),casting(),.013)


def dot_matrix(width,height):
    mat = kit.mat("amber_dot_matrix_"+str(int(width*10)),"24180E",.70,0,.85)
    nodes = mat.node_tree.nodes
    if nodes.get("LED tile"):
        return mat
    # One 8x8 amber diode per repeated texture cell. The face UV still spans 0..1.
    tex = nodes.new("ShaderNodeTexImage")
    tex.name = "LED tile"
    tile = bpy.data.images.new("amber_diode",width=8,height=8,alpha=False)
    rgb = []
    for v in range(8):
        for u in range(8):
            radial = math.hypot(u-3.5,v-3.5)
            power = max(0,1-radial/2.85)
            rgb.extend((.038+.50*power,.032+.22*power,.025+.026*power,1))
    tile.pixels.foreach_set(rgb)
    tile.pack()
    tex.image = tile
    uv = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (round(width/.12),round(height/.12),1)
    links = mat.node_tree.links
    links.new(uv.outputs["UV"],mapping.inputs["Vector"])
    links.new(mapping.outputs["Vector"],tex.inputs["Vector"])
    for channel in ("Base Color","Emission Color"):
        links.new(tex.outputs["Color"],nodes["Principled BSDF"].inputs[channel])
    return mat


def message_board(x,y,z,width,height):
    # z is the outside face. This single quad is also the game's text canvas.
    shell = chamfered(x,y,width+.30,height+.30,.13)
    steel.solid_prism("controller_case",shell,.43,z-.23,enamel(),bevel=.040)
    steel.solid_box("rain_hood",(width+.40,.115,.77),(x,y+height/2+.14,z+.045),casting(),.021)
    for side in (-1,1):
        cheek = [(z-.22,y-height/2-.10),(z+.10,y-height/2-.10),
                 (z+.40,y+height/2+.11),(z-.22,y+height/2+.11)]
        steel.solid_prism("rain_cheek",cheek,.075,x+side*(width/2+.106),enamel(),"x",.012)
    half, rise = width/2,height/2
    pts = [(x-half,y-rise,z),(x+half,y-rise,z),(x+half,y+rise,z),(x-half,y+rise,z)]
    face = mesh("light_board",pts,[(0,1,2,3)],dot_matrix(width,height))
    uv = face.data.uv_layers.new(name="UVMap")
    for loop in face.data.loops:
        uv.data[loop.index].uv = ((0,0),(1,0),(1,1),(0,1))[loop.vertex_index]


def flasher(name,x,y,z,radius):
    kit.cyl("lamp_grommet",radius*1.19,.08,(x,y,z),steel.black(),"z",12,.009)
    lens = kit.lathe(name,[(.04,radius),(.065,radius),(.082,radius*.82),(.087,radius*.42)],
                     (x,y,z),kit.mat("amber_fresnel","FF5812",.24,.06,3.2),"z",12)
    lens.data.materials.append(kit.mat("amber_prism_tip","FFB45A",.28,.0,6.4))
    for face in lens.data.polygons:
        if face.center.y < -.086:
            face.material_index = 1


def lane_signal(lane,x,y,z):
    shell = chamfered(x,y,1.28,1.28,.10)
    steel.solid_prism("head_"+str(lane),shell,.35,z,enamel(),bevel=.029)
    plate("signal_mask",chamfered(x,y,1.17,1.17,.079),.02,z+.181,steel.black())
    steel.solid_box("signal_visor",(1.32,.081,.43),(x,y+.60,z+.19),casting(),.012)
    arrow = [(-.115,.48),(.115,.48),(.115,-.03),(.34,.17),(.48,.0),(0,-.49),
             (-.48,.0),(-.34,.17),(-.115,-.03)]
    cross = [(-.47,.33),(-.33,.47),(0,.14),(.33,.47),(.47,.33),(.14,0),
             (.47,-.33),(.33,-.47),(0,-.14),(-.33,-.47),(-.47,-.33),(-.14,0)]
    left = [(-.48,-.48),(-.48,.20),(-.27,.20),(-.27,-.11),
            (.30,.48),(.48,.30),(-.11,-.27),(.20,-.27),(.20,-.48)]
    right = [(-u,v) for u,v in left]
    amber = kit.mat("lane_amber","FF9418",.35,.04,2.1)
    green = kit.mat("lane_green","25FA73",.32,.04,2.6)
    for layer,(state,shape,color) in enumerate((
        ("go",arrow,green),("stop",cross,steel.signal()),("left",left,amber),("right",right,amber))):
        # Each circuit is a single lit face. All four share the same optical centre.
        points = [(x+u,y+v,z+.197+layer*.003) for u,v in shape]
        glyph = mesh(f"light_lane{lane}_{state}",points,[tuple(range(len(points)))],color)
        face = glyph.data.polygons[0]
        if face.normal.y>0:
            face.flip()


def show_review_states():
    # Called after export, or on the review scene's source meshes before instancing.
    for lane,visible in enumerate(("go","stop","left","right"),1):
        for state in ("go","stop","left","right"):
            part = bpy.data.objects.get(f"light_lane{lane}_{state}")
            if part:
                part.hide_render = state != visible


def gantry(lanes):
    half = (lanes*3.6+2.4)/2+1.2
    bottom,top = 9.03,10.97
    for x,side in ((-half,"l"),(half,"r")):
        mast_foot(x,top+.19)
        for y in (bottom,top):
            steel.solid_box("chord_saddle",(1.03,.46,1.68),(x,y,0),enamel(),.030)
            for offset in (-.32,.32):
                steel.bolt(x+offset,y,.843,.077)
        with kit.looks_only():
            for z in (-.67,.67):
                toward = -1 if x>0 else 1
                gusset = [(x,bottom-1.04),(x+toward*.36,bottom-.94),
                          (x+toward*1.19,bottom-.02),(x,bottom+.11)]
                plate("knee_plate",gusset,.13,z,casting(),.010)
        kit.cyl("beacon_socket",.18,.14,(x,top+.28,0),steel.black(),"y",10,.012)
        kit.cyl("light_beacon_"+side,.145,.20,(x,top+.43,0),steel.signal(),"y",10,.014)
        kit.hull_box("beacon_"+side,(.28,.36,.28),(x,top+.35,0))
    lattice(-half,half,bottom,top,top,.655,lanes+2)
    deck_z = -.58
    deck_y = top+.22
    steel.solid_box("service_deck",(2*half,.15,1.12),(0,deck_y,deck_z),zinc(),.018)
    kit.top("catwalk",-half+.20,half-.20,deck_z-.46,deck_z+.46,deck_y+.075)
    with kit.looks_only():
        for i in range(2*lanes+1):
            kit.box("rail_stanchion",(.08,1.04,.08),(-half+half*i/lanes,deck_y+.55,-1.08),casting(),0)
        for h in (.56,1.05):
            kit.box("handrail",(2*half,.076,.076),(0,deck_y+h,-1.08),zinc(),0)
    green = 7.0 if lanes==3 else 8.3
    blue = 3.8 if lanes==3 else 4.5
    gap = .42
    panel(-(blue+gap)/2,10.60,1.02,green,2.60,"green")
    panel((green+gap)/2,10.60,1.02,blue,2.60,"blue")
    message_board(0,8.42,1.26,7.2,1.4)
    for i in range(lanes):
        x = (i-(lanes-1)/2)*3.6
        steel.solid_box("head_yoke",(.21,1.72,.26),(x,8.27,.66),casting(),.011)
        lane_signal(i+1,x,6.89,.73)


def cantilever():
    mast_foot(.9,8.37,.80,.62)
    lattice(-5.96,.90,6.55,7.36,8.07,.49,4)
    for z in (-.51,.51):
        with kit.looks_only():
            plate("shoulder_knee",[(1.0,5.66),(.55,5.94),(-.28,6.46),(.94,6.67)],
                  .12,z,casting(),.016)
        steel.solid_box("shoulder_collar",(.90,.43,.21),(.90,8.07,z),zinc(),.022)
        for dx in (-.28,.28):
            steel.bolt(.90+dx,8.07,z+math.copysign(.112,z),.082)
    message_board(-3.46,7.64,.99,4.8,2.0)
    for x,side in ((-5.61,"l"),(-1.31,"r")):
        steel.solid_box("flasher_back",(.57,.57,.28),(x,9.06,.70),enamel(),.05)
        steel.solid_box("visor",(.61,.068,.50),(x,9.35,.84),casting(),.011)
        flasher("light_flash_"+side,x,9.06,.84,.226)


def low_beam():
    # A constant cross-section right through the seam, including its rolled corners.
    outline = [(-.255,4.4),(.255,4.4),(.30,4.445),(.30,4.94),
               (.24,5.0),(-.24,5.0),(-.30,4.94),(-.30,4.445)]
    steel.solid_prism("clearance_beam",outline,3.60,0,enamel(),"x",0)
    stripes = []
    for side in (-1,1):
        kit.box("lip",(3.60,.23,.02),(0,4.56,side*.30),steel.black(),0)
        start = len(kit.parts)
        steel.bands(-1.8,1.8,4.455,4.664,side*.315,.60,.18,warning_strip())
        stripes.extend(kit.parts[start:])
        kit.box("rolled_seam",(3.60,.043,.030),(0,4.91,side*.305),zinc(),0)
        for dx in (-1.36,0,1.36):
            kit.box("rolled_web_plate",(.26,.18,.022),(dx,4.79,side*.306),casting(),.018)
            steel.bolt(dx,4.79,side*.327,.041)
    circuit("light_strip",stripes)
    for x,side in ((-.90,"l"),(.90,"r")):
        plate("flasher_plate",chamfered(x,4.80,.45,.21,.05),.04,.32,steel.black())
        flasher("light_flash_"+side,x,4.80,.35,.101)


def hanger():
    steel.solid_box("saddle",(.59,.18,.66),(0,5.035,0),casting(),.039)
    for sign in (-1,1):
        lug = chamfered(0,5.27,.43,.40,.07)
        steel.solid_prism("clevis_ear",lug,.15,sign*.21,enamel(),bevel=.018)
    kit.cyl("lower_pin",.105,.64,(0,5.30,0),zinc(),"z",10,.014)
    kit.hull_box("pin",(.17,.18,.64),(0,5.30,0))
    steel.solid_box("drop_link",(.22,1.72,.22),(0,6.10,0),casting(),.027)
    for z in (-.326,.326):
        kit.cyl("retainer",.116,.035,(0,5.30,z),enamel(),"z",12,.004)
        kit.cyl("pin_nut",.079,.047,(0,5.30,z*1.07),zinc(),"z",6,.006)
    for y in (5.80,6.08,6.36):
        sleeve = kit.box("caution_sleeve",(.235,.14,.235),(0,y,0),reflector(),.016)
        sleeve.data.materials.append(kit.mat("hanger_amber","FF801F",.47,.06,1.45))
        for face in sleeve.data.polygons:
            if abs(face.normal.z)<.5:
                face.material_index = 1
    kit.cyl("adjuster_nut",.178,.13,(0,6.64,0),zinc(),"y",6,.006,False)
    kit.cyl("lock_nut",.17,.085,(0,6.77,0),casting(),"y",6,.005,False)
    steel.solid_box("upper_socket",(.38,.31,.39),(0,6.99,0),enamel(),.024)
    steel.solid_box("mounting_flange",(.64,.13,.59),(0,7.135,0),casting(),.024)


def chevron():
    # Both faces carry the curve warning, including on a left-edge placement.
    x,y=1.32,2.2
    angle = math.radians(-20)
    c,s = math.cos(angle),math.sin(angle)

    def local(u,v):
        return (x+u*c+v*s, -u*s+v*c)

    for dx in (-.78,.78):
        px,pz = local(dx,-.04)
        steel.solid_box("stake",(.16,2.34,.16),(px,1.17,pz),zinc(),.009)
        steel.solid_box("foot",(.30,.105,.32),(px,.045,pz),casting(),.014)
        kit.box("post_sleeve",(.21,.47,.21),(px,.295,pz),enamel(),.016)
        kit.box("socket_lip",(.23,.052,.23),(px,.52,pz),zinc(),.008)
    start = len(kit.parts)
    plate("frame",chamfered(0,y,2.4,.80,.077),.10,0,zinc(),.016)
    arrows = []
    for face in (-1,1):
        plate("warning_face",chamfered(0,y,2.31,.71,.057),.008,.053*face,enamel())
        for corner in (-1.105,1.105):
            steel.bolt(corner,y,.062*face,.037)
        for offset in (-.73,0,.73):
            pts = [(offset+u,y+v) for u,v in
                   ((.22,.29),(-.06,.29),(-.34,0),(-.06,-.29),(.22,-.29),(-.045,0))]
            arrows.append(plate("arrow",pts,.005,.062*face,warning_strip()))
    circuit("light_strip",arrows)
    for obj in kit.parts[start:]:
        u,v = obj.location.x,-obj.location.y
        px,pz = local(u,v)
        obj.location.x,obj.location.y = px,-pz
        obj.rotation_euler.z += angle
    # The runtime has no yawed box hull. Five narrow slices follow the sign face.
    for i in range(5):
        px,pz = local((i-2)*.48,0)
        kit.hull_box("panel_"+str(i),(.48*c,.80,.15),(px,y,pz))


def exit_sign():
    steel.solid_box("anchor",(.61,.16,.62),(0,.08,0),casting(),.022)
    hex_nuts(0,0,.19,.18,.16,.046)
    steel.solid_box("post",(.30,4.56,.30),(0,2.42,-.13),zinc(),.011)
    panel(0,3.90,.10,2.0,2.6,"green")
    for y in (3.18,4.48):
        steel.solid_box("cross_channel",(1.60,.107,.12),(0,y,-.10),casting(),.013)
        for x in (-.62,.62):
            steel.bolt(x,y,-.168,.040)
    kit.box("breakaway_socket",(.39,.45,.39),(0,.34,-.115),enamel(),.028)
    for dx in (-.16,.16):
        kit.cyl("shear_pin",.049,.052,(dx,.52,.105),zinc(),"z",6,0,False)
    for height in (.51,.64):
        kit.box("slip_flange",(.44,.055,.41),(0,height,-.115),casting(),.010)
    pts = [(-.61,3.27),(-.37,3.06),(.42,4.14),(.55,3.80),
           (.67,3.83),(.66,4.72),(-.17,4.57),(-.16,4.45),(.17,4.42)]
    plate("exit_arrow",pts,.018,.209,kit.mat("reflective_white","EBF2E1",.39,.1,.52),.003)
    for x,side in ((-.74,"l"),(.74,"r")):
        steel.solid_box("flash_housing",(.52,.50,.29),(x,5.44,.10),enamel(),.043)
        steel.solid_box("flasher_visor",(.56,.064,.44),(x,5.70,.20),casting(),.012)
        flasher("light_flash_"+side,x,5.44,.247,.20)
