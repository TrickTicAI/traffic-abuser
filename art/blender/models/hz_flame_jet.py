"""Roadside burner based on hz-flame-jet-b. The drawing's squat manifold sits
on a new pedestal to put the jet at roof height. The burst and pilot are
independent game effects with their origins at their outlets. The long burst
uses three tapered emissive sheets textured from the approved flame only.
Both sides carry a sensor and return plumbing so they read on approach.
R1: striped bell, casing, reservoir, beacon and seven solid flame tongues.
R2: replaced ribbon-like tongues with the cropped fire and added pedestal
access panels. Overlapped the bell hull slices and fitted the sensor socket.
R3: ribbed the anchors, vented the cheeks and plumbed the traffic-side return
with a second cyan eye. R4: sloped beacon lens, diffuser ports, warmer
plume highlights and a wider hero framing to retain the end of the burst.
R5: replaced the narrow pedestal with a striped sill, flared support, twin
accumulator banks and four handwheels. Enlarged and clad the burner casting.
R6: widened the footprint, detailed its inspection doors and end grille, and
connected the tank banks to the burner with flanged pressure risers.
R7: splayed the heel castings, added the feed-side hatch, brightened the enamel
and split the red warning bar into two faceted, separately shaded lens banks.
R8: finished the rear skid plate and mapped the approved cheek's worn paint,
recessed bolts and intake slots onto both bevelled side covers. The duplicated
plumbing, rear access and tall tower give a runner a readable machine from
either lane. No scale van is part of the hazard.
R9: aligned the cheek UV layer with the workshop's post-merge UV channel.
R10: traced its perimeter to the picture so the three slots retain their rake.
"""
import math
from pathlib import Path

import bpy
import numpy as np

import kit
from hazard_c import Surface, axial_hull, band, block, palette, plate, rod, stripe_panel

FLAME_REFERENCE = Path(__file__).resolve().parents[2] / 'inputs' / 'hz-flame-jet-b.png'
CHEEK_CROP = (40,55,286,254)
AXIS_Y = 4.2
MOUTH = 1.3
REACH = 7.0
EYE_YAW = 156
EYE_HEIGHT = 4.6
EYE_DISTANCE = .99
PLAYER_VIEW = (2.8, 4.82, 7.0)


def flame_material():
    """Isolate the painted flame from the approved grey-backed source in memory."""
    image = bpy.data.images.load(str(FLAME_REFERENCE), check_existing=True)
    w, h = image.size
    full = np.empty(4 * w * h, dtype=np.float32)
    image.pixels.foreach_get(full)
    # Blender rows start at the bottom. The reference plume points right.
    u = np.linspace(.428*w, .994*w, 448).astype(int)
    v = np.linspace(.68*h, .947*h, 144).astype(int)
    sample = full.reshape(h, w, 4)[v[:, None], u].copy()
    red, green, blue = (sample[:, :, i] for i in range(3))
    alpha = np.clip((red - blue - .045) * 5.0, 0, 1)
    # Fade the cut ends inside the mixing plate and at the tip.
    alpha *= np.minimum(1, np.linspace(0, 45, len(u)))
    alpha *= np.minimum(1, np.linspace(16, 0, len(u)))
    sample[:, :, 2] *= .67
    sample[:, :, 3] = alpha
    tex = bpy.data.images.new('approved_jet_crop', len(u), len(v), alpha=True)
    tex.pixels.foreach_set(sample.ravel())
    tex.pack()
    material = kit.mat('incandescent_fuel', 'FFFFFF', .92)
    bsdf = material.node_tree.nodes.get('Principled BSDF')
    node = material.node_tree.nodes.new('ShaderNodeTexImage')
    node.image = tex
    node.extension = 'CLIP'
    for target in ('Base Color', 'Emission Color'):
        material.node_tree.links.new(node.outputs['Color'], bsdf.inputs[target])
    material.node_tree.links.new(node.outputs['Alpha'], bsdf.inputs['Alpha'])
    bsdf.inputs['Emission Strength'].default_value = 1.10
    material.surface_render_method = 'BLENDED'
    return material


def burst():
    """Three curved, intersecting sheets form a tapered volume from any lane."""
    flame = Surface()
    uv = []
    for layer in range(3):
        phase = math.pi * layer / 3
        previous = None
        for j in range(17):
            t = j / 16
            width = .55 + .42 * math.sin(t*1.9)
            if t > .72:
                width *= 1 - .65 * ((t-.72)/.28)
            row = []
            for k in range(5):
                v = k / 4
                a = phase + .19 * math.sin(7*t + phase)
                lateral = (2*v - 1) * width
                lift = .095 * math.sin(13*t + phase) * t
                row.append((t*REACH, lateral*math.cos(a) + lift, lateral*math.sin(a)))
                uv.append((t, v))
            row = flame.ring(row)
            if previous:
                for k in range(4):
                    flame.faces.append((previous[k], row[k], row[k+1], previous[k+1]))
                    flame.slots.append(0)
            previous = row
    o = flame.object('fx_flame', [flame_material()], (MOUTH, AXIS_Y, 0))
    layer = o.data.uv_layers.new(name='plume')
    for loop in o.data.loops:
        layer.data[loop.index].uv = uv[loop.vertex_index]


def pedestal(m):
    steel, dark, yellow = m['cast_steel'], m['graphite'], m['safety_yellow']
    # Low sill, deep striped impact bumper and machined upper lip.
    block('ground_sill', (3.95,.14,2.90), (-.43,.07,0), dark,.065)
    block('impact_skirt', (3.85,.40,2.78), (-.43,.32,0), steel,.075)
    block('upper_lip', (3.73,.13,2.70), (-.43,.54,0), dark,.055)
    for side in (-1,1):
        stripe_panel('hazard_skirt',(-.43,.32,side*1.393),3.00,.29,m,.48,flush=True)
        # Rotate the same clipped paint field around the ends of the sill.
        end_x = -.43 + side*1.926
        start = len(kit.parts)
        stripe_panel('hazard_skirt_end',(0,0,.01),1.85,.29,m,.48,flush=True)
        for obj in kit.parts[start:]:
            obj.rotation_euler.z = side*math.pi/2
            obj.location = kit.g(end_x+side*.01,.32,0)
    for x in (-2.17,1.30):
        for sign in (-1,1):
            kit.box('bumper_shoe',(.32,.33,.26),(x,.25,sign*1.353),steel,.048)
            kit.cyl('shoe_bolt',.065,.04,(x,.28,sign*1.486),m['edge_steel'],axis='z',verts=6,bevel=0)

    # A flared cast foot gives the roof-height machine a solid load path.
    foot = [(-1.91,.59),(.48,.59),(.29,1.32),(-.10,2.00),(-1.62,2.00)]
    plate('tower_foot',foot,1.63,0,steel,.075)
    tower = [(-1.62,1.91),(-.09,1.91),(-.05,3.55),(-1.42,3.55),(-1.70,2.55)]
    plate('upper_tower',tower,1.50,0,dark,.065)
    side_cover = [(-1.60,2.02),(-.21,2.02),(-.16,3.44),(-1.31,3.44),(-1.56,3.12),(-1.65,2.58)]
    for sign in (-1,1):
        kit.prism('tower_cover',side_cover,.10,(0,0,sign*.765),yellow,axis='z',bevel=.045)
    # Splayed webs tie the wide foot into the head. Their raised faces catch
    # the light even when the traffic approaches the shadowed back of the jet.
    web = [(-2.10,.59),(-1.85,.59),(-1.40,2.09),(-1.34,3.29),
           (-1.54,3.29),(-1.69,2.09)]
    access = [(-1.33,2.21),(-1.18,2.09),(-.40,2.09),(-.27,2.22),
              (-.27,2.56),(-.38,2.66),(-1.33,2.66)]
    for sign in (-1,1):
        web_z = sign*.79
        kit.prism('support_web',web,.21,(0,0,web_z),steel,axis='z',bevel=.026)
        for section in ([web[i] for i in (0,1,2,5)],[web[i] for i in (5,2,3,4)]):
            kit.hull_prism('support_web',section,.21,web_z,axis='z')
        kit.box('anchor_shoe',(.46,.16,.36),(-1.96,.67,sign*.79),dark,.03)
        kit.prism('inspection_recess',access,.037,(0,0,sign*.823),m['recess'],axis='z',bevel=.014)
        for j in range(4):
            kit.box('baffle',(.68,.058,.058),(-.81,2.19+j*.117,sign*.849),
                    steel,.01,rot=(sign*-.23,0,0))
        for x,y in [(-1.27,3.17),(-.32,3.17)]:
            kit.cyl('door_pin',.048,.035,(x,y,sign*.83),m['edge_steel'],axis='z',verts=6,bevel=0)
    # Two outboard anchor castings fan away from the centreline. The central
    # recess and caps give the rear elevation depth below the service door.
    for sign in (-1,1):
        outline = [(sign*z,y) for z,y in ((.52,.60),(1.17,.60),(1.09,.94),(.77,1.84),(.59,1.94))]
        centre = -1.68
        kit.prism('heel_brace',outline,.44,(centre,0,0),steel,axis='x',bevel=.05)
        kit.hull_prism('heel_brace',outline,.44,centre,axis='x')
        kit.box('heel_cap',(.53,.12,.43),(centre,.66,sign*.99),dark,.035)
    # One bolted and sloped lower shield between the dark heel castings.
    scuff_guard = [(-1.95,.67),(-1.82,1.38),(-1.75,1.67),(-1.69,1.64),(-1.85,.66)]
    plate('lower_rear_shield',scuff_guard,.76,0,yellow,.028)
    for h,x in [(.90,-1.915),(1.07,-1.88)]:
        kit.box('heel_rub_strip',(.044,.047,.73),(x,h,0),dark,.006,rot=(0,0,-.20))
    # The approaching runner sees the non-firing end first.
    rear_door = [(-.55,2.08),(.55,2.08),(.64,2.18),(.64,2.55),(.46,2.72),(-.46,2.72),(-.64,2.55),(-.64,2.18)]
    kit.prism('tower_rear_door',rear_door,.12,(-1.65,0,0),yellow,axis='x',bevel=.035)
    for sign in (-1,1):
        # External bolts at the two service-door hinges.
        kit.cyl('hinge_boss',.070,.046,(-1.721,2.43,sign*.48),steel,verts=8,bevel=0)
    for j in range(3):
        kit.box('door_relief',(.031,.055,.46),(-1.713,2.22+j*.122,0),dark,.009)


def fuel_system(m):
    steel, dark, yellow = m['cast_steel'], m['graphite'], m['safety_yellow']
    y = .96
    for sign in (-1,1):
        z = sign*.98
        # The accumulator, unions and the narrower feed line share one axis.
        for name,x,r,length,mat in [('accumulator',-.67,.268,1.26,yellow),
                                    ('feed_line',.41,.135,.94,steel)]:
            kit.cyl(name,r,length,(x,y,z),mat,verts=20,bevel=.06)
            axial_hull(name,(x,y,z),r,length)
        for x,r in [(-1.26,.28),(-.92,.28),(-.17,.28),(.02,.18),(.76,.18)]:
            kit.cyl('pipe_band',r,.086,(x,y,z),dark,verts=12,bevel=0)
        block('elbow',(.32,.47,.32),(.91,.825,z),steel,.085)
        for x in (-.45,.42):
            with kit.looks_only():
                rod('valve_stem',(x,y,z),(x,1.44,z),.046,steel)
                kit.cyl('valve_packing',.095,.11,(x,1.24,z),dark,axis='y',verts=8,bevel=0)
                band('valve_wheel',(x,1.44,z),'y',[(-.027,.19,0,0),(.027,.19,0,0),
                     (.03,.143,0,0),(-.027,.143,0,0),(-.027,.19,0,0)],[yellow],20)
                for i in range(3):
                    a = math.tau*i/3
                    rod('spoke',(x,1.44,z),(x+.16*math.cos(a),1.44,z+.16*math.sin(a)),.017,yellow,6)
        # Exposed pressure risers run from the accumulator to the burner.
        # The union nuts and rigid pipes project only slightly beyond the casting.
        riser_x = -1.37
        pipe_z = sign*.88
        with kit.looks_only():
            rod('pressure_riser',(riser_x,1.16,pipe_z),(riser_x,3.43,pipe_z),.073,m['edge_steel'],12)
            for h in (1.26,1.84,2.81,3.27):
                kit.cyl('riser_fitting',.105,.088,(riser_x,h,pipe_z),yellow,axis='y',verts=8,bevel=0)
    hatch = [(-.52,2.13),(.52,2.13),(.60,2.23),(.60,2.94),(.46,3.08),(-.46,3.08),(-.60,2.94),(-.60,2.23)]
    kit.prism('feed_access',hatch,.084,(-.061,0,0),m['safety_yellow'],axis='x',bevel=.038)
    # Cross-feed between the two bank outlets on the road-facing end.
    kit.cyl('cross_feed',.125,1.96,(.91,y,0),yellow,axis='z',verts=16,bevel=.02)
    axial_hull('cross_feed',(.91,y,0),.125,1.96,axis='z')


def enamel_inlay():
    """Pack just the painted cheek of the approved drawing for the inset faces."""
    image = bpy.data.images.load(str(FLAME_REFERENCE), check_existing=True)
    w,h = image.size
    # Pixel coordinates below are measured from the top of the reference crop.
    left,top,width,height = CHEEK_CROP
    pixels = np.empty(4*w*h,dtype=np.float32)
    image.pixels.foreach_get(pixels)
    patch = pixels.reshape(h,w,4)[h-top-height:h-top,left:left+width].copy()
    texture = bpy.data.images.new('burner_cheek_enamel',width,height)
    texture.pixels.foreach_set(patch.ravel())
    texture.pack()
    material = kit.mat('burner_cheek_inlay','FFC329',.48,.12)
    node = material.node_tree.nodes.new('ShaderNodeTexImage')
    node.image = texture
    material.node_tree.links.new(node.outputs['Color'],material.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    return material


def power_head(m):
    steel,dark,yellow = m['cast_steel'],m['graphite'],m['safety_yellow']
    casting = [(-1.94,3.53),(-1.78,4.65),(-1.47,5.04),(-.24,5.04),
               (.18,4.69),(.18,3.75),(-.32,3.40),(-.68,3.21),(-1.67,3.21)]
    plate('burner_casting',casting,1.78,0,dark,.07)
    lid = [(-1.78,4.61),(-1.43,5.07),(-.26,5.07),(.09,4.77),(-.01,4.65)]
    plate('crown_armour',lid,1.80,0,yellow,.045)
    # Trace the approved removable cover. A common planar projection on
    # every face keeps the wear marks continuous across the bevel modifier.
    samples = [(30,238),(60,138),(166,94),(256,97),(270,108),
               (255,144),(149,199),(137,239),(44,239)]
    sx,sy = .00712,.00815
    x0,y0 = -2.06,5.43
    cheek = [(x0+col*sx,y0-row*sy) for col,row in samples]
    inlay = enamel_inlay()
    _, _, width, height = CHEEK_CROP
    for sign in (-1,1):
        armor = kit.prism('head_armour',cheek,.125,(0,0,sign*.91),yellow,axis='z',bevel=.035)
        armor.data.materials.append(inlay)
        uv = armor.data.uv_layers.new(name='UVMap')
        for face in armor.data.polygons:
            if -face.normal.y*sign > .99:
                face.material_index = 1
        for loop in armor.data.loops:
            vertex = armor.data.vertices[loop.vertex_index].co
            uv.data[loop.index].uv = ((vertex.x-x0)/(sx*width),1-(y0-vertex.z)/(sy*height))
        eye = (-.22,4.64,sign*.94)
        kit.cyl('eye_socket',.148,.17,eye,steel,axis='z',verts=12,bevel=.014)
        axial_hull('eye_socket',eye,.148,.17,axis='z')
        name = 'light_sensor' if sign == -1 else 'light_sensor_traffic'
        kit.cyl(name,.098,.040,(-.22,4.64,sign*1.035),m['sensor_glass'],axis='z',verts=20,bevel=.01)
    # An inset yellow brow ends at the collar above the sensor on both flanks.
    for sign in (-1,1):
        kit.box('panel_scarf',(.69,.035,.023),(-.95,4.655,sign*.961),m['edge_steel'],0)
    # End armour follows the inclined back face, with the crown wrapping over it.
    rear = [(-1.95,3.53),(-1.79,4.70),(-1.68,4.68),(-1.85,3.51)]
    plate('cast_end_cover',rear,1.56,0,yellow,.038)
    # The rear cover shares the tilt of the casting. Raised louvres protect
    # a black inlet, flanked by two broad stripes of the yellow cover.
    kit.box('end_inlet',(.047,.56,.94),(-1.90,4.16,0),m['recess'],.026,rot=(0,0,-.14))
    for j in range(4):
        h=3.97+j*.12
        kit.box('end_louvre',(.075,.047,.81),(-1.94+(h-3.97)*.14,h,0),steel,.009,rot=(0,0,-.19))
    for x,r,length,mat in [(.13,.78,.21,steel),(.28,.67,.16,dark),(.445,.61,.18,steel)]:
        kit.cyl('burner_collar',r,length,(x,AXIS_Y,0),mat,verts=24,bevel=.028)
        axial_hull('collar',(x,AXIS_Y,0),r,length)


def beacon(m):
    block('beacon_mount',(1.37,.12,1.02),(-.93,5.07,0),m['graphite'],.05)
    # Two lens banks share one switchable mesh. A lacquered lower lip and
    # the brighter main facets stay red from both the traffic end and flanks.
    red = kit.mat('alarm_red','F51B10',.30,.04,3.0)
    bright = kit.mat('alarm_reflector','FF2111',.26,.02,3.4)
    rim = kit.mat('red_lens_edge','B6160F',.31,.08,1.2)
    panes = Surface()
    center_x, bottom = -.93, 5.12
    for sign in (-1,1):
        rows = []
        for y,length,depth in [(0,.65,.47),(.035,.64,.47),(.13,.60,.448),(.245,.55,.416),(.282,.53,.40)]:
            inset = .051
            profile = [(-length+inset,.012),(length-inset,.012),(length,.057),
                       (length,depth-inset),(length-inset,depth),(-length+inset,depth),
                       (-length,depth-inset),(-length,.057)]
            cross = [(x,y,sign*z) for x,z in profile]
            rows.append(panes.ring(cross[::-1] if sign > 0 else cross))
        for index,(lo,hi) in enumerate(zip(rows,rows[1:])):
            panes.connect(lo,hi,[2,0,1,0][index])
        panes.faces.extend([rows[0][::-1],rows[-1]])
        panes.slots.extend([2,2])
    panes.object('light_warning',[red,bright,rim],(center_x,bottom,0))
    silhouette = [(center_x-.65,bottom),(center_x+.65,bottom),
                  (center_x+.53,bottom+.282),(center_x-.53,bottom+.282)]
    kit.hull_prism('light_warning',silhouette,.88,0,axis='z')
    block('beacon_cap',(1.08,.052,.84),(-.93,5.41,0),m['graphite'],.025)
    for sign in (-1,1):
        kit.box('lens_divider',(.04,.269,.037),(-.93,5.26,sign*.447),
                m['graphite'],.005,rot=(-sign*.24,0,0))


def build():
    m = palette()
    steel, yellow = m['cast_steel'],m['safety_yellow']
    # Warm hard enamel on the castings. The approved nozzle uses its original paint.
    m['safety_yellow'] = kit.mat('burner_enamel','FFC329',.38,.25)
    pedestal(m)
    fuel_system(m)
    power_head(m)
    beacon(m)
    # Tapered, striped bell around a dark recessed mixing plate.
    sections = [(0,.54,0,2),(.10,.60,0,None),(.6,.85,.22,2),(.73,.87,.22,2),
                (.78,.82,.22,2),(.78,.70,.22,2),(.64,.67,.22,2)]
    band('bell', (.52,AXIS_Y,0),'x',sections,[yellow,m['recess'],steel],32,8)
    for i in range(4):
        x = .52 + (i+.5)*.78/4
        r = min(.84,.54+(x-.52)*.45)
        axial_hull('burner_bell_%d'%i,(x,AXIS_Y,0),r,.78/4 + .065)
    kit.cyl('diffuser',.74,.08,(MOUTH-.10,AXIS_Y,0),m['recess'],verts=32,bevel=.012)
    band('light_bell_rim',(MOUTH,AXIS_Y,0),'x',[(-.028,.832,0,0),(.012,.827,0,0),(.016,.765,0,0)],
         [m['warning_lens']],48)
    for index in range(8):
        a = math.tau*index/8
        kit.cyl('burner_port',.072,.015,(MOUTH-.046,AXIS_Y+.52*math.cos(a),.52*math.sin(a)),
                steel,verts=10,bevel=.003)
    pilot = kit.mat('pilot_blue','159AFF',.2,emit=4)
    kit.lathe('fx_pilot',[(0,.06),(.055,.085),(.4,.012)],(MOUTH,AXIS_Y-.43,0),pilot,axis='x',verts=12)
    burst()
    kit.hull_info(0,(-.27,2.5,0))
    kit.volume('flame_kill','kill',(REACH,.93,.93),(MOUTH+REACH/2,AXIS_Y,0))
