"""Night Shift maintenance equipment. Godot frame, road surface at y = 0."""
import math

import kit
import hazard_a as steel
from props import arc, chamfered, circuit, fade, mesh, optical_material, plate

box, cyl, lathe = kit.box, kit.cyl, kit.lathe
solid = steel.solid_box


def orange():
    return kit.mat("traffic_orange", "FA561B", .49, .02, .065)


def ivory():
    return kit.mat("retro_ivory", "FFF0D3", .39, .11, .48)


def amber():
    return kit.mat("amber_glass", "FF830F", .29, .05, 2.8)


def enamel():
    return kit.mat("traffic_yellow", "FFBE13", .46, .28)


def cement():
    return kit.mat("cast_concrete", "A69788", .95)


def cap():
    return kit.mat("cap_steel", "4E4D55", .54, .46)


def round_hull(name, x, z, bottom, height, radius):
    # Inscribe the square proxy within the round fitting's outer skin.
    kit.hull_box(name, (radius*1.65, height, radius*1.65), (x, bottom+height/2, z))


def glow(name, at, width, height, color, power=1.5, spokes=16):
    """A soft elliptical falloff on the approach plane, transparent at the rim."""
    points, faces, opacities = [], [], []
    for layer, (scale, opacity) in enumerate(((.015,.54),(.25,.25),(.59,.045),(1,0))):
        for j in range(spokes):
            a = math.tau*j/spokes
            points.append((at[0]+width*.5*scale*math.cos(a),
                           at[1]+height*.5*scale*math.sin(a), at[2]))
            opacities.append(opacity)
            if layer:
                p = (layer-1)*spokes+j
                q = (layer-1)*spokes+(j+1)%spokes
                faces.append((p,q,q+spokes,p+spokes))
    material = optical_material("scatter_"+color, color, 1, power)
    fade(mesh(name, points, faces, material), opacities)


def reflective_yellow():
    return kit.mat("reflective_ochre", "FFB928", .41, .21, .26)


def raked_foot(x,z):
    outline = chamfered(0,0,.50,.50,.075)
    vertices = [(x+u*scale,y,z+v*scale) for scale,y in ((1,0),(.94,.076))
                for u,v in outline]
    faces = [tuple(range(8)),tuple(range(8,16))]
    for a in range(8):
        b = (a+1)%8
        faces.append((a,b,b+8,a+8))
    return mesh("rubber_foot",vertices,faces,steel.black())


def cones(stations, separate=False):
    bands = []
    for i, (x,z) in enumerate(stations,1):
        start = len(kit.parts)
        base = raked_foot(x,z)
        shell = lathe("moulded_skirt", [(.075,.219),(.14,.192),(.855,.049),
                      (.90,.057),(.90,.032),(.839,.03)], (x,0,z), orange(), "y", 8)
        shell.data.materials.append(steel.black())
        for face in shell.data.polygons:
            if face.center.z > .80 and math.hypot(face.center.x, face.center.y) < .033:
                face.material_index = 1
        body = circuit("cone_shell", kit.parts[start:])
        if separate:
            # Finish batches by the first material. Keep one pickable static
            # multi-material shell per cone in the row.
            own = base.data.materials[0].copy()
            own.name = "cone_%d" % i
            body.data.materials[0] = own
        def radius(y):
            return .192+(.049-.192)*(y-.14)/(.855-.14)+.002
        for lo, hi in ((.232,.405),(.555,.66)):
            bands.append(lathe("sleeve", [(lo,radius(lo)),(hi,radius(hi))],
                          (x,0,z), ivory(), "y", 8, caps=False))
        kit.hull_box("foot_%d"%i, (.5,.07,.5), (x,.035,z))
        poly = [(x-.17,.07),(x+.17,.07),(x+.048,.90),(x-.048,.90)]
        kit.hull_prism("cone_%d"%i,poly,.17,z,"z")
    circuit("light_band", bands)


def cone():
    cones([(0,0)])


def cone_row():
    cones([(0,z) for z in (-4.5,-1.5,1.5,4.5)], separate=True)


def cone_taper():
    cones([(.6*i,-4*i) for i in range(7)])


def delineator():
    x = .20
    solid("rubber_foot", (.40,.108,.36), (x,.054,0), steel.black(), .031)
    for side in (-1,1):
        for z in (-.110,.110):
            cyl("anchor_boss", .026,.018, (x+side*.135,.112,z), cap(),"y",8,0)
    lathe("flex_collar", [(.096,.083),(.127,.109),(.190,.069)],
          (x,0,0),cap(),"y",10)
    for y in (.167,.22,.273):
        cyl("flex_rib",.072,.034,(x,y,0),cap(),"y",10,0)
    solid("blade_stem",(.12,.59,.085),(x,.415,0),steel.black(),.014)
    paddle = [(x-.058,.64),(x+.058,.64),(x+.110,.717),(x+.110,1.17),
              (x+.081,1.20),(x-.081,1.20),(x-.110,1.17),(x-.110,.717)]
    steel.solid_prism("paddle",paddle,.095,0,steel.iron(),bevel=.009)
    box("reflective_cuff",(.126,.097,.091),(x,.572,0),ivory(),.007)
    panels = []
    lens = chamfered(x,.935,.22,.45,.018)
    for side in (-1,1):
        panels.append(plate("amber_prism",lens,.016,side*.053,
                            kit.mat("paddle_amber","FFAA37",.30,0,3.1)))
        # A lenticular centre returns a pale warm flash on both approaches.
        panels.append(plate("prism_return",chamfered(x,.939,.157,.351,.018),
                            .004,side*.062,kit.mat("paddle_return","FFC373",.30,0,2.7)))
    circuit("light_marker",panels)


def flasher(name, fx, x, base, z, radius, height, halo):
    lathe("lamp_foot",[(0,radius*.76),(.035,radius),(.066,radius*.88)],
          (x,base,z),steel.black(),"y",12)
    lens = lathe(name,[(.050,radius*.82),(.077,radius),(.80*height,radius),
                 (.94*height,radius*.80),(height,radius*.47)],(x,base,z),amber(),"y",12)
    round_hull(name+"_case",x,z,base,height,radius)
    glow(fx,(x,base+height*.63,z+radius+.008),halo,halo*.70,"FF750F")
    return lens


def barrel():
    lathe("rubber_base",[(0,.29),(.038,.30),(.085,.298),(.10,.25)],(0,0,0),steel.black(),"y",12)
    lathe("drum",[(.08,.253),(.14,.27),(.64,.25),(.81,.218),(.875,.17)],
          (0,0,0),orange(),"y",12)
    for lo,hi,r1,r2 in ((.22,.392,.271,.265),(.54,.692,.260,.247)):
        lathe("tape",[(lo,r1),(hi,r2)],(0,0,0),ivory(),"y",12,caps=False)
    round_hull("drum",0,0,0,.875,.282)
    # Recessed carry bridge beside the removable two-sided barricade lamp.
    for x in (-.10,.10):
        box("handle_standoff",(.038,.068,.048),(x,.897,-.077),orange(),.006)
    box("carry_handle",(.23,.033,.052),(0,.926,-.077),orange(),.008)
    for y,r in ((.17,.273),(.416,.267),(.723,.248)):
        cyl("rolling_hoop",r,.032,(0,y,0),orange(),"y",12,.006)
    box("lamp_stem",(.105,.10,.095),(0,.905,.073),steel.iron(),.010)
    cyl("flasher_rim",.124,.082,(0,.976,.073),cap(),"z",14,.008)
    lenses = [cyl("prism_lens",.105,.016,(0,.976,.073+face*.045),amber(),"z",14,.004)
              for face in (-1,1)]
    for face in (-1,1):
        lenses.append(cyl("flasher_fresnel",.061,.011,(0,.976,.073+face*.058),
                          kit.mat("amber_fresnel_core","FFA844",.32,.01,2.2),"z",12,0))
    circuit("light_flash",lenses)
    arc("flasher_visor",.108,.124,math.radians(15),math.radians(165),.15,
        (0,.976,.073),cap(),steps=10)
    kit.hull_box("flasher",(.22,.232,.11),(0,.984,.073))
    glow("fx_glow",(0,.976,.13),.80,.49,"FF750F")


def bollard():
    solid("cast_plinth",(.34,.14,.34),(0,.07,0),cement(),.022)
    lathe("steel_body",[(.13,.118),(.18,.125),(.83,.125),(.90,.112)],
          (0,0,0),steel.iron(),"y",12)
    for y in (.30,.55):
        cyl("warning_band",.128,.15,(0,y,0),reflective_yellow(),"y",12,0)
    lantern = lathe("light_marker",[(.81,.118),(.85,.125),(1.045,.125),(1.075,.106)],
                    (0,0,0),amber(),"y",12)
    lantern.data.materials.append(kit.mat("warm_diffuser","FFCE86",.32,0,1.9))
    for face in lantern.data.polygons:
        tier, spoke = divmod(face.index,12)
        if tier == 1 and spoke%3 != 0:
            face.material_index = 1
    for x in (-.104,.104):
        for z in (-.105,.105):
            cyl("anchor_head",.018,.018,(x,.148,z),steel.rim(),"y",6,0)
    for j in range(4):
        a = j*math.pi/2+.26
        box("cap_guard",(.028,.273,.030),(.121*math.cos(a),.946,.121*math.sin(a)),cap(),.005)
    for y in (.178,.80):
        cyl("cast_collar",.14,.05,(0,y,0),steel.rim(),"y",12,.006)
    cyl("bonnet",.116,.032,(0,1.084,0),cap(),"y",12,.008)
    round_hull("post",0,0,.14,.96,.125)


def guard_hoop():
    radius = .045
    # Sweep a tube around two 90-degree mandrel bends in the x/y plane.
    run = [(-.755,.045,0)]
    for x, start in ((-.59,math.pi),(.59,math.pi/2)):
        for j in range(5):
            a = start-j*math.pi/8
            run.append((x+.165*math.cos(a),.79+.165*math.sin(a),math.pi-a))
    run.append((.755,.045,math.pi))
    points, faces = [], []
    for row,(x,y,turn) in enumerate(run):
        for j in range(8):
            a = j*math.tau/8
            points.append((x+radius*math.cos(a)*math.cos(turn),
                           y-radius*math.cos(a)*math.sin(turn),radius*math.sin(a)))
            if row:
                p = (row-1)*8+j
                q = (row-1)*8+(j+1)%8
                faces.append((p,q,q+8,p+8))
    faces.extend((tuple(range(8)),tuple(range(len(points)-8,len(points)))))
    mesh("bent_tube",points,faces,reflective_yellow())
    cyl("mid_rail",.045,1.51,(0,.46,0),reflective_yellow(),"x",8,0)
    # Retroreflective sleeves expose the crown at the toll approach, where
    # the gate has to read across the darker booth silhouette.
    cyl("crown_tape",.0455,.35,(0,.9545,0),ivory(),"x",8,0)
    for x in (-.688,.688):
        cyl("ferrule",.052,.077,(x,.46,0),cap(),"x",8,0)
    for n,x in enumerate((-.755,.755)):
        solid("anchor_%d"%n,(.17,.057,.21),(math.copysign(.715,x),.0285,0),cap(),.015)
        cyl("weld_shoe",.065,.107,(math.copysign(.735,x),.089,0),steel.iron(),"y",10,.006)
        for z in (-.073,.073):
            cyl("anchor_bolt",.017,.017,(x,.063,z),steel.rim(),"y",6,0)
        kit.hull_box("upright_%d"%n,(.085,.86,.085),(x,.46,0))
    kit.hull_box("crown",(1.42,.09,.09),(0,.946,0))
    kit.hull_box("mid",(1.51,.09,.09),(0,.46,0))


def toe_wash():
    # Bake a low-frequency rain wash into vertex colours on the two cast
    # slopes. Roughness and hue match the roadblock mortar without a texture.
    material = kit.mat("precast_rain_wash","A69788",.95)
    shader = material.node_tree.nodes["Principled BSDF"]
    attribute = material.node_tree.nodes.get("Wash")
    if not attribute:
        attribute = material.node_tree.nodes.new("ShaderNodeVertexColor")
        attribute.name, attribute.layer_name = "Wash","cast"
        material.node_tree.links.new(attribute.outputs["Color"],shader.inputs["Base Color"])
    color = tuple(shader.inputs["Base Color"].default_value)[:3]
    for face in (-1,1):
        points,tones,faces = [],[],[]
        for row,(y,z) in enumerate(((.172,.400),(.272,.338),(.425,.242))):
            for col in range(19):
                x = -1.34+col*2.68/18
                points.append((x,y,face*(z+.001)))
                runoff = .5+.3*math.sin(col*1.73+face)+.2*math.cos(col*.94)
                tones.append((.75,.91,.98)[row]-.23*runoff)
                if row and col:
                    j = len(points)-1
                    indices = (j-20,j-19,j,j-1)
                    faces.append(indices if face==1 else indices[::-1])
        patch = mesh("toe_wash",points,faces,material)
        colors = patch.data.color_attributes.new(name="cast",type="FLOAT_COLOR",domain="POINT")
        for sample,tone in zip(colors.data,tones):
            sample.color = (*[channel*tone for channel in color],1)


def block(beacon=False):
    section = [(-.4,.12),(.4,.12),(.4,.17),(.238,.43),(.238,1.075),
               (-.238,1.075),(-.238,.43),(-.4,.17)]
    kit.prism("casting",section,2.74,(0,0,0),cement(),"x",.020)
    kit.hull_prism("haunch",section[:4]+[section[-2],section[-1]],2.74,0,"x")
    kit.hull_box("web",(2.74,.645,.476),(0,.7525,0))
    # The two end rebates form a double-width vertical keyway when butted
    # together. Both front and back cheeks run to the exact 3 m joint plane.
    for side in (-1,1):
        for face in (-1,1):
            cheek = [(face*z,y) for z,y in ((.087,.12),(.4,.12),(.4,.17),
                     (.238,.43),(.238,1.075),(.087,1.075))]
            x = side*1.435
            kit.prism("key_cheek",cheek,.13,(x,0,0),cement(),"x",0)
            kit.hull_prism(f"key_haunch_{side}_{face}",cheek[:4]+[(face*.087,.43)],.13,x,"x")
            kit.hull_box(f"key_web_{side}_{face}",(.13,.645,.151),(x,.7525,face*.1625))
            solid(f"key_lip_{side}_{face}",(.13,.14,.16),(side*1.435,1.13,face*.205),cap(),0)
    for j,(x,w) in enumerate(((-1.15,.68),(0,1.13),(1.15,.68))):
        solid("bearing_%d"%j,(w,.14,.80),(x,.07,0),kit.mat("grimed_toe","80796F",.95),.012)
    solid("steel_cap",(2.74,.14,.57),(0,1.13,0),cap(),.018)
    for x in (-.77,.77):
        for sign in (-1,1):
            plate("cap_dog",[(x-.115,1.17),(x-.081,.983),(x+.077,.983),(x+.115,1.17)],
                  .041,sign*.268,cap(),0)
    # Small exposed chips in the cast skin; colours sampled by eye from the
    # approved roadblock. No image is embedded in these frequently repeated props.
    aggregate = kit.mat("exposed_aggregate","706C62",.95)
    for face in (-1,1):
        for x,y,w in ((-1.28,.456,.15),(-.84,.171,.067),(-.58,.447,.09),(.64,.441,.12),(1.19,.164,.13)):
            z = .240 if y>.4 else .401
            mesh("cast_spall",[(x,y,face*z),(x+w,y+.006,face*z),(x+w*.61,y+.021,face*z)],
                 [(0,1,2)],aggregate)
    toe_wash()
    for x in (-.74,.74):
        plate("strike_panel",chamfered(x,.727,1.40,.52,.055),.062,.255,steel.black(),0)
        steel.bands(x-.64,x+.64,.494,.96,.291,.63,.34,reflective_yellow())
        for dx in (-.605,.605):
            for y in (.535,.914):
                steel.bolt(x+dx,y,.305,.028)
    for x in (-1.25,1.25):
        for side in (-1,1):
            cyl("form_tie",.030,.012,(x,1.012,side*.242),steel.iron(),"z",8,0)
    if beacon:
        lathe("lens_socket",[(0,.15),(.037,.158),(.067,.133)],(1.02,1.2,0),steel.black(),"y",12)
        lens = lathe("light_beacon",[(.052,.137),(.066,.146),(.102,.146),(.112,.133),
                     (.158,.133),(.17,.142),(.20,.13),(.238,.091),(.255,.033)],
                     (1.02,1.2,0),steel.signal(),"y",12)
        lens.data.materials.append(steel.hot())
        for face in lens.data.polygons:
            tier,spoke = divmod(face.index,12)
            if tier in (3,5,6) and spoke%6 in (1,2):
                face.material_index = 1
        round_hull("beacon_case",1.02,0,1.2,.255,.151)
        glow("fx_glow",(1.02,1.36,.162),1.2,.81,"FF280F")
        kit.top("cap",-1.35,.82,-.255,.255,1.2)
    else:
        kit.top("cap",-1.35,1.35,-.255,.255,1.2)


def water_barrier():
    body = [(-.25,.135),(.25,.135),(.249,.26),(.157,.59),(.157,.835),
            (.12,.9),(-.12,.9),(-.157,.835),(-.157,.59),(-.249,.26)]
    for i in range(6):
        z = -5+2*i
        plastic = orange() if i%2 == 0 else kit.mat("moulded_white","DDD7C6",.53)
        # Vary the cross-section at the ends and the two hoop stations in
        # a single mould. This creates actual recessed side walls behind
        # the raised rub ribs without stacking cylinders or bevelled boxes.
        points,faces = [],[]
        for row,(offset,scale) in enumerate(((-.981,.88),(-.73,1),
                (-.67,.81),(.67,.81),(.73,1),(.981,.88))):
            for j,(u,v) in enumerate(body):
                points.append((u*scale,v,z+offset))
                if row:
                    a = (row-1)*len(body)+j
                    b = (row-1)*len(body)+(j+1)%len(body)
                    faces.append((a,b,b+len(body),a+len(body)))
        faces.extend((tuple(range(len(body))),tuple(range(len(points)-len(body),len(points)))))
        mesh("tank_shell",points,faces,plastic)
        kit.hull_prism("ballast_%d"%i,body[:4]+body[-2:],1.962,z,"z")
        kit.hull_prism("crest_%d"%i,body[3:9],1.962,z,"z")
        for j,(offset,length) in enumerate(((-.79,.40),(0,.54),(.79,.40))):
            solid("foot_%d_%d"%(i,j),(.50,.15,length),(0,.075,z+offset),plastic,0)
        # The linking rib emerges in the joint on both ends.
        box("link_knuckle",(.24,.18,2.00),(0,.46,z),plastic,0)
        plug = [( .076*math.cos(j*math.tau/8),.901,z+.49+.076*math.sin(j*math.tau/8))
                for j in range(8)]
        mesh("flush_fill_plug",plug,[tuple(reversed(range(8)))],cap())
        if i%2:
            suffix = str(i//2+1)
            round_hull("marker_"+suffix,0,z,.89,.188,.158)
            cyl("lamp_seal",.153,.035,(0,.905,z),steel.black(),"y",8,0)
            lens = lathe("light_marker_"+suffix,[(.910,.132),(.931,.157),
                         (.976,.146),(1.036,.107),(1.078,.045)],(0,0,z),amber(),"y",8)
            lens.data.materials.append(kit.mat("amber_crown","FFA945",.29,0,3.3))
            for face in lens.data.polygons:
                if face.center.z>.985:
                    face.material_index = 1
            glow("fx_glow_"+suffix,(0,.990,z+.160),.86,.53,"FF750F",spokes=8)



def crash_cushion():
    for i in range(6):
        z = .5+i
        h = 1.1-.085*i
        w = 1.2-.048*i
        center = (0,h/2-.009,z)
        cartridge = kit.mat("cartridge_ochre","AD6C27",.59,.18)
        lid_width = w-.073
        if i == 0:
            # A narrow central lid leaves two recessed lamp shelves. Lenses
            # and the deck have the same 1.10 m clearance at the tall end.
            solid("rear_cassette",(w-.04,.918,1.0),(0,.459,.50),cartridge,.012)
            solid("rear_spine",(.72,.164,.94),(0,1.0,.50),cartridge,0)
            lid_width = .75
        else:
            solid("cassette_%d"%i,(w-.04,h-.018,.944),center,cartridge,.012)
        for sign in (-1,1):
            # A corrugated steel W-beam overlaps the next crush cartridge.
            profile = [(sign*(w/2-.005+u),h*v) for u,v in
                       ((-.046,.15),(-.014,.15),(.005,.24),(-.039,.41),
                        (.005,.58),(-.027,.81),(-.059,.81),(-.028,.58),
                        (-.072,.41),(-.027,.24))]
            kit.prism("folded_guard",profile,.983,(0,0,z),steel.rim(),"z",0)
        box("cartridge_lid",(lid_width,.036,.838),(0,h-.018,z),cap(),0)
        kit.top("lid_%d"%(i+1),-lid_width/2+.045,lid_width/2-.045,z-.40,z+.40,h)
    plate("nose_plate",chamfered(0,.342,.956,.652,.064),.045,5.971,steel.black(),0)
    steel.bands(-.423,.423,.077,.602,5.9955,.40,.31,reflective_yellow())
    for s,suffix in ((-1,"_l"),(1,"_r")):
        flasher("light_flash"+suffix,"fx_glow"+suffix,s*.484,.918,.16,.092,.182,.75)


def trailer():
    axle_z = .41
    for s,side in ((-1,"l"),(1,"r")):
        x = s*.74
        cyl("tyre",.33,.21,(x,.33,axle_z+.01),steel.black(),"x",14,.025)
        cyl("road_wheel",.17,.033,(x+s*.11,.33,axle_z+.01),steel.rim(),"x",10,0)
        wheel = [(axle_z+.01+.328*math.cos(j*math.tau/12),.33+.328*math.sin(j*math.tau/12)) for j in range(12)]
        kit.hull_prism("wheel_"+side,wheel,.22,x,"x")
        for j,z in enumerate((axle_z-.68,axle_z+.68)):
            solid("jack_%s_%d"%(side,j),(.09,.53,.09),(s*.58,.265,z),steel.rim(),0)
            solid("pad_%s_%d"%(side,j),(.23,.046,.20),(s*.58,.023,z),steel.iron(),0)
    solid("trailer",(1.35,.21,1.64),(0,.474,axle_z),enamel(),.025)
    solid("battery_box",(1.09,.44,.96),(0,.799,axle_z),steel.iron(),.039)
    for side in (-1,1):
        # The trailer tongue converges on a forged towing eye.
        tongue = [(side*.51,-.79),(side*.39,-.79),(-.041*side,-1.47),(.046*side,-1.49)]
        verts = [(x,y,z+axle_z) for y in (.414,.512) for x,z in tongue]
        mesh("drawbar",verts,[(0,1,2,3),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],enamel())
    for j in range(5):
        z = axle_z-.87-j*.135
        for side in (-1,1):
            kit.hull_box("hitch_%d_%d"%(side,j),(.12,.10,.15),(side*(.398-j*.093),.463,z))
    cyl("coupler",.12,.14,(0,.473,axle_z-1.52),cap(),"y",10,0)
    kit.hull_box("coupler",(.20,.14,.18),(0,.473,axle_z-1.52))
    box("battery_lid",(1.13,.062,1.0),(0,1.008,axle_z),cap(),.014)


def lamp_faces(name,coords,radius,depth,material):
    points,faces = [],[]
    for x,y in coords:
        first = len(points)
        points.extend((x+radius*math.cos(j*math.tau/8),3.6+y+radius*math.sin(j*math.tau/8),depth)
                      for j in range(8))
        faces.append(tuple(range(first,first+8)))
    mesh(name,points,faces,material)


def arrow_board():
    trailer()
    solid("jack_sleeve",(.259,.62,.25),(0,1.323,-.04),cap(),.019)
    solid("mast",(.18,2.24,.18),(0,2.10,-.04),steel.rim(),.014)
    solid("display",(2.60,1.30,.21),(0,3.60,0),cap(),.042)
    for y in (3.19,3.98):
        box("rear_channel",(2.32,.085,.094),(0,y,-.14),steel.rim(),0)
    box("tilt_bracket",(.34,.42,.11),(0,3.32,-.16),steel.iron(),0)
    plate("face",chamfered(0,3.6,2.52,1.22,.047),.035,.109,steel.black(),0)
    # Independent complete signal masks. Coincident addresses have slightly
    # staggered depth. The review and the level energise one mask at a time.
    shaft = [(i*.155,0) for i in range(-7,8)]
    sockets = set()
    for direction,label,depth in ((-1,"left",.150),(1,"right",.142),(0,"bar",.134)):
        coords = shaft[:]
        if direction:
            coords += [(direction*(1.085-j*.185),s*j*.155) for j in (1,2,3) for s in (-1,1)]
            coords += [(direction*(.75-j*.17),s*(j+1)*.15) for j in (0,1) for s in (-1,1)]
        sockets.update(coords)
        lamp_faces("light_arrow_"+label if direction else "light_bar",coords,.061,depth,amber())
    lamp_faces("lamp_sockets", sorted(sockets), .075, .128, steel.iron())

    glow("fx_glow",(0,3.6,.161),3,.67,"FF750F")


def beacon_post():
    solid("concrete_foot",(.64,.29,.64),(0,.145,0),cement(),.046)
    solid("anchor_flange",(.37,.09,.37),(0,.33,0),cap(),.023)
    solid("upright",(.24,2.225,.24),(0,1.4775,0),steel.iron(),.018)
    # Continuous sloping wrap around all four faces of the post.
    for j in range(4):
        y = .55+j*.48
        corners = ((-.122,-.122),(.122,-.122),(.122,.122),(-.122,.122))
        for k,(x,z) in enumerate(corners):
            u,v = corners[(k+1)%4]
            a,b = y+.094*(k%2),y+.094*((k+1)%2)
            mesh("warning_chevron",[(x,a,z),(u,b,v),(u,b+.22,v),(x,a+.22,z)],[(3,2,1,0)],reflective_yellow())
    for x in (-.215,.215):
        for z in (-.215,.215):
            cyl("anchor_stud",.036,.052,(x,.303,z),steel.rim(),"y",6,0)
    for y in (.4,2.44):
        box("armour_cuff",(.279,.08,.279),(0,y,0),steel.rim(),.012)
    solid("head_plate",(.40,.07,.40),(0,2.565,0),cap(),.022)
    lathe("beacon_socket",[(0,.202),(.034,.216),(.077,.20),(.09,.175)],(0,2.6,0),steel.black(),"y",16)
    ruby = optical_material("ruby_cover","FF2A12",.36,0)
    lathe("stationary_lens",[(.075,.18),(.095,.197),(.125,.197),(.14,.18),
          (.238,.18),(.259,.186),(.288,.163),(.332,.095),(.339,.044)],
          (0,2.6,0),ruby,"y",16)
    round_hull("beacon_case",0,0,2.6,.339,.202)
    with kit.moving("beacon",(0,2.79,0),"rotate",(0,1,0),[0,360],"Spin the reflector inside the fixed warning lens."):
        mirror = [(0,.102),(.019,.089),(.051,.076),(.087,.048),(.102,.021)]
        lathe("parabolic_reflector",mirror,(0,2.797,-.035),steel.rim(),"z",12)
        core = cyl("reflector_core",.091,.023,(0,2.797,.071),steel.hot(),"z",12,0)
        stem = lathe("lamp_body",[(-.068,.081),(-.04,.139),(.049,.139),(.08,.092)],
                     (0,2.79,0),steel.signal(),"y",12)
        filament = box("filament",(.049,.141,.031),(0,2.797,.089),kit.mat("beacon_filament","FFC451",.20,0,4.2),.005)
        circuit("light_beacon",[core,stem,filament])
    glow("fx_glow",(0,2.8,.211),2,1.26,"FF280F")


def railing():
    zinc = kit.mat("galvanised_post","969DA6",.38,.44)
    brushed = kit.mat("galvanised_rails","ABB0B5",.34,.48,.10)
    markers = []
    for i,z in enumerate(range(-5,6,2)):
        solid("stanchion_%d"%i,(.12,1.08,.12),(.075,.594,z),zinc,.008)
        solid("anchor_plate_%d"%i,(.15,.065,.32),(.075,.0325,z),brushed,.008)
        for dz in (-.111,.111):
            cyl("anchor_head",.024,.022,(.075,.073,z+dz),cap(),"y",6,0)
        box("cap_saddle",(.140,.12,.188),(.075,1.091,z),zinc,.009)
        if i%3 == 1:
            box("marker_saddle",(.15,.281,.160),(.075,.924,z),steel.iron(),.008)
            for side in (-1,1):
                markers.append(box("amber_prism",(.14,.25,.018),(.075,.924,z+side*.102),
                                   kit.mat("rail_reflector","FFAA35",.31,0,3.1),
                                   .006,rot=(0,side*.34,0)))
    for j,y in enumerate((.36,.72)):
        solid("rail_%d"%j,(.07,.07,12),(.035,y,0),brushed,0)
    # Square hollow section with rolled corners. Only its long edges are
    # rounded, so the rail stays flush and continuous over a tile joint.
    profile = chamfered(.070,1.14,.12,.12,.012)
    steel.solid_prism("handrail",profile,12,0,kit.mat("galvanised_crown","B4B8BB",.34,.49,.14),"z",0)
    circuit("light_marker",markers)
