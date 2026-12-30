"""Freight pursuit drone from hz-drone.png. The game calls for a 2.2 m span
and 10 m sightline. The shell origin is its flight centre. Each impeller spins
inside a fixed, painted guard, leaving the four support arms stationary. The picture's scale van is omitted,
the pictured motion blur is replaced with actual swept fan blades, and the
sight has a narrow core to keep its full reach legible. No walkable surfaces.
R1: shell, guarded impellers, striped arms, eye, launcher and sightline.
R2: added cheek armour, inlet vanes, a layered lens, muzzle bands and a
beam halo. Reframed the hero on the airframe using EYE_TARGET.
R3: raked the duct stripes, added shoulder plates, spinner caps and muzzle
keys, and faded the beam halo. R4: shaded the convex optic from teal glass to
a luminous centre, fastened the duct saddles and detailed the rear exhaust.
R5: restored a small emissive blue-white hotspot within the graded glass so
the front eye remains visible from the firing distance.
R6: folded yellow armour along the fore and aft decks, painted the flank
cheeks and framed the aft vent. Switched the muzzle and beam to ruby and red
materials and feathered the penumbra across the sightline.
R7: tapered the ends of the spine to frame the exhaust and optic, then seated
the sight in an emissive aperture. The ring glow feathers inward across its
lens to preserve the dimensions of the original muzzle and airframe.
"""
import math

import kit
from hazard_c import Surface, axial_hull, band, palette

RADIUS = .345
X = 1.10 - RADIUS
Z = .65
ROTOR_Y = .04
EYE_YAW = 18
EYE_HEIGHT = 1.40
EYE_TARGET = (0,.03,-.08)
EYE_DISTANCE = .22
PLAYER_VIEW = (2.8, 1.05, -7.3)


def cross_section(w, bottom, top):
    return [(-w*.62,bottom),(-w,bottom+.095),(-w,top-.10),(-w*.66,top),
            (w*.66,top),(w,top-.10),(w,bottom+.095),(w*.62,bottom)]


def fuselage(m):
    stations = [(-.64,.225,-.11,.18),(-.50,.295,-.19,.28),(-.28,.335,-.25,.32),
                (.33,.315,-.22,.31),(.63,.26,-.16,.235),(.77,.18,-.08,.11)]
    shell = Surface()
    rows = []
    for z,w,bot,top in stations:
        rows.append(shell.ring([(x,y,z) for x,y in cross_section(w,bot,top)]))
    for a,b in zip(rows,rows[1:]):
        shell.connect(b,a,lambda i: 1 if i in (1,5) else 0)
    shell.faces.extend([rows[0],rows[-1][::-1]])
    shell.slots.extend([0,0])
    shell.object('fuselage',[m['graphite'],m['cast_steel']],(0,0,0))
    # A central box for shots, with chamfered sections following the armour.
    kit.hull_box('body',(.36,.34,.90),(0,.02,0))
    for i,(a,b) in enumerate(zip(stations,stations[1:])):
        z,w,bot,top = [(v1+v2)*.5 for v1,v2 in zip(a,b)]
        kit.hull_prism('armour_%d'%i,cross_section(w,bot,top),b[0]-a[0],z,axis='z')
    yellow = m['safety_yellow']
    # Fold the yellow spine over the raked fore and aft decks. Dark joints
    # separate the raised centre plate from the end caps.
    crown = [(-.60,.174),(-.50,.284),(-.27,.346),(.32,.346),
             (.635,.263),(.775,.126),(.738,.105),(.58,.217),(.28,.284),(-.25,.285),(-.52,.220)]
    spine = kit.prism('dorsal_armour',crown,.33,(0,0,0),yellow,axis='x',bevel=.012)
    # Narrow the end plates with the shell, framing the exhaust and optic.
    for vertex in spine.data.vertices:
        z = -vertex.co.y
        vertex.co.x *= 1 - .31*max(0,abs(z)-.36)/.42
    for sign in (-1,1):
        panel=[(-.52,.075),(-.36,.225),(.39,.21),(.55,.08),(.32,-.047),(-.31,-.098)]
        kit.prism('cheek_armour',panel,.051,(sign*.308,0,0),yellow,axis='x',bevel=.02)
        kit.box('inlet_reveal',(.036,.154,.34),(sign*.337,.065,.05),m['recess'],.012)
        for j in range(4):
            kit.box('inlet_vane',(.025,.012,.27),(sign*.36,.012+j*.035,.05),m['edge_steel'],.003)
        shoulder = [(-.51,.158),(-.30,.303),(-.085,.317),(.26,.281),(.45,.215),
                    (.42,.168),(.13,.19),(-.15,.207),(-.43,.110)]
        kit.prism('shoulder',shoulder,.12,(sign*.245,0,0),m['cast_steel'],axis='x',bevel=.014)
        for x,z in ((sign*.206,-.38),(sign*.203,.30)):
            kit.cyl('armour_pin',.017,.010,(x,.300,z),m['edge_steel'],axis='y',verts=6,bevel=0)
        # Brow on either side of the optic, cropped back to clear the duct.
        cheek=[(-.26,.168),(-.167,.184),(-.148,.09),(-.182,-.044),(-.113,-.095),
               (-.138,-.154),(-.245,-.106),(-.288,.044)]
        kit.prism('yellow_brow',[(sign*x,y) for x,y in cheek],.110,(0,0,-.575),
                  m['safety_yellow'],axis='z',bevel=.014)
    kit.box('aft_vent',(.28,.107,.038),(0,.025,.773),m['recess'],.013)
    for j in range(3):
        kit.box('aft_louvre',(.23,.011,.022),(0,-.008+j*.033,.794),m['cast_steel'],.002)
    kit.box('spine_insert',(.14,.018,.39),(0,.344,.025),m['graphite'],.008)
    for z in (-.22,.265):
        kit.box('spine_joint',(.329,.006,.011),(0,.346,z),m['recess'],.002)
    # Split tail armour frames the rear vent and extends the yellow spine
    # down to a point that is visible to a runner behind the airframe.
    tail = [(.157,-.044),(.198,-.032),(.218,.060),(.177,.120),(.15,.104)]
    for sign in (-1,1):
        kit.prism('tail_cheek',[(sign*x,y) for x,y in tail],.050,(0,0,.752),
                  yellow,axis='z',bevel=.008)


def guard(cx,cz,m):
    y = ROTOR_Y
    r = RADIUS
    profile = [(-.093,r-.034,0,1),(-.067,r,0,None),(.035,r,.205,1),
               (.096,r-.01,.205,2),(.108,r-.024,.205,2),(.101,r-.061,.205,1),
               (.070,r-.076,.205,1),(-.070,r-.076,0,1),(-.093,r-.034,0,1)]
    band('duct',(cx,y,cz),'y',profile,[m['safety_yellow'],m['graphite'],m['cast_steel']],48,12)
    mid = r-.04
    # Four touching tangents follow the annulus and leave its throat open.
    long = 2 * (r-.06) * math.sin(math.pi/4) + .075
    for sign in (-1,1):
        kit.hull_box('duct_x',(long,.188,.115),(cx,y,cz+sign*mid))
        kit.hull_box('duct_z',(.115,.188,long),(cx+sign*mid,y,cz))
    for i in (0,2,4,6):
        a = math.tau*i/8
        kit.box('clamp',(.061,.184,.091),(cx+mid*math.sin(a),y,cz+mid*math.cos(a)),
                m['cast_steel'],.008,rot=(0,a,0))
        for h in (-.048,.051):
            # Hex bolt heads on the four radial faces of the fixed saddle.
            axis = 'x' if i in (2,6) else 'z'
            kit.cyl('clamp_fastener',.010,.013,(cx+(r+.008)*math.sin(a),y+h,cz+(r+.008)*math.cos(a)),
                    m['edge_steel'],axis=axis,verts=6,bevel=0)



def rotor(number, cx, cz, m):
    pivot = (cx,ROTOR_Y,cz)
    with kit.moving('rotor_%d'%number,pivot,'rotate',(0,1,0),[0,360],'Continuous impeller spin'):
        kit.cyl('hub',.076,.12,pivot,m['graphite'],axis='y',verts=16,bevel=.012)
        kit.hull_box('hub',(.124,.12,.124),pivot)
        kit.cyl('cap',.060,.028,(cx,ROTOR_Y+.068,cz),m['safety_yellow'],axis='y',verts=16,bevel=.006)
        blades = Surface()
        # Three spanwise stations on each swept foil; the leading edge sits higher.
        for i in range(5):
            ang = math.tau*i/5
            rows = []
            for r,twist,half,lift in ((.046,0,.040,.028),(.16,.24,.049,.033),(.262,.55,.033,.021)):
                a=ang+twist
                row=[]
                for offset,h in [(-half,lift),(half,0),(half,-.009),(-half,lift-.009)]:
                    row.append((r*math.cos(a)-offset*math.sin(a),h,r*math.sin(a)+offset*math.cos(a)))
                rows.append(blades.ring(row))
            for a,b in zip(rows,rows[1:]):
                blades.connect(a,b)
            blades.faces.extend([rows[0][::-1],rows[-1]])
            blades.slots.extend([0,0])
        blades.object('impeller',[m['edge_steel']],pivot)
        kit.cyl('bearing_cap',.042,.012,(cx,ROTOR_Y+.087,cz),m['cast_steel'],axis='y',verts=12,bevel=0)


def arm(sx,sz,m):
    x0,z0 = sx*.255,sz*.32
    x1,z1 = sx*(X-.20),sz*(Z-.12)
    dx,dz = x1-x0,z1-z0
    length = math.hypot(dx,dz)
    rot = (0,math.atan2(dx,dz),0)
    center = ((x0+x1)/2,ROTOR_Y,(z0+z1)/2)
    kit.box('rotor_arm',(.13,.145,length),center,m['safety_yellow'],.020,rot=rot)
    for k in range(3):
        t = (k+.5)/3
        pos = (x0+dx*t,ROTOR_Y,z0+dz*t)
        kit.hull_box('arm_spine',(.14,.145,.14),pos)
        kit.box('arm_band',(.137,.151,.046),pos,m['graphite'],.006,rot=rot)


def face(m):
    eye_y,face_z = .085,-.635
    for name,r,depth,z,material,n in (
            ('ocular_frame',.204,.13,face_z,m['cast_steel'],8),
            ('ocular_boot',.164,.075,face_z-.073,m['recess'],24)):
        kit.cyl(name,r,depth,(0,eye_y,z),material,axis='z',verts=n,bevel=.012)
        axial_hull(name,(0,eye_y,z),r,depth,axis='z',sides=n)
    glass = kit.mat('illuminated_optic','136A79',.21,.18,.95)
    tint = glass.node_tree.nodes.new('ShaderNodeVertexColor')
    tint.layer_name = 'Lens'
    glass.node_tree.links.new(tint.outputs['Color'],glass.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    for i in range(6):
        a=math.tau*i/6
        kit.cyl('socket_fastener',.017,.012,(.18*math.cos(a),eye_y+.18*math.sin(a),face_z-.070),
                m['edge_steel'],axis='z',verts=6,bevel=0)
    hotspot = kit.mat('optic_filament','8FFAFF',.18,.05,2.2)
    iris = kit.mat('optic_iris','08CEE3',.20,.12,1.35)
    jewel = [(-.164,.001,0,2),(-.161,.040,0,1),(-.154,.073,0,0),(-.145,.102,0,0),
             (-.133,.126,0,0),(-.121,.138,0,0),(-.112,.147,0,0)]
    lens = band('light_sensor',(0,eye_y,face_z),'z',jewel,[glass,iris,hotspot],40)
    # Vertex tint carries the lens gradient into glTF. The face is convex
    # with a luminous centre and a dark seat, even in unlit surroundings.
    colors = lens.data.color_attributes.new(name='Lens',type='FLOAT_COLOR',domain='POINT')
    for vert, attr in zip(lens.data.vertices,colors.data):
        radius = math.hypot(vert.co.x,vert.co.z)/.147
        core = max(0,1-radius)**1.7
        attr.color = (.008+.90*core**2,.032+.96*core**.60,.056+.94*core**.52,1)
    barrel_y = -.157
    kit.cyl('launcher',.091,.33,(0,barrel_y,-.65),m['graphite'],axis='z',verts=16,bevel=.013)
    axial_hull('launcher',(0,barrel_y,-.65),.091,.33,axis='z')
    for z in (-.762,-.732):
        kit.cyl('retaining_band',.093,.016,(0,barrel_y,z),m['safety_yellow'],axis='z',verts=16,bevel=0)
    red = kit.mat('target_red','F8190C',.26,.06,3.6)
    ruby = kit.mat('muzzle_ruby','811410',.29,.11,.9)
    ember = kit.mat('muzzle_filament','FF2313',.24,.04,3.5)
    halo = kit.mat('sight_glow','D61913',.9,emit=2.2)
    color = halo.node_tree.nodes.new('ShaderNodeVertexColor')
    color.layer_name = 'Penumbra'
    shader = halo.node_tree.nodes['Principled BSDF']
    halo.node_tree.links.new(color.outputs['Alpha'],shader.inputs['Alpha'])
    halo.node_tree.links.new(color.outputs['Color'],shader.inputs['Base Color'])
    halo.surface_render_method='BLENDED'

    # Aperture, dark barrel face, charging ring and feathered halo all switch
    # with light_muzzle. The glow fades from the ring across the recessed glass.
    section = [(-.023,.001,0,2),(-.022,.024,0,0),(-.017,.034,0,1),(-.017,.067,0,1),
               (-.021,.077,0,2),(-.020,.087,0,0),(-.016,.096,0,1),(.015,.096,0,1),
               (-.022,.095,0,3),(-.022,.083,0,3),(-.022,.064,0,3),(-.022,.043,0,3)]
    muzzle = band('light_muzzle',(0,barrel_y,-.795),'z',section,[red,ruby,ember,halo],20)
    colors = muzzle.data.color_attributes.new(name='Penumbra',type='FLOAT_COLOR',domain='CORNER')
    for face in muzzle.data.polygons:
        if face.material_index != 3:
            for index in face.loop_indices:
                colors.data[index].color = (1,1,1,1)
            continue
        for index in face.loop_indices:
            pos = muzzle.data.vertices[muzzle.data.loops[index].vertex_index].co
            radius = math.hypot(pos.x,pos.z)
            fade = max(0, 1 - abs(radius-.083)/.040)
            colors.data[index].color = (1,.025,.01,.36*fade**2)
    for i in range(4):
        a=(i+.5)*math.tau/4
        kit.box('muzzle_key',(.018,.033,.047),(.084*math.sin(a),barrel_y+.084*math.cos(a),-.795),
                m['cast_steel'],0,rot=(0,0,-a))
    # Keep the beam's origin on the lens so the game can retract it along -z.
    sight = Surface()
    # Keep the previous core, pivot and reach. Three feathered radial slices
    # carry the penumbra in the same switchable mesh as the emitter's core.
    light = []
    core_rows = []
    for z,r in [(0,.017),(-10,.011)]:
        core_rows.append(sight.ring([(r*math.cos(math.tau*i/16),r*math.sin(math.tau*i/16),z)
                                    for i in range(16)]))
        light.extend([(1,1,1,1)]*16)
    sight.connect(core_rows[1],core_rows[0])
    for layer in range(3):
        a = math.pi*layer/3
        previous = None
        for z,r,strength in [(0,.027,.37),(-.7,.045,.31),(-10,.088,.18)]:
            weights = [(-1,0),(-.53,.23),(0,1),(.53,.23),(1,0)]
            row = sight.ring([(r*side*math.cos(a),r*side*math.sin(a),z) for side,_ in weights])
            light.extend([(1,.025,.01,strength*weight) for _,weight in weights])
            if previous:
                for i in range(len(row)-1):
                    sight.faces.append((previous[i],row[i],row[i+1],previous[i+1]))
                    sight.slots.append(1)
            previous=row
    beam = sight.object('beam_target',[red,halo],(0,barrel_y,-.818))
    colors = beam.data.color_attributes.new(name='Penumbra',type='FLOAT_COLOR',domain='POINT')
    for vertex,rgba in zip(colors.data,light):
        vertex.color=rgba


def build():
    m = palette()
    fuselage(m)
    for j,(sx,sz) in enumerate([(-1,-1),(1,-1),(1,1),(-1,1)]):
        arm(sx,sz,m)
        guard(sx*X,sz*Z,m)
        rotor(j,sx*X,sz*Z,m)
    face(m)
    kit.hull_info(0,(0,0,0))
