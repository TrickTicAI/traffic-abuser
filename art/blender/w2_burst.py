"""Dry Run traffic hardware, wind effects and review staging. Godot metres."""
import math
from pathlib import Path

import bpy

import kit
from kit import box, mat


def charcoal():
    return mat("dispatch_charcoal", (.10, .11, .13), .5)


def yellow():
    return mat("dispatch_yellow", (.95, .70, .08), .5)


def amber():
    return mat("signal_amber", (1., .62, .10), .32, emit=1.2)


def tube(name, start, end, radius, material, verts=16):
    a, b = kit.g(*start), kit.g(*end)
    c = (a + b) / 2
    obj = kit.cyl(name, radius, (b-a).length, (c.x, c.z, -c.y), material,
                  axis="y", verts=verts, bevel=.009 if radius>.03 else 0)
    obj.rotation_euler = (b-a).to_track_quat("Z", "Y").to_euler()
    return obj


def floor_plate(name, outline, height, material):
    """Thin stamped shape; polygon given in horizontal x,z coordinates."""
    obj = kit.prism(name, [(x, -z) for x, z in outline], .004, (0, height, 0),
                    material, axis="z", bevel=0)
    obj.rotation_euler.x = -math.pi / 2
    return obj


def road_context(van_x=3.6, van_z=13, length=38, width=13.2, road_y=0, road_x=0, road_z=0):
    road = mat("asphalt_old", (.42, .41, .42), .9)
    paint = mat("paint_faded", (.82, .78, .70), .8)
    box("road_witness", (width, .20, length), (road_x, road_y-.105, road_z), road, .02)
    for x in (-1.8, 1.8):
        for z in range(-int(length/2)+3, int(length/2)-2, 12):
            box("lane_dash", (.16, .012, 4), (road_x+x, road_y, road_z+z), paint, 0)
    for x in (-width/2+1.15, width/2-1.15):
        box("edge", (.13, .012, length), (road_x+x, road_y, road_z), paint, 0)
    if van_z is None:
        return
    van_witness(van_x, van_z, road_y)


def van_witness(van_x, van_z, road_y=0):
    box("van_witness", (2.5, 3.2, 5.1), (van_x, road_y+1.6, van_z),
        mat("scale_van", "AFACA2", .68), .08)
    box("van_witness_roof", (2.41, .03, 4.99), (van_x, road_y+3.185, van_z),
        mat("scale_roof", "595B5C", .65), .012)


def stage(builder, at=(0, 0, 0)):
    """Make a review instance from the actual model hierarchy, free of gameplay hulls."""
    builder()
    root = kit.finish("review_instance")
    for key in ("shapes", "tops", "volumes", "cargo"):
        kit.hull[key].clear()
    kit.hull.pop("no_collision", None)
    kit.moving_parts.clear()
    root.location = kit.g(*at)
    bpy.context.view_layer.update()
    return root


def child(root, name):
    return next(obj for obj in root.children_recursive if obj.name.split(".")[0] == name)


def pitch_dump(root, degrees):
    bed = child(root, "bed")
    barrel, rod = child(root, "ram_outer"), child(root, "ram_inner")
    rest = (rod.matrix_world.translation - barrel.matrix_world.translation).normalized()
    angle = math.radians(degrees)
    bed.rotation_euler.x = angle
    bpy.context.view_layer.update()
    aimed = (rod.matrix_world.translation - barrel.matrix_world.translation).normalized()
    turn = math.atan2(rest.cross(aimed).x, rest.dot(aimed))
    barrel.rotation_euler.x = turn
    rod.rotation_euler.x = turn - angle
    bpy.context.view_layer.update()


def sheet_mesh(name, vertices, faces, material):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([kit.g(*v) for v in vertices], [], faces)
    mesh.update()
    return kit._obj(name, mesh, material, 0)


def folded_wall(side, w, h, length, folds, depth, material):
    """One continuous pleated sheet. Both faces of the steel are exposed on opening."""
    lo = -length/2+.11
    span = length-.22
    stations = [(lo,0)]
    for i in range(folds):
        for fraction, level in ((.14,0),(.29,1),(.66,1),(.81,0)):
            stations.append((lo+(i+fraction)*span/folds,level))
    stations.append((-lo,0))
    verts = []
    for z, level in stations:
        x = side*(w/2-.016-depth*(1-level))
        verts.extend([(x,.17,z),(x,h-.12,z)])
    faces = [(i,i+2,i+3,i+1) for i in range(0,len(verts)-2,2)]
    if side > 0:
        faces = [f[::-1] for f in faces]
    # The folds continue on the inside. Their edges are buried in the four
    # rails; two-sided steel renders both surfaces with a single mesh skin.
    material.use_backface_culling = False
    sheet_mesh("folded_side", verts, faces, material)


def roof_half(label, side, r, h, end, roof, container):
    count = 10 if container else 5
    inset = .15
    top = [(-end,h)]
    for i in range(count):
        z = -end+inset+(i+.5)*(2*end-2*inset)/count
        top.extend([(z-.066,h),(z-.048,h-.023),(z+.048,h-.023),(z+.066,h)])
    top.append((end,h))
    profile = [(-end,h-.085),(end,h-.085)]+list(reversed(top))
    kit.prism("roof_pressing",profile,r-.098,(side*(r-.098)/2,0,0),roof,bevel=0)
    kit.hull_box("roof_"+label,(r,.085,2*end),(side*r/2,h-.0425,0))



def shell(container=False):
    w,h,length = (2.44,2.6,12.2) if container else (2.50,2.20,5.10)
    r,end = w/2,length/2
    paint = mat("livery_a","B56E50",.79,.18) if container else mat("livery_body","E4E0D6",.62,.05)
    trim = mat("container_rail","835642",.71,.3) if container else mat("livery_trim","E8742A",.51,.15)
    roof = paint if container else mat("roof","55585B",.69,.19)
    edge = mat("casting","5F5A56",.66,.38) if container else mat("post_grey","ABA69D",.57,.3)
    floor = mat("dusty_steel","817971",.79,.25)
    steel = mat("galvanised_latch","ADB0AC",.43,.62)
    from truck import solid_box

    solid_box("floor",(w,.12,length),(0,.06,0),floor,.015)
    kit.top("floor", -r+.15,r-.15,-end+.17,end-.17,.12)
    for side in (-1,1):
        label = "l" if side<0 else "r"
        with kit.moving("half_"+label,(side*r,0,0),"rotate",(0,0,-side),[0,70],
                        "Outward from closed around the long lower edge."):
            side_x = side*(r-.052)
            kit.hull_box("side_"+label,(.103,h-.12,length),(side_x,(h+.12)/2,0))
            folded_wall(side,w,h,length,21 if container else 13,.060 if container else .030,paint)
            for y,ht in ((.16,.11),(h-.075,.15)):
                box("side_rail",(.103,ht,length-.06),(side_x,y,0),trim,.015)
            mid = side*r/2
            roof_half(label,side,r,h,end,roof,container)
            kit.top("roof_"+label,mid-r/2,mid+r/2,-end,end,h)
            # The door hardware is recessed into its end frame. Neither
            # a centre post nor a transverse roof bow bridges the two halves.
            for sign in (-1,1):
                z = sign*(end-.096)
                solid_box("end_"+label+str(sign),(r-.014,h-.20,.048),
                          (mid,(h+.04)/2,z),paint,.016)
                box("end_rail",(r-.008,.14,.13),(mid,h-.072,sign*(end-.065)),trim,.014)
                box("corner_post",(.105,h-.13,.13),(side*(r-.0525),(h+.13)/2,sign*(end-.065)),
                    edge,.011)
            if not container:
                rail = mat("interior_frame","A79D8D",.78,.12)
                for z in (-end+.46,0,end-.46):
                    box("interior_stile",(.036,h-.21,.08),(side*(r-.082),h*.52,z),rail,0)
                    box("inside_roof_bow",(r-.10,.033,.08),(mid,h-.092,z),rail,0)
            for z in (-end+.28, end-.28):
                box("hinge_leaf",(.045,.22,.28),(side*(r-.0225),.23,z),edge,.012)
            for y in (.24,h-.18):
                box("keeper",(.17,.075,.074),(side*r*.57,y,end-.071),edge,.008)
            kit.cyl("door_rod",.025,h-.38,(side*r*.57,h/2+.03,end-.051),steel,
                    axis="y",verts=8,bevel=0)
            box("cam_handle",(.27,.052,.049),(side*r*.50,.72,end-.029),steel,.008)
            if container:
                for y in (.44, 1.15, 1.90):
                    box("door_pressing",(r-.23,.15,.05),(mid,y,end-.059),paint,0)
                for sign in (-1,1):
                    for y in (.12,h-.09):
                        box("corner_casting",(.17,.17,.19),(side*(r-.085),y,sign*(end-.095)),edge,.019)
                        box("casting_socket",(.079,.075,.01),(side*(r-.085),y,sign*(end-.006)),charcoal(),0)
            else:
                box("inset_livery_panel",(.035,.98,length-.77),(side*(r-.018),1.26,0),
                    mat("livery_panel","F0EBDE",.6,.04),.016)
                for j in range(6):
                    box("pressed_door_slat",(r-.19,.043,.026),(mid,.41+.25*j,end-.061),edge,0)


def open_shell(builder, at=(0,0,0)):
    root = stage(builder, at)
    for label, angle in (("half_l",70),("half_r",-70)):
        child(root,label).rotation_euler.y = -math.radians(angle)
    bpy.context.view_layer.update()
    return root


def shell_context(length):
    road_context(van_x=3.6, van_z=-13, road_y=-1.0)
    box("witness_chassis", (2.28,.34,length-.14), (0,-.17,0), charcoal(), .04)
    for z in (-length/2+.85, length/2-.85):
        for side in (-1,1):
            kit.cyl("witness_tire",.49,.32,(side*1.03,-.51,z),charcoal(),axis="x",verts=16)
            kit.cyl("witness_hub",.25,.05,(side*1.19,-.51,z),
                    mat("witness_hub","777B7D",.55,.38),axis="x",verts=10)


def dust_skin(name, vertices, faces, density, sunlit=None):
    """Sand suspended in air; glTF vertex alpha fades both seams and tips."""
    from props import fade
    sand = mat("sand",(.80,.52,.30),1.0)
    sand.surface_render_method = "BLENDED"
    obj = sheet_mesh(name,vertices,faces,sand)
    for face in obj.data.polygons:
        face.use_smooth = True
    fade(obj, density)
    # Ochre in the body of a plume, pale suspended fines toward its edges.
    colors = obj.data.color_attributes["optics"]
    for i,(vertex,color) in enumerate(zip(vertices,colors.data)):
        x,y,z = vertex
        mix = .32+.21*math.sin(x*.47+y*.82+z*.31)+.16*math.cos(y*1.14-z*.24)
        alpha = color.color[3]
        body, fines = (.80,.52,.30), (.86,.72,.55)
        if sunlit is not None:
            mix = sunlit[i]
            body, fines = (.43,.26,.15), (1.0,.96,.82)
        color.color = tuple((base+(pale-base)*mix)**2.2 for base,pale in
                            zip(body,fines))+(alpha,)
    shader = sand.node_tree.nodes["Principled BSDF"]
    rgb = shader.inputs["Base Color"].default_value
    shader.inputs["Emission Color"].default_value = (rgb[0],rgb[1],rgb[2],1)
    shader.inputs["Emission Strength"].default_value = .47
    # Give one pair of layers two grain grades. Godot 4.7.2 switches on
    # COLOR_0 when it meets the *next* primitive of a mesh. Reversing the
    # two material slots in the second layer enables both shared materials
    # on import, including on the remaining single-surface layers.
    layer = int(name.rsplit("_",1)[1])
    if layer in (0,1):
        fines = bpy.data.materials.get("sand_fines")
        if fines is None:
            fines = sand.copy()
            fines.name = "sand_fines"
            fines.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = .63
        if layer == 0:
            obj.data.materials.append(fines)
        else:
            obj.data.materials[0] = fines
            obj.data.materials.append(sand)
        for face in obj.data.polygons:
            # Fines collect downwind on a streamer and aloft in the vortex.
            fine_grain = face.center.x > 3.0 if "sand_" in name else face.center.z > 15.0
            face.material_index = int(fine_grain) if layer == 0 else int(not fine_grain)
    return obj


def gust():
    import random

    kit.no_collision("Suspended sand in the crosswind. The level drives the trigger.")
    kit.volume("gust","trigger",(24,12,30),(0,6,0))
    rng = random.Random(206)
    # Broad skimming sheets turn almost horizontal at the road. Higher ribbons
    # expose a vertical face to a runner and swell near their downwind end.
    stations = (0, .13, .29, .46, .63, .77, .88, .95, 1)
    widths =   (.03, .13, .20, .26, .38, .63, 1.0, .69, .07)
    opacity =  (0, .32, .64, .79, .89, .97, 1.0, .82, 0)
    for layer, count in enumerate((10, 8, 7, 4)):
        vertices, faces, densities, sunlit = [], [], [], []
        for i in range(count):
            phase = rng.uniform(0,math.tau)
            # Different eddies break at different positions across the carriageway.
            head = -3 + 15*((i*.618 + layer*.31) % 1)
            length = rng.uniform(.69,1)*(head+12)
            left = head-length
            if i == 0:
                left, length = -12, 24
            z = -14 + 28*i/(count-1)
            y = (.12,2.48,4.83,6.89)[layer] + rng.uniform(-.42,.42)
            amplitude = (.34,.91,.99,.77)[layer] * rng.uniform(.81,1.16)
            bend = rng.uniform(.55,1.35)
            base = len(vertices)
            for j,t in enumerate(stations):
                x = left + length*t
                curl = math.sin(phase+6.2*t)
                height = y + .41*curl + .53*t*t
                if layer == 0:
                    height = .16 + .085*curl + .28*t**4
                    if i % 3 == 1:
                        height += .32 + .15*curl
                depth = z + bend * math.sin(phase+7.2*t)
                half_depth = widths[j] * (1.35 if layer == 0 else .40)
                half_height = widths[j]*amplitude
                alpha = (.78,.79,.78,.70)[layer] * opacity[j]
                for k, core in ((-1,0),(-.29,.91),(.30,1),(1,0)):
                    h = max(0,min(8,height+k*half_height))
                    # Tilt the visible face upward into the sky light, especially
                    # on the low ribbons where the dawn key grazes the asphalt.
                    zz = max(-15,min(15,depth-k*half_depth))
                    if layer == 3 and i == 0 and j == 6 and k == 1:
                        h = 8.
                    vertices.append((x,h,zz))
                    densities.append(alpha*core)
                    # The sun catches the upper rolling edge; underneath, ochre
                    # remains distinct against a luminous sky. Surface sand is pale.
                    tint = .78+.22*t if layer == 0 else .17+.80*t*t+.78*k
                    sunlit.append(max(0,min(1, tint + .05*curl)))
                if j:
                    n = base+(j-1)*4
                    for k in range(3):
                        faces.append((n+k,n+4+k,n+5+k,n+1+k))
        dust_skin("fx_sand_"+str(layer),vertices,faces,densities,sunlit)


def dust_devil():
    kit.no_collision("A spinning column of airborne sand off the highway.")
    for layer in range(3):
        verts,faces,alpha = [],[],[]
        # Each sheet drapes between helical edges. Open sky shows between
        # adjacent turns, especially around the narrow foot of the vortex.
        rows, cols = 33, 15
        for j in range(rows):
            t = j/(rows-1)
            y = 30*t
            waist = .53*math.sin(math.pi*t)**2
            radius = (1.5+4.5*t**1.8-waist)*(1-.19*layer)
            turn = layer*2.1 + math.tau*2*t + .48*math.sin(math.tau*t)
            bend = math.sin(math.pi*t)
            # The mouth spills outward while the core contracts. A narrow
            # open spiral occupies the waist, letting sky show on each turn.
            wrap = 1.85 + (7*math.pi/4-1.85)*(abs(2*t-1)**3)
            for k in range(cols):
                u = k/(cols-1)
                a = turn + wrap*u
                r = radius*(1+.12*bend*math.sin(3*a+8*t))
                verts.append((r*math.cos(a)+1.10*bend*math.sin(5*t),
                              y,r*math.sin(a)+.62*bend*math.cos(4*t)))
                taper = math.sin(math.pi*u)**.67 * math.sin(math.pi*t)**.40
                taper *= .64+.36*math.cos(4*a-16*t+layer)
                alpha.append((.64-.10*layer)*taper)
                if j and k:
                    i=j*cols+k
                    faces.append((i-cols-1,i-1,i,i-cols))
        dust_skin("fx_devil_"+str(layer),verts,faces,alpha)


def windsock():
    from truck import solid_box

    alloy = mat("steel_galv",(.60,.61,.62),.45)
    rust = mat("steel_rust",(.48,.24,.13),.8)
    concrete = mat("concrete_old",(.66,.62,.56),.85)
    orange = mat("sock_orange","F8772F",.86)
    white = mat("sock_canvas","EFE2C3",.90)
    solid_box("footing",(.67,.23,.66),(0,.115,0),concrete,.048)
    solid_box("mounting_flange",(.43,.07,.42),(0,.265,0),rust,.016)
    kit.cyl("mast",.092,5.73,(0,3.135,0),alloy,"y",12,0,radius2=.063)
    kit.hull_box("mast",(.14,5.73,.14),(0,3.135,0))
    for y in (.38,2.53,5.80):
        kit.cyl("ferrule",.108,.12,(0,y,0),rust,"y",10,0)
    for x in (-.15,.15):
        for z in (-.15,.15):
            kit.cyl("nut",.041,.045,(x,.312,z),alloy,"y",6,0)
    with kit.moving("sock",(0,6,0),"rotate",(0,1,0),[0,360],"Yaw to point the tail downwind."):
        # Fabric, hoop and shrouds are thin, non-colliding fittings. Each
        # panel is a sewn lengthwise gore; the mouth and tail are both open.
        def point(t, a):
            r = (.38-.23*t)*(1+.065*math.sin(5*a+4.5*t))
            return (.09*math.sin(4.3*t) + r*math.cos(a),
                    6.02-.37*t*t + .09*math.sin(6.9*t)*t + r*(1-.12*t)*math.sin(a),
                    -.29-2.4*t + .055*t**5*(.5+.5*math.sin(4*a)))
        with kit.looks_only():
            kit.cyl("swivel_bearing",.10,.18,(0,5.985,0),rust,axis="y",verts=10)
            for j in range(10):
                for i in range(12):
                    a,b = math.tau*i/12, math.tau*(i+1)/12
                    polygon=[point(j/10,a),point((j+1)/10,a),
                             point((j+1)/10,b),point(j/10,b)]
                    sheet_mesh("canvas_gore",polygon,[(0,1,2,3)],orange if j//2%2==0 else white)
            for i in range(12):
                a,b = math.tau*i/12,math.tau*(i+1)/12
                tube("mouth_hoop",point(0,a),point(0,b),.019,alloy,6)
                if i%3 == 0:
                    tube("bridle",(0,6,0),point(0,a),.014,alloy,6)


def ground_witness(width, length, x=0, z=0):
    box("sandy_verge",(width,.18,length),(x,-.13,z),
        mat("review_sand",(.80,.52,.30),1.0),.025)


def dawn_context():
    # A camera-only cyclorama carries the approved far buttes. The lighting
    # is independent of the camera plate, like the game's distant backdrop.
    scene = bpy.context.scene
    scene.render.film_transparent = False
    scene.world.color = (.52,.56,.65)
    world = scene.world
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (.60,.64,.78,1)
    background.inputs["Strength"].default_value = .68
    sun = bpy.data.lights.new("dawn_key", "SUN")
    sun.energy, sun.color, sun.angle = 1.45, (1.0,.83,.68), math.radians(9)
    lamp = bpy.data.objects.new("dawn_key",sun)
    scene.collection.objects.link(lamp)
    lamp.rotation_euler = kit.g(-.7,-.58,.86).to_track_quat("-Z","Y").to_euler()
    def camera_range(scene, *args):
        scene.camera.data.clip_end = max(750, scene.camera.data.clip_end)
    bpy.app.handlers.render_pre.append(camera_range)
    plate = bpy.data.materials.new("review_sky")
    plate.use_nodes = True
    nodes,links = plate.node_tree.nodes,plate.node_tree.links
    source = nodes.new("ShaderNodeTexImage")
    path = Path(__file__).resolve().parents[1]/"inputs"/"w2-sky-b.png"
    source.image = bpy.data.images.load(str(path),check_existing=True)
    emission = nodes.new("ShaderNodeEmission")
    emission.inputs["Strength"].default_value = .82
    links.new(source.outputs["Color"],emission.inputs["Color"])
    links.new(emission.outputs[0],nodes["Material Output"].inputs["Surface"])
    verts,faces = [],[]
    count = 72
    for i in range(count+1):
        angle = i*math.tau/count
        x,z = 225*math.sin(angle),-225*math.cos(angle)-12
        verts.extend([(x,-1.2,z),(x,235,z)])
        if i:
            faces.append((2*i-2,2*i,2*i+1,2*i-1))
    rim = sheet_mesh("dawn_cyclorama",verts,faces,plate)
    uv = rim.data.uv_layers.new(name="panorama")
    for loop in rim.data.loops:
        v = loop.vertex_index
        uv.data[loop.index].uv = (.38+2*(v//2)/count,float(v%2))
    rim.visible_shadow = rim.visible_diffuse = rim.visible_glossy = False
    # Broad wind-scoured streaks in the studio ground separate the amber
    # sand in flight from the quieter sand below the deck.
    terrain = bpy.data.materials["review_sand"].node_tree
    tex = terrain.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = 1.
    tex.inputs["Detail"].default_value = 2.
    coord = terrain.nodes.new("ShaderNodeTexCoord")
    mapping = terrain.nodes.new("ShaderNodeVectorMath")
    mapping.operation = "MULTIPLY"
    mapping.inputs[1].default_value = (.06,.21,.15)
    terrain.links.new(coord.outputs["Object"], mapping.inputs[0])
    terrain.links.new(mapping.outputs[0],tex.inputs["Vector"])
    palette = terrain.nodes.new("ShaderNodeValToRGB")
    palette.color_ramp.elements[0].color = (.13,.076,.048,1)
    palette.color_ramp.elements[1].color = (.43,.30,.20,1)
    terrain.links.new(tex.outputs["Fac"],palette.inputs["Fac"])
    terrain.links.new(palette.outputs["Color"],terrain.nodes["Principled BSDF"].inputs["Base Color"])


def roof_witness(both_views=False):
    """Keep the foreground trailer under the current roof camera in review only."""
    start = len(kit.parts)
    roof = mat("review_aluminium", "B5B4AF", .67, .18)
    trim = mat("review_orange", "CE792F", .63)
    box("trailer_roof", (2.48,.14,5.1), (0,3.11,-1.27), roof,.035)
    for side in (-1,1):
        box("roof_binding", (.075,.062,5.07), (side*1.205,3.19,-1.27),trim,.015)
    for i in range(8):
        box("roof_pressing", (.046,.027,4.94), ((i-3.5)*.28,3.184,-1.27),roof,.010)
    deck = kit.parts[start:]
    origins = [o.location.copy() for o in deck]

    def under_camera(scene, *args):
        camera = scene.camera
        visible = camera.data.type == "PERSP" and (both_views or camera.data.lens == 18)
        for obj, orig in zip(deck, origins):
            obj.hide_render = not visible
            obj.location = orig + kit.g(camera.location.x, 0, -camera.location.y)
    bpy.app.handlers.render_pre.append(under_camera)


def road_grain():
    tree = bpy.data.materials["asphalt_old"].node_tree
    texture = tree.nodes.new("ShaderNodeTexImage")
    texture.image = bpy.data.images.load(
        str(Path(__file__).resolve().parents[1] / "inputs/w2-tex-road.png"),check_existing=True)
    coords = tree.nodes.new("ShaderNodeTexCoord")
    scale = tree.nodes.new("ShaderNodeVectorMath")
    scale.operation = "SCALE"
    scale.inputs["Scale"].default_value = .14
    levels = tree.nodes.new("ShaderNodeValToRGB")
    levels.color_ramp.elements[0].color = (.073,.077,.089,1)
    levels.color_ramp.elements[1].position = .55
    levels.color_ramp.elements[1].color = (.25,.25,.26,1)
    tree.links.new(coords.outputs["Object"],scale.inputs[0])
    tree.links.new(scale.outputs[0],texture.inputs["Vector"])
    tree.links.new(texture.outputs["Color"],levels.inputs["Fac"])
    tree.links.new(levels.outputs["Color"],tree.nodes["Principled BSDF"].inputs["Base Color"])


def gust_context(both_views=False):
    road_context(van_z=None, length=400, road_z=-30)
    road_grain()
    roof_witness(both_views)
    ground_witness(500,500,z=-60)
    # The far left of the band crosses rock, the right crosses open sky.
    # Use the integrated kit's exported rock, at its actual scale.
    models = Path(__file__).resolve().parents[2] / "assets/models"
    yaw = math.radians(135)
    ledges = [
        ("w2_rock_pile_b",(-10,-.5,-102)),
        ("w2_talus",(-14,0,-95)),
        ("w2_wall_low",(-15,-2,-102)),
    ]
    for i, wall in enumerate(("w2_wall_c","w2_wall_a","w2_wall_b")):
        x, z = -32-17*i, -85+17*i
        y = -26+3*i
        ledges.extend(((wall,(x,y,z)), ("w2_wall_top",(x,y+36,z))))
    rocks = []
    for model, position in ledges:
        bpy.ops.import_scene.gltf(filepath=str(models / (model+".glb")))
        root = next(o for o in bpy.context.selected_objects if o.parent is None)
        root.location = kit.g(*position)
        root.rotation_mode = "XYZ"
        root.rotation_euler.z = yaw
        rocks.extend(root.children_recursive)
    dawn_context()

    def frame_background(scene, *args):
        perspective = scene.camera.data.type == "PERSP"
        scene.render.film_transparent = not perspective
        for obj in rocks:
            obj.hide_render = not perspective
        for name in ("sandy_verge","dawn_cyclorama"):
            bpy.data.objects[name].hide_render = not perspective
    bpy.app.handlers.render_pre.append(frame_background)
