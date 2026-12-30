"""Shared edge between two roads in Night Shift.

The viaduct's orange reflector and jointed concrete shoulder stay low enough
to jump across here. The road is on -x. The crown is never a landing.

R1 cast the 12 m sill in the deck's 4 m rhythm and set in a continuous lens.
R2 cut scuppers into the toe and broke the light at the expansion joints.
R3 washed the concrete down towards the drains and returned the bright
amber glass around the upper bevel so it shows from the roof of a van.
R4 shortened the bright tips and warmed them after the night view showed
the pairs turning almost white. The dark intervals stay centred on the joints.
"""
import kit
from w1_deck import JOINTS, amber, gasket, loft

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = -137, 1.9, .98
PLAYER_EYE = (-6.6, 4.82, 18)
PLAYER_LOOK = (-.2, .17, 0)
GAP = .09
TIP = .26


def joint_distance(z):
    return min(abs(z-joint) for joint in JOINTS)


def weather(body):
    # Vary the cast colour at existing rows of vertices. Both ends have the
    # same tint and no lighting change gives away the 12 m repeat.
    tint = body.data.color_attributes.new(name="wash", type="BYTE_COLOR", domain="POINT")
    tree = body.data.materials[0].node_tree
    colour = tree.nodes.new("ShaderNodeVertexColor")
    colour.layer_name = tint.name
    tree.links.new(colour.outputs["Color"], tree.nodes["Principled BSDF"].inputs["Base Color"])
    for vertex, entry in zip(body.data.vertices, tint.data):
        x, neg_z, y = vertex.co
        distance = joint_distance(-neg_z)
        stain = .16 if distance < .04 else .08 if .65 < distance < 1.16 else 0
        tone = .68 + 1.48*y - stain
        if x < -.39:
            tone *= .9
        entry.color_srgb = (.74*tone, .69*tone, .62*tone, 1)


def sill():
    # One uninterrupted cross-section through each end of the tile. Keep
    # the joints inside it, halfway between successive tile boundaries.
    stations = [(-6, 0, 0)]
    for z in JOINTS:
        for drain in (z-.91, z+.91):
            stations.extend([(drain-.27, 0, 0), (drain-.24, 0, .06),
                             (drain+.24, 0, .06), (drain+.27, 0, 0)])
        stations.extend([(z-.055, 0, 0), (z-.021, .018, 0),
                         (z+.021, .018, 0), (z+.055, 0, 0)])
    stations.append((6, 0, 0))
    rings = []
    for z, inset, drain in sorted(stations):
        left, right, top = -.4+inset, -inset, .25-inset
        profile = [(left+drain+.014, 0), (right-.014, 0), (right, .014),
                   (right, top-.032), (right-.032, top),
                   (left+.042, top), (left, top-.03), (left, .093),
                   (left+drain, .076), (left+drain, .014)]
        rings.append([(x, y, z) for x, y in profile])
    body = loft("precast", rings, kit.mat("wet_precast", "AC9F8F", .62))
    weather(body)
    body.data.materials.append(gasket())
    for face in body.data.polygons:
        x, neg_z, y = face.center
        if joint_distance(-neg_z) < .012 or (-.375 < x < -.3 and y < .09):
            face.material_index = 1


def strip():
    kit.box("channel", (.016, .096, 12), (-.399, .17, 0), gasket(), 0)
    stations = [-6, 6]
    for z in JOINTS:
        stations.extend([z-TIP, z-GAP, z+GAP, z+TIP])
    profile = [(-.01, -.028), (-.003, -.035), (.01, -.035),
               (.01, .035), (.002, .035), (-.01, .023)]
    lens = loft("light_strip", [[(x, y, z) for x, y in profile]
                                for z in sorted(stations)], amber())
    lens.location = kit.g(-.41, .17, 0)
    lens.data.materials.append(gasket())
    lens.data.materials.append(kit.mat("kerb_prism", "FF992B", .25, .12, 2.25))
    for face in lens.data.polygons:
        distance = joint_distance(-face.center.y)
        if distance < GAP:
            face.material_index = 1
        elif distance < TIP:
            face.material_index = 2


def build():
    kit.hull_box("kerb", (.4, .25, 12), (-.2, .125, 0))
    sill()
    strip()
