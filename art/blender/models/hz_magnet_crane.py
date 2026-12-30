"""Three-lane refinery magnet crane from hz-magnet-crane. The scene supplies
the lifted truck. The 12 m opening and 3.5 m disc follow the game dimensions.
Chains are a short bridle on the travelling magnet; a telescoping centre
pendant preserves the connection to the trolley through its vertical travel. A clear projection and road ring keep the grab
zone visible without the scale van. No designated walkable tops.
R1: open braced columns, striped runway, wheeled hoist, four linked chains
and disc. R2: slimmed the chain links, classified paint as thin decoration,
widened the projection, added column sensors, bumpers and yellow wear rails.
R3: graded the projection from hot to clear, detailed the pole shoe, joints
and drive pods. R4: fitted the drive vents and plate fasteners, flattened
paint on the beam and simplified the tiny edges for the triangle budget.
"""
import math

import kit
from hazard_c import Surface, axial_hull, band, block, palette, stripe_panel

POST_X = 6.84
BEAM_Y = 9.25
DISC_Y = 5.88   # underside, also the projection's scaling pivot
DISC_R = 1.75
TROLLEY = (0, BEAM_Y, 0)
MAGNET = (0, DISC_Y, 0)
EYE_YAW = -24
EYE_HEIGHT = 4.25
EYE_DISTANCE = 1.05
PLAYER_VIEW = (2.6, 4.82, 12.6)


def side_member(name, points, width, x, material, bevel=.03):
    kit.prism(name, points, width, (x,0,0), material, axis='x', bevel=bevel)
    kit.hull_prism(name, points, width, x, 'x')


def post(side, m):
    x = side * POST_X
    block('anchor', (1.68,.52,3.40),(x,.26,0),m['graphite'],.095)
    for zsign in (-1,1):
        z = zsign
        with kit.looks_only():
            stripe_panel('anchor_flash',(x,.27,z*1.70),1.44,.30,m,.42,flush=True)
        # Paired, raking cheek girders leave real daylight between the knees.
        section = [(z*1.55,.45),(z*.87,.45),(z*.29,9.30),(z*.78,9.30)]
        side_member('raking_leg',section,.91,x,m['cast_steel'],.052)
        boot = [(z*1.57,.50),(z*.84,.50),(z*.70,2.26),(z*1.39,2.45)]
        side_member('cast_boot',boot,1.09,x,m['safety_yellow'],.065)
        # Each column face gets a distinct bolt-on wear rail and a bumper cap.
        face = [(z*1.38,2.4),(z*1.34,2.36),(z*.96,7.90),(z*1.015,7.84)]
        with kit.looks_only():
            kit.prism('amber_wear_strip',face,.21,(x,0,0),m['safety_yellow'],axis='x',bevel=.008)
        block('foot_buffer',(1.25,.35,.31),(x,.65,z*1.44),m['cast_steel'],.04)
        for dx in (-.39,.39):
            kit.cyl('boot_bolt',.056,.045,(x+dx,1.15,z*1.53),m['edge_steel'],axis='z',verts=6,bevel=0)
    for y, half in ((1.36,1.03),(4.25,.89),(6.95,.68),(8.69,.48)):
        block('spacer',(.52,.29,2*half),(x,y,0),m['graphite'],.035)
    for y0,y1,z0,z1 in [(1.45,4.23,-.98,.80),(4.34,6.89,.81,-.61),(7.04,8.72,-.60,.43)]:
        side_member('lacing',[(z0-.12,y0),(z0+.12,y0),(z1+.12,y1),(z1-.12,y1)],
                    .42,x,m['graphite'],.025)
    block('head_shoe',(1.28,1.0,1.84),(x,BEAM_Y,0),m['safety_yellow'],.09)
    for sign in (-1,1):
        kit.box('head_fender',(.85,.66,.09),(x,BEAM_Y,sign*.944),m['cast_steel'],.045)
        for dx in (-.31,.31):
            kit.cyl('head_bolt',.064,.035,(x+dx,BEAM_Y-.18,sign*1.0),m['edge_steel'],axis='z',verts=6,bevel=0)
        for dx in (-.31,.31):
            kit.cyl('top_fastener',.046,.025,(x+dx,BEAM_Y+.18,sign*1.0),m['edge_steel'],axis='z',verts=6,bevel=0)
        kit.box('end_plate',(.029,.67,1.37),(x+sign*.65,BEAM_Y,0),m['cast_steel'],.022)


def chain(a, b, count, m):
    from mathutils import Vector
    a,b = Vector(a),Vector(b)
    up = (b-a).normalized()
    across = up.cross(Vector((0,1,0))).normalized()
    normal = up.cross(across)
    step = (b-a).length / count
    for i in range(count):
        center = a.lerp(b,(i+.5)/count)
        wide = across if i%2==0 else normal
        plane_normal = up.cross(wide)
        surface = Surface()
        rows = []
        for j in range(8):
            ang = math.tau*j/8
            point = wide*(.077*math.cos(ang)) + up*(step*.70*math.sin(ang))
            outward = (wide*math.cos(ang)/.077 + up*math.sin(ang)/(step*.70)).normalized()
            rows.append(surface.ring([point + .032*(outward*math.cos(k*math.tau/5) +
                                      plane_normal*math.sin(k*math.tau/5)) for k in range(5)]))
        for start, end in zip(rows, rows[1:]+rows[:1]):
            surface.connect(start,end)
        with kit.looks_only():
            surface.object('shackle', [m['edge_steel']], center, smooth=True)


def projection(m):
    # An open cone lets the real game vehicle remain visible inside it.
    red = kit.mat('projected_field','FF3915',.8,emit=.65)
    shader = red.node_tree.nodes['Principled BSDF']
    red.surface_render_method = 'BLENDED'
    # Same material for the field, with vertex alpha interpolated between its
    # mouth and floor. The separate emissive paint slot outlines the footprint.
    shader.inputs['Base Color'].default_value = (.94,.028,.006,1)
    color = red.node_tree.nodes.new('ShaderNodeVertexColor')
    color.layer_name = 'Intensity'
    red.node_tree.links.new(color.outputs['Alpha'],shader.inputs['Alpha'])
    red.node_tree.links.new(color.outputs['Color'],shader.inputs['Base Color'])
    profile = [(-DISC_Y+.015,3.10,0,1),(-DISC_Y+.018,3.20,0,1),
               (-DISC_Y+.062,3.18,0,0),(-3.4,2.49,0,0),(-.02,DISC_R*.90,0,0)]
    field = band('fx_grab_cone',MAGNET,'y',profile,[red,m['warning_lens']],48)
    colors = field.data.color_attributes.new(name='Intensity',type='FLOAT_COLOR',domain='CORNER')
    for face in field.data.polygons:
        for idx in face.loop_indices:
            vertex = field.data.vertices[field.data.loops[idx].vertex_index]
            t = max(0,1+vertex.co.z/DISC_Y)
            colors.data[idx].color = (1,.047,.012,.044 + .25*t*t) if face.material_index==0 else (1,1,1,1)


def magnet(m):
    y = DISC_Y
    # Approximate the circular footprint with narrow adjoining solid bands.
    # Spacing in angle keeps the maximum radial error similar at the poles.
    for i in range(24):
        lo,hi = [DISC_R*math.sin(math.pi*(j/24-.5)) for j in (i,i+1)]
        half = math.sqrt(max(0,DISC_R**2-((lo+hi)/2)**2))
        kit.hull_box('disc_%02d'%i,(2*half,.63,hi-lo+.025),(0,y+.315,(lo+hi)/2))
    kit.cyl('pole_face', DISC_R*.96,.18,(0,y+.09,0),m['graphite'],axis='y',verts=48,bevel=.035)
    kit.cyl('coil_case', DISC_R,.47,(0,y+.375,0),m['graphite'],axis='y',verts=48,bevel=.055)
    band('rim_flash',MAGNET,'y',[(.22,DISC_R+.024,0,None),(.51,DISC_R+.024,.11,1)],
         [m['safety_yellow'],m['graphite']],48,12)
    band('light_magnet_ring',MAGNET,'y',[(.035,DISC_R*.82,0,0),(.09,DISC_R+.008,0,0),
         (.175,DISC_R+.008,0,0),(.182,DISC_R*.98,0,0)],[m['warning_lens']],64)
    for i in range(8):
        a = math.tau*i/8
        kit.box('rim_keeper',(.12,.36,.052),(DISC_R*math.sin(a),y+.39,DISC_R*math.cos(a)),
                m['cast_steel'],0,rot=(0,a,0))
    band('pole_shoe',MAGNET,'y',[(.01,DISC_R*.51,0,0),(-.013,DISC_R*.65,0,0),
         (.01,DISC_R*.75,0,0)],[m['edge_steel']],32)
    head_y = 8.08
    block('pendant',(.14,1.82,.14),(0,head_y+.86,0),m['edge_steel'],.022)
    block('bridle_crown',(.37,.24,.36),(0,head_y,0),m['cast_steel'],.06)
    for j in range(4):
        a = math.tau*(j+.5)/4
        x,z = math.cos(a)*1.22,math.sin(a)*1.22
        block('lug',(.21,.23,.20),(x,y+.67,z),m['safety_yellow'],.045)
        chain((x,y+.76,z),(x*.08,head_y-.03,z*.08),7,m)
    projection(m)
    kit.volume('grab','trigger',(6.4,DISC_Y,6.4),(0,DISC_Y/2,0))


def build():
    m = palette()
    for side in (-1,1):
        post(side,m)
    for zsign in (-1,1):
        x = -POST_X
        block('post_eye_casing',(.67,.73,.41),(x,6.12,zsign*1.05),m['safety_yellow'],.09)
        kit.cyl('post_eye_bezel',.237,.10,(x,6.12,zsign*1.285),m['graphite'],axis='z',verts=12,bevel=.014)
        kit.cyl('light_sensor_post_'+('back' if zsign>0 else 'front'),.15,.04,
                (x,6.12,zsign*1.35),m['sensor_glass'],axis='z',verts=16,bevel=0)
    clear = POST_X*2
    block('bridge_web',(clear,.80,1.02),(0,BEAM_Y,0),m['cast_steel'],.045)
    for y in (BEAM_Y-.42,BEAM_Y+.42):
        block('rail_flange',(clear,.14,1.32),(0,y,0),m['graphite'],.035)
    for sign in (-1,1):
        for x in (-4.7,-2.4,2.4,4.7):
            kit.box('web_splice',(.11,.74,.07),(x,BEAM_Y,sign*.52),m['edge_steel'],.0)
        with kit.looks_only():
            stripe_panel('bridge_chevrons',(0,BEAM_Y-.15,sign*.525),clear-1.28,.32,m,.68,flush=True)
    with kit.moving('trolley',TROLLEY,'translate',(1,0,0),[-4.6,4.6],'Lane selection along bridge'):
        block('trolley_deck',(2.65,.28,1.84),(0,BEAM_Y-.59,0),m['graphite'],.05)
        for sign in (-1,1):
            block('cheek',(2.60,.92,.25),(0,BEAM_Y,sign*.85),m['safety_yellow'],.086)
            with kit.looks_only():
                stripe_panel('trolley_flash',(0,BEAM_Y-.09,sign*.99),2.28,.43,m,.40,flush=True)
            for x in (-.87,.87):
                z = sign*.88
                kit.cyl('bogie',.27,.18,(x,BEAM_Y-.47,z),m['graphite'],axis='z',verts=16,bevel=.025)
                axial_hull('wheel',(x,BEAM_Y-.47,z),.27,.18,axis='z')
                kit.cyl('axle_cap',.155,.04,(x,BEAM_Y-.47,z+sign*.1),m['edge_steel'],axis='z',verts=12,bevel=.009)
        for zsign in (-1,1):
            kit.box('cover_intake',(.96,.17,.035),(0,BEAM_Y+.55,zsign*.928),m['recess'],.01)
        for x in (-1.0,1.0):
            block('drive_pod',(.43,.49,1.88),(x,BEAM_Y+.63,0),m['safety_yellow'],.075)
            for zsign in (-1,1):
                for j in range(3):
                    kit.box('cooling_fin',(.27,.035,.025),(x,BEAM_Y+.55+j*.09,zsign*.95),m['recess'],0)
        block('hoist_cover',(2.39,.38,1.83),(0,BEAM_Y+.55,0),m['cast_steel'],.075)
        block('cable_guide',(.34,.90,.35),(0,8.37,0),m['graphite'],.035)
        block('sensor_brow',(.53,.48,.24),(0,BEAM_Y+.40,-.91),m['graphite'],.055)
        kit.cyl('light_sensor',.165,.055,(0,BEAM_Y+.40,-1.06),m['sensor_glass'],axis='z',verts=16,bevel=0)
        with kit.moving('magnet', MAGNET,'translate',(0,1,0),[-1.8,0],
                        'Lower disc; scale the grab projection in y to meet the road'):
            magnet(m)
    kit.hull_info(0,(0,6,0))
