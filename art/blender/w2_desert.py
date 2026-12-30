"""Dry Run's telegraph line, verge and distant sandstone, in Godot metres."""
import math

import bpy
import kit

PALETTE = {
    "rock_red": ((.62, .25, .16), .9),
    "rock_rust": ((.45, .17, .11), .9),
    "rock_ochre": ((.76, .47, .24), .9),
    "rock_cream": ((.86, .72, .55), .85),
    "sand": ((.80, .52, .30), 1.0),
    "concrete_old": ((.66, .62, .56), .85),
    "asphalt_old": ((.42, .41, .42), .9),
    "paint_faded": ((.82, .78, .70), .8),
    "steel_galv": ((.60, .61, .62), .45),
    "steel_rust": ((.48, .24, .13), .8),
    "timber_old": ((.42, .30, .21), .9),
}


def mat(name):
    return kit.mat(name, *PALETTE[name])


def mesh(name, points, faces, material):
    data = bpy.data.meshes.new(name)
    data.from_pydata([kit.g(*p) for p in points], [], faces)
    data.update()
    return kit._obj(name, data, material, 0)


def rings(name, sections, material, caps=True):
    n = len(sections[0])
    faces = []
    for i in range(0, n*(len(sections)-1), n):
        for j in range(n):
            k = (j+1) % n
            faces.append((i+j, i+n+j, i+n+k, i+k))
    if caps:
        faces.extend((tuple(range(n)), tuple(reversed(range(n*(len(sections)-1), n*len(sections))))))
    return mesh(name, [p for row in sections for p in row], faces, material)


def tapered(name, a, b, bottom, top, material, sides=6):
    delta = kit.g(*b) - kit.g(*a)
    center = tuple((u+v)*.5 for u,v in zip(a,b))
    obj = kit.cyl(name, bottom, delta.length, center, material, "y", sides, 0, False, top)
    obj.rotation_euler = delta.to_track_quat("Z", "Y").to_euler()
    return obj


def road(center_x, center_z, length=42):
    kit.box("scale_road", (13.2,.12,length), (center_x,-.065,center_z), mat("asphalt_old"), 0)
    for side in (-1,1):
        kit.box("edge_line", (.12,.006,length), (center_x+side*5.6,-.002,center_z), mat("paint_faded"), 0)
        for offset in range(-int(length/2)+4, int(length/2)-1, 12):
            kit.box("lane_dash", (.15,.006,4), (center_x+side*1.8,-.002,center_z+offset), mat("paint_faded"), 0)


def van(x,z):
    kit.box("scale_van", (2.5,3.2,5.1), (x,1.6,z), mat("concrete_old"), .08)


def dawn():
    """Camera-only dawn gradient. The workshop lights still measure the asset."""
    scene = bpy.context.scene
    scene.render.film_transparent = False
    world = scene.world
    world.use_nodes = True
    nodes, link = world.node_tree.nodes, world.node_tree.links.new
    base = nodes.get("Background")
    base.inputs[0].default_value = (.52,.54,.65,1)
    sun = bpy.data.lights.new("low desert sun","SUN")
    sun.energy = 1.0
    sun.color = (1,.83,.70)
    sun.angle = math.radians(4)
    obj = bpy.data.objects.new(sun.name,sun)
    scene.collection.objects.link(obj)
    obj.rotation_euler = kit.g(-.43,-.29,1).to_track_quat("-Z","Y").to_euler()
    sky = nodes.new("ShaderNodeBackground")
    coords = nodes.new("ShaderNodeTexCoord")
    xyz = nodes.new("ShaderNodeSeparateXYZ")
    link(coords.outputs["Generated"],xyz.inputs[0])
    gradient = nodes.new("ShaderNodeValToRGB")
    ramp = gradient.color_ramp
    ramp.elements[0].color = (.93,.60,.43,1)
    ramp.elements[1].color = (.32,.37,.65,1)
    ramp.elements.new(.15).color = (.81,.57,.58,1)
    ramp.elements.new(.38).color = (.58,.53,.73,1)
    link(xyz.outputs["Z"],gradient.inputs[0])
    link(gradient.outputs[0],sky.inputs[0])
    mix = nodes.new("ShaderNodeMixShader")
    link(nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"],mix.inputs[0])
    link(base.outputs[0],mix.inputs[1])
    link(sky.outputs[0],mix.inputs[2])
    link(mix.outputs[0],nodes.get("World Output").inputs[0])


def ground(radius):
    surface = kit.mat("review_alluvium",(.65,.47,.37),1)
    nodes,link = surface.node_tree.nodes, surface.node_tree.links.new
    coords = nodes.new("ShaderNodeNewGeometry")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = .46
    noise.inputs["Detail"].default_value = 4
    link(coords.outputs["Position"],noise.inputs[0])
    colors = nodes.new("ShaderNodeValToRGB")
    colors.color_ramp.elements[0].color = (.19,.105,.084,1)
    colors.color_ramp.elements[1].color = (.54,.31,.19,1)
    link(noise.outputs["Fac"],colors.inputs[0])
    link(colors.outputs[0],nodes.get("Principled BSDF").inputs["Base Color"])
    kit.box("dust_plain",(2*radius,.12,2*radius),(0,-.068,0),surface,0)


def roadside_witness(edge_offset=4, pole_x=0, van_z=-6):
    dawn()
    ground(180)
    center = pole_x-edge_offset-6.6
    road(center,-1)
    van(center-3.6,van_z)


def pole_center(y, lean):
    return math.tan(math.radians(6))*y, -math.tan(math.radians(14))*y if lean else 0


def pole(lean=False, hull=True):
    radii = [(0,.21),(1.3,.196),(9.2,.151),(12,.13)]
    sections = []
    wood = mat("timber_old")
    for y,r in radii:
        x,z = pole_center(y,lean)
        sections.append([(x+r*math.cos(j*math.tau/10), y, z+r*math.sin(j*math.tau/10)) for j in range(10)])
    rings("peeled_cedar", sections, wood)
    # Sun checks travel along the grain on the south and west faces.
    for angle,base,length in [(3.45,.36,3.7),(2.28,4.3,2.8),(.94,7.5,2.1)]:
        line=[]
        for t,spread in [(0,0),(.23,-.095),(1,-.05),(.42,.07)]:
            y=base+length*t
            r=.207-.006*y
            x,z=pole_center(y,lean)
            line.append((x+r*math.cos(angle+spread),y,z+r*math.sin(angle+spread)))
        mesh("sapwood_check",line,[(0,1,2,3)],kit.mat("cedar_split",(.24,.17,.15),.97))
    for y in (1.13,5.6,8.85):
        x,z=pole_center(y,lean)
        r=.211-y*.0058
        kit.lathe("wire_binding",[(0,r),(.032,r),(.047,r-.012)],(x,y,z),mat("steel_rust"),"y",10)
    # Short convex slices follow both components of the rake without making a
    # staircase larger than the side tolerance in the hull's unswept axis.
    if hull:
        for i in range(12):
            x0,z0 = pole_center(i,lean)
            x1,z1 = pole_center(i+1,lean)
            r = .185-.005*i
            outline = [(z0-r,i),(z0+r,i),(z1+r,i+1),(z1-r,i+1)]
            kit.hull_prism("shaft_%02d" % i,outline,2*r,(x0+x1)/2,"x")

    for y, half_width, broken in [(11.25,1.62,False),(9.82,1.46,lean)]:
        x,z = pole_center(y,lean)
        left = -.72 if broken else -half_width
        mid = (left+half_width)/2
        # Iron strap clamps the timber to the shaft; its end tabs are visible
        # past the grain when the driver looks back at the line.
        with kit.looks_only():
            kit.box("keeper",(.40,.24,.034),(x,y,z+.111),mat("steel_rust"),.012)
            for bolt in (-.145,.145):
                kit.cyl("keeper_nut",.047,.040,(x+bolt,y,z+.143),mat("steel_galv"),"z",6,0,False)
        kit.box("crossarm", (half_width-left,.19,.20), (x+mid,y,z), wood, .026)
        if hull:
            kit.hull_box("arm_%d" % y, (half_width-left,.19,.20), (x+mid,y,z))
        with kit.looks_only():
            for s in (-1,1):
                reach = .56 if broken and s<0 else half_width*.64
                tapered("brace", (x-.04,y-.67,z+.09),(x+s*reach,y-.075,z+.09),
                        .045,.044,mat("steel_rust"),5)
            kit.cyl("arm_bolt", .090,.22,(x,y,z+.035),mat("steel_galv"),"z",6,0,False)
        if y < 11:
            with kit.looks_only():
                offsets = (1.25,) if broken else (-1.25,1.25)
                for off in offsets:
                    kit.lathe("retired_pin",[(0,.06),(.075,.055),(.095,.10),(.14,.096),(.22,.06)],
                              (x+off,y+.09,z),mat("steel_rust"),"y",8)
                if broken:
                    for j in range(3):
                        tapered("broken_endgrain",(x+left+.05,y-.056+.053*j,z+.04*j),
                                (x+left-.33+.076*j,y-.22+.144*j,z+.08*j),
                                .061,.002,mat("rock_ochre"),4)
            continue
        for off in (-1.38, -.57, 1.38):
            profile = [(0,.059),(.10,.06),(.12,.134),(.155,.146),(.177,.072),(.197,.11),(.219,.116),(.231,.065),(.249,.073)]
            kit.lathe("pin_insulator",profile,(x+off,y+.09,z),kit.mat("pin_stoneware",(.53,.57,.52),.32),"y",10)
            if hull:
                kit.hull_box("pin_%d" % (off*100),(.16,.24,.16),(x+off,y+.21,z))


def wire_between(name, start, end, sag, radius, material, segments=12, t0=0, t1=1):
    # Diamond-section ribbon has an edge against the sky from above and
    # below. Every section lies in one XY plane, including tile endpoints.
    rows = []
    for j in range(segments+1):
        t = t0+(t1-t0)*j/segments
        x,y,z = (a+(b-a)*t for a,b in zip(start,end))
        y -= 4*t*(1-t)*sag
        rows.append([(x-radius,y,z),(x,y-radius*.66,z),(x+radius,y,z),(x,y+radius*.66,z)])
    if end[2] > start[2]:
        rows = [list(reversed(row)) for row in rows]
    return rings(name,rows,material,caps=False)


def power_wire():
    y = 11.25
    x,_ = pole_center(y,False)
    for i,off in enumerate((-1.38,-.57,1.38)):
        tie = (x+off,y+.31,0)
        wire_between("line_conductor",tie,(*tie[:2],-36),1.30+i*.11,.031,kit.mat("line_oxide",(.27,.22,.21),.79))
    kit.no_collision("Conductor span suspended outside the right-of-way.")


def wire_witness():
    roadside_witness(van_z=-17)
    for z in (0,-36):
        start = len(kit.parts)
        pole(hull=False)
        for obj in kit.parts[start:]:
            obj.location += kit.g(0,0,z)


# Muted violet beds against the lighter dawn sky. Retain some of each
# sandstone's hue, with the deepest haze at the skirt and the warmest on caprock.
def haze(stone):
    rgb, rough = PALETTE[stone]
    shade = (.37, .29, .43)
    light = (.50, .35, .445)
    exposure = {"rock_rust": 0, "rock_red": .32, "rock_ochre": .70, "rock_cream": 1}[stone]
    air = [dark + (pale - dark) * exposure for dark, pale in zip(shade, light)]
    color = [base * .08 + mist * .92 for base, mist in zip(rgb, air)]
    return kit.mat("distant_" + stone, color, rough)


# One plan through bedrock benches, with broad faces, cut corners, and inset
# gullies. Independent bedding-plane setbacks make ledges visible in profile.
TABLE_PLAN = [(-.97,-.38),(-.66,-.86),(-.26,-.92),(.02,-.78),(.31,-.94),
              (.78,-.71),(.91,-.43),(.85,-.13),(1,.19),(.76,.72),(.51,.94),
              (.16,.91),(.03,.78),(-.38,.99),(-.67,.76),(-.89,.69),(-1,.29)]


def bedrock(name, center, half_size, height, levels, plan=TABLE_PLAN):
    x0,z0 = center
    rx,rz = half_size
    rows = []
    for fraction, scale_x, scale_z, dx, dz, stone in levels:
        rows.append([(x0+rx*(u*scale_x+dx),fraction*height,z0+rz*(v*scale_z+dz))
                     for u,v in plan])
    # Discrete cap blocks share bedding but settle a little differently.
    # Expose a short scarp on a few adjacent faces instead of a perfect rim.
    for j in range(len(plan)):
        u,v=plan[j]
        for i,(fraction,*_) in enumerate(levels):
            if fraction < .70:
                continue
            x,y,z=rows[i][j]
            drop=.05 if .18<u<.84 and v>.25 else .018 if u<-.62 else 0
            rows[i][j]=(x,y-height*drop,z)
    obj = rings(name, rows, haze(levels[0][-1]))
    for i,level in enumerate(levels[1:]):
        m = haze(level[-1])
        if m.name not in obj.data.materials: obj.data.materials.append(m)
        idx = obj.data.materials.find(m.name)
        for p in list(obj.data.polygons)[i*len(plan):(i+1)*len(plan)]:
            p.material_index = idx
    obj.data.polygons[-1].material_index = idx


def mesa(stepped=False):
    w,d,h = (800,400,110) if stepped else (500,300,140)
    apron = [(0,1,1,0,0,"rock_rust"),(.12,.83,.78,.01,-.02,"rock_rust"),
             (.24,.76,.67,.01,-.03,"rock_red"),(.28,.75,.68,.01,-.03,"rock_ochre"),
             (.31,.72,.64,.01,-.03,"rock_red")]
    bedrock("talus_and_plinth",(0,0),(w/2,d/2),h,apron)
    bands = [(.28,1,1,0,0,"rock_red"),(.41,.95,.87,-.01,0,"rock_red"),
             (.49,.92,.82,-.01,-.01,"rock_ochre"),(.52,.84,.76,0,-.01,"rock_cream"),
             (.87,.82,.7,-.02,-.02,"rock_red"),(.92,.85,.72,-.02,-.02,"rock_rust"),
             (1,.81,.69,-.02,-.02,"rock_ochre")]
    if stepped:
        bedrock("west_table",(-.095*w,-6),(w*.26,d*.32),h,bands)
        end_bands = [(f*.65,sx,sz,dx,dz,s) for f,sx,sz,dx,dz,s in bands]
        bedrock("east_step",(w*.19,8),(w*.185,d*.28),h,end_bands)
    else:
        bedrock("summit_table",(0,-4),(w*.355,d*.35),h,bands)
    # Attached buttresses split the front wall into headlands. Their own
    # bedding thins out before the summit rather than circling the whole mesa.
    rib_plan=[(-1,-.23),(-.47,-1),(.64,-.84),(1,.22),(.49,1),(-.66,.77)]
    ribs = [(-.22,.15,.13,.75),(.19,.14,.09,.58)] if not stepped else [(-.17,.16,.10,.83),(.18,.17,.07,.48)]
    for u,v,extent,peak in ribs:
        ledges=[(.14,1,1,0,0,"rock_rust"),(.35,.76,.75,.06,-.05,"rock_red"),
                (.39,.73,.73,.06,-.05,"rock_ochre"),(peak,.58,.60,.09,-.09,"rock_red")]
        bedrock("eroded_headland",(w*u,d*v),(w*extent,d*.14),h,ledges,rib_plan)
    if not stepped:
        buttress=[(.16,1,1,0,0,"rock_rust"),(.32,.70,.78,-.11,-.04,"rock_red"),
                  (.43,.62,.65,-.13,-.12,"rock_ochre"),(.72,.51,.54,-.18,-.14,"rock_red"),
                  (.79,.50,.53,-.18,-.14,"rock_ochre")]
        bedrock("broken_west_end",(-w*.29,d*.04),(w*.108,d*.21),h,buttress,rib_plan)
    kit.no_collision("Horizon mesa placed 1–3 km from the highway.")


def butte():
    foot = [(0,1,1,0,0,"rock_rust"),(.14,.70,.66,-.01,0,"rock_red"),
            (.23,.66,.59,-.01,-.02,"rock_ochre")]
    bedrock("shared_talus",(0,0),(80,49),180,foot)
    beds = [(.16,1,1,0,0,"rock_rust"),(.34,.76,.78,0,-.04,"rock_red"),
            (.40,.73,.72,-.03,-.04,"rock_ochre"),(.43,.68,.65,-.07,-.04,"rock_cream"),
            (.88,.60,.61,-.12,-.06,"rock_red"),(.94,.65,.64,-.12,-.06,"rock_rust"),
            (1,.59,.60,-.13,-.06,"rock_ochre")]
    bedrock("tower",(-21,-2),(41,29),180,beds)
    # A detached-looking corner fin still has a saddle back to the plinth.
    fin=[(.08,1,1,0,0,"rock_rust"),(.30,.74,.85,.03,-.03,"rock_red"),
         (.36,.65,.79,.04,-.03,"rock_ochre"),(.64,.54,.66,.11,-.05,"rock_red")]
    bedrock("sheared_corner",(-40,10),(19,20),180,fin,
            [(-1,-.45),(-.40,-1),(.63,-.90),(1,.32),(.48,1),(-.79,.68)])
    blade=[(-1,-.40),(-.50,-1),(.55,-.92),(1,-.13),(.62,.83),(-.43,1),(-.91,.51)]
    tooth=[(.06,1,1,0,0,"rock_rust"),(.29,.72,.70,.04,0,"rock_red"),
           (.45,.54,.61,.04,-.03,"rock_ochre"),(.49,.48,.53,.02,-.05,"rock_rust"),
           (.84,.39,.48,-.12,-.08,"rock_red"),(.94,.22,.32,-.19,-.12,"rock_ochre"),
           (1,.13,.20,-.21,-.16,"rock_cream")]
    bedrock("satellite_spire",(36,5),(22,21),145,tooth,blade)
    kit.no_collision("Butte and satellite spire on the skyline, at least 1 km away.")


# The first and last stations have identical profiles. The run approaching
# each end also has the same slope so the grazing light carries over a join.
RIM = [(-300,46,0),(-273,46,0),(-231,52,-2),(-210,50,-1),(-185,38,1),
       (-159,41,2),(-128,56,0),(-80,58,0),(-57,57,-2),(-44,47,-1),
       (-7,50,0),(22,53,1),(54,45,2),(83,43,1),(116,58,-1),(151,60,-1),
       (183,60,1),(207,49,0),(256,47,1),(273,46,0),(300,46,0)]


def rim():
    strips = [(0,18.0,"rock_rust"),(.20,13.4,"rock_rust"),(.29,12.4,"rock_ochre"),
              (.32,10.4,"rock_cream"),(.64,9.6,"rock_red"),(.68,7.2,"rock_ochre"),
              (.91,6.8,"rock_red"),(.95,7.4,"rock_rust"),(1,6.4,"rock_ochre")]
    tracks = []
    for sign in (-1,1):
        row = []
        for f,x,stone in strips:
            row.append([(delta+sign*x,(f*48+max(0,(f-.65)/.35)*(h-48)),z)
                        for z,h,delta in RIM])
        for i in range(len(strips)-1):
            n=len(RIM)
            faces=[(j,j+n,j+1+n,j+1) for j in range(n-1)]
            if sign<0: faces=[p[::-1] for p in faces]
            mesh("rim_bed",row[i]+row[i+1],faces,haze(strips[i+1][-1]))
        tracks.append(row[-1])
    n=len(RIM)
    mesh("caprock",tracks[0]+tracks[1],[(j,j+1,j+n+1,j+n) for j in range(n-1)],haze("rock_ochre"))
    # Six buttresses interrupt the long line of bedding. The tile boundary
    # remains in continuous bedrock, clear of the base of any buttress.
    for z,h,side in [(-216,46,1),(-143,53,-1),(-90,55,1),(18,46,1),(160,57,-1),(195,50,1)]:
        sections=[]
        for y,w,d,protrusion in [(0,4,19,13),(.31,3.5,14,13),(.43,3.1,12,12.5),
                                  (.86,2.1,10,10),(.93,2.0,9.8,10.3)]:
            placement=[(-1,-.62),(-.34,-1),(.74,-.84),(1,.36),(.2,1),(-.8,.71)]
            sections.append([(side*protrusion+u*w,y*h,z+v*d) for u,v in placement])
        cliff=rings("fractured_buttress",sections,haze("rock_red"))
        cliff.data.materials.append(haze("rock_ochre"))
        for face in list(cliff.data.polygons)[6:12]:
            face.material_index=1
    kit.no_collision("Opposite rim, 300–600 m away across the gorge.")


def horizon_witness(eye):
    # A second van sits one lane over in the foreground of the roof view.
    dawn()
    ground(2900)
    x,_,z = eye
    road(x,z-6,45)
    van(x-3.6,z-10)


# Folded, pointed blades have two faces at an angle. A tuft is built around
# the compass, so viewing it along the road or down from a roof keeps volume.
def leaf(name, root, azimuth, reach, height, width, material, sweep=0):
    x,y,z = root
    dx,dz = math.cos(azimuth), math.sin(azimuth)
    def at(t,lift,offset):
        along = t*reach
        side = offset + t*t*sweep
        return (x+along*dx-side*dz,y+height*lift,z+along*dz+side*dx)
    points = [at(0,0,-width*.25),at(0,0,width*.25),at(.40,.65,-width/2),
              at(.32,.68,0),at(.40,.65,width/2),at(1,1,0)]
    faces = [(0,3,2),(0,1,3),(1,4,3),(2,3,5),(3,4,5)]
    return mesh(name,points,faces,material)


def scrub(kind):
    straw = kit.mat("straw_bleached",(.80,.68,.45),1)
    chaff = kit.mat("chaff_ochre",(.66,.50,.29),1)
    twig = mat("timber_old")
    if kind == "a":
        for i in range(29):
            a = i*2.39996
            spread = (.18,.27,.35,.24,.30)[i%5]
            h = (.58,.44,.34,.60,.41,.37,.52)[i%7]
            root = (.12*math.cos(a),0,.10*math.sin(a))
            leaf("blade",root,a,spread+(i%4)*.022,h,.030+.005*(i%4),
                 (straw,chaff,straw)[i%3],.10*math.sin(i))
            if i%3 == 0:
                leaf("basal_curl",root,a+.4,spread*.87,h*.42,.037,chaff,-.11)
        # Tall stalks carry the forked, nodding remnants of last year's seed.
        for i in range(5):
            a=i*2.39996+.4
            x,z=.22*math.cos(a),.22*math.sin(a)
            p=(x*.6,.30,z*.6)
            q=(x,.50+.01*(i%3),z)
            tapered("dry_stalk",p,q,.007,.004,chaff,3)
            leaf("seed_head",q,a,.105,.075,.037,straw,.032)
    elif kind == "b":
        sage = kit.mat("sage_dry",(.57,.55,.41),1)
        silver = kit.mat("sage_silver",(.70,.67,.51),1)
        # Each basal cane divides into four sprays. The outer ones droop
        # toward the dirt, while inner shoots carry the top of the crown.
        # Open notches along the sprays keep the silhouette twiggy.
        for i in range(8):
            az = i*math.tau/8 + .12*math.sin(i*2)
            x,z = .16*math.cos(az),.16*math.sin(az)
            joint = (x,.16+.03*(i%3),z)
            tapered("sage_cane",(x*.3,0,z*.3),joint,.026,.010,twig,3)
            for j,(turn,reach,lift) in enumerate([(-.65,.39,.10),(.30,.46,.18),
                                                  (.67,.32,.34),(-.23,.11,.42)]):
                angle = az+turn
                dx,dz = math.cos(angle),math.sin(angle)
                # Narrow stalk, two pairs of pointed leaves and a terminal
                # leaf. Alternate their angles around a slightly bowed axis.
                outline = [(0,0),(.37,-.082),(.51,-.026),(.68,-.071),
                           (.72,-.020),(1,0),(.58,.076),(.45,.018),(.36,.058)]
                points = []
                for t,w in outline:
                    side = w*(.85+.12*(i%3)) + .058*t*t*math.sin(i+j)
                    travel = reach*t
                    height = lift*t+.090*math.sin(t*math.pi)+w*.65
                    points.append((x+dx*travel-dz*side,joint[1]+height,z+dz*travel+dx*side))
                mesh("saltbush_spray",points,[tuple(range(len(points)))],
                     (sage,silver,chaff,sage)[(i+j)%4])
    else:
        trunk=[((.01,0,.04),.087),((-.08,.41,0),.067),((.05,.83,-.05),.049),
               ((-.13,1.22,-.07),.029),((-.10,1.50,-.12),.006)]
        for (a,r),(b,s) in zip(trunk,trunk[1:]):
            tapered("snag",a,b,r,s,twig,5)
        for i in range(7):
            a=i*2.39996
            dx,dz=math.cos(a),math.sin(a)
            root=trunk[1+i%2][0]
            reach=.29+.06*(i%3)
            elbow=(root[0]+reach*dx,root[1]+.22,root[2]+reach*dz)
            end=(elbow[0]+.12*dx,elbow[1]+.24+.06*(i%3),elbow[2]+.15*dz+.11*dx)
            fork=(elbow[0]+.16*dz,elbow[1]+.17,elbow[2]-.16*dx)
            tapered("limb",root,elbow,.043,.025,twig,3)
            tapered("fork",elbow,end,.026,.004,twig,4)
            if i%2 == 0:
                tip=(end[0]+.13*dz,end[1]+.08,end[2]-.09*dx)
                tapered("sunstruck_tip",end,tip,.011,.002,chaff,3)
            tapered("spur",elbow,fork,.019,.003,twig,3)
    kit.no_collision("Dry vegetation on the outer verge, beyond the paved surface.")


def rocks():
    # The freshly broken faces of loose ledge fragments keep the bedding.
    plan=[(-1,-.32),(-.60,-1),(.37,-.90),(1,-.31),(.87,.60),(.21,1),(-.73,.78)]
    pieces=[(-1.50,.72,.98,.71,.47,.35),(-.92,-.94,.64,.52,.28,-.77),
            (-.20,.15,.39,.37,.20,.80),(.68,.99,.73,.53,.24,.06),(1.56,-1.09,.83,.64,.25,-.47)]
    for i,(x,z,w,d,h,a) in enumerate(pieces):
        rows=[]
        for y,s,dx in [(0,.86,0),(.17,1,0),(.61,.90,.015),(.72,.92,.022),(1,.67,.038)]:
            row=[]
            for u,v in plan:
                px,pz=u*w*.5*s+dx,v*d*.5*s
                row.append((x+px*math.cos(a)-pz*math.sin(a),h*y*(1+.21*u-.11*v+.10*math.sin(i+3*v)),
                            z+pz*math.cos(a)+px*math.sin(a)))
            rows.append(row)
        slab=rings("fallen_slab",rows,mat(("rock_red","rock_ochre","rock_rust")[i%3]))
        slab.data.materials.append(mat(("rock_ochre","rock_cream","rock_red")[i%3]))
        for face in list(slab.data.polygons)[2*len(plan):3*len(plan)]:
            face.material_index=1 if (face.index+i)%7 not in (0,1) else 0
        if i in (1,4):
            slab.data.polygons[-1].material_index=1
    kit.no_collision("Five loose stones on the outside of the rail.")


def fence():
    # Extend the repeating anchor list by one post on either side. The two
    # half-spans join at mid-sag and carry matching tangent and thickness.
    stations=[(-4,-.16,1.35),(0,.07,1.47),(4,.28,1.38)]
    for z,rake,h in stations:
        tapered("split_post",(6,0,z),(6+rake,h,z+.08),.094,.072,mat("timber_old"),5)
        # Pale torn fibres at the crown of each split post.
        tapered("shivered_crown",(6+rake,h-.09,z+.08),(6+rake+.041,h+.077,z+.061),
                .058,.008,mat("timber_old"),4)
        for f in (.27,.59,.86):
            kit.lathe("staple_binding",[(0,.089),(.018,.094),(.036,.088)],
                      (6+rake*f,h*f,z+.08*f),mat("steel_rust"),"y",6)
    anchors=[(z-12,r,h) for z,r,h in stations[-1:]]+stations+[(stations[0][0]+12,*stations[0][1:])]
    for (z1,r1,h1),(z2,r2,h2) in zip(anchors,anchors[1:]):
        lo,hi = max(-6,z1),min(6,z2)
        for k,f in enumerate((.27,.59,.86)):
            a=(6+r1*f-.065,h1*f,z1)
            b=(6+r2*f-.065,h2*f,z2)
            wire_between("fence_wire",a,b,.12+.022*k,.020,kit.mat("range_wire",(.40,.34,.31),.66),6,(lo-z1)/4,(hi-z1)/4)
    kit.no_collision("Old range fence six metres beyond the paved edge.")
