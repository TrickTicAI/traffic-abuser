"""A van-roof approach to the sign bridge, followed by a curving exit lane. Sheet only."""
import math
import sys

import bpy
from mathutils import Matrix

import kit
import w1_lamps as road
from props import mesh

PLAYER_EYE = (0,4.82,14)
PLAYER_LOOK = (0,6.2,-24)
EYE_TARGET = (0,6.6,-18)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 177, 3.65, .087


def road_frame(s):
    """Distance along the centreline. A gentle right bend separates the distant lamps in projection."""
    run = min(72,max(0,s-33))
    yaw = run/138
    tangent = max(0,s-105)
    return (138*(1-math.cos(yaw))+tangent*math.sin(yaw),
            -min(s,33)-138*math.sin(yaw)-tangent*math.cos(yaw), yaw)


def road_point(s, across, height):
    x,z,yaw = road_frame(s)
    return (x+across*math.cos(yaw),height,z+across*math.sin(yaw))


def place(root, s, across, reverse=False):
    """Instance the finished node hierarchy; yaw follows the tangent of the road."""
    x,_,z = road_point(s,across,0)
    yaw = road_frame(s)[2]
    transform = Matrix.Translation(kit.g(x,0,z)) @ Matrix.Rotation(-yaw+math.pi*reverse,4,"Z")
    for source in root.children:
        obj = source.copy()
        bpy.context.collection.objects.link(obj)
        obj.parent = None
        obj.matrix_world = transform @ source.matrix_local


def ribbon(name, material, profile, start=-22, end=208):
    """A continuous swept surface, including through the turn and the exit flare."""
    samples = list(range(start,end,3))+[end]
    points, faces = [], []
    for row,s in enumerate(samples):
        section = profile(s)
        stride = len(section)
        for col,(across,height) in enumerate(section):
            points.append(road_point(s,across,height))
            if row and col:
                i = len(points)-1
                faces.append((i-stride-1,i-stride,i,i-1))
    mesh(name,points,faces,material)


def pool(s,across):
    light = bpy.data.lights.new("review_sodium_pool","AREA")
    light.energy = 960
    light.color = (1.0,.29,.057)
    light.shape = "DISK"
    light.size = 1.3
    obj = bpy.data.objects.new("review_sodium_pool",light)
    bpy.context.collection.objects.link(obj)
    obj.location = kit.g(*road_point(s,across,10.67))


def build():
    for name,builder,locations in (
        ("lamp",road.lamp,[(s,(-1 if i%2==0 else 1)*6.6,i%2==0) for i,s in enumerate(range(0,181,36))]),
        ("gantry",lambda:road.gantry(3),[(17,0,False)]),
        ("cantilever",road.cantilever,[(55,6.6,False)]),
        ("low_beam",road.low_beam,[(88,x,False) for x in (-3.6,0,3.6,7.2)]),
        ("hanger",road.hanger,[(88,-5.38,False),(88,8.98,False)]),
        ("curve_marker",road.chevron,[(32,6.6,False)]),
        ("exit",road.exit_sign,[(41,7.30,False)])):
        builder()
        root = kit.finish(name)
        if name == "gantry":
            road.show_review_states()
        for s,across,reverse in locations:
            # Outer lamps follow the widened shoulder after the exit opens.
            if name == "lamp" and across > 0:
                across += flare(s)
            place(root,s,across,reverse)
            if name == "lamp":
                pool(s,across+(2.61 if reverse else -2.61))
        for obj in list(root.children):
            bpy.data.objects.remove(obj,do_unlink=True)
        bpy.data.objects.remove(root,do_unlink=True)

    asphalt = kit.mat("wet_pavement","323846",.22,.21)
    concrete = kit.mat("barrier_standin","798392",.72)
    white = kit.mat("traffic_white","D8DCD5",.53,0,.12)
    yellow = kit.mat("edge_yellow","FFC742",.47,0,.12)
    strip = kit.mat("barrier_reflector","F78628",.49,.13,.48)
    ribbon("road_standin",asphalt,lambda s: [(-6.6,0),(6.6+flare(s),0)])
    for side in (-1,1):
        def cross(s,profile):
            edge = 6.60+(flare(s) if side>0 else 0)
            return [(side*(edge-inset),h) for inset,h in profile]
        ribbon("barrier_standin",concrete,lambda s: cross(s,[(.60,0),(.58,.19),(.27,.79),(.27,1.10),(0,1.10),(0,-.20)]))
        ribbon("reflective_edge",strip,lambda s: cross(s,[(.274,.82),(.274,.92)]))
        ribbon("edge_line",yellow,lambda s: cross(s,[(.89,.007),(1.0,.007)]))
        for s in range(-21,204,9):
            ribbon("lane_dash",white,lambda d: [(side*1.8-.06,.01),(side*1.8+.06,.01)],s,s+3)
    for s in range(77,204,9):
        ribbon("exit_dash",white,lambda d: [(5.34,.01),(5.46,.01)],s,s+3)
    for across in (-7.7,11.3):
        x,y,z = road_point(88,across,3.79)
        kit.box("frame_jamb",(.42,7.58,.52),(x,y,z),road.casting(),.03)
    x,y,z = road_point(88,1.80,7.39)
    kit.box("frame_header",(19.42,.38,.49),(x,y,z),road.casting(),.02,rot=(0,-road_frame(88)[2],0))
    kit.box("van_standin",(2.5,3.2,5.1),(0,1.60,11.67),kit.mat("van_roof","818FA3",.34,.43),.065)
    kit.hull["shapes"].clear()
    kit.hull["tops"].clear()
    kit.no_collision("Layout sheet with road and van stand-ins")


def flare(s):
    return 3.60*min(1,max(0,(s-55)/22))


def review_context():
    if "--night" not in sys.argv:
        return
    # A blue-hour horizon behind the review road gives the unlit steel a silhouette.
    # It is added after measurement to keep the road framing and scale intact.
    heights = [-350,-18,3,14,45,350]
    colors = ["171C30","302637","322738","252137","141C32","090E1F"]
    points = [(x,y,-250) for y in heights for x in (-420,420)]
    sky = kit.mat("review_sky","FFFFFF",1)
    obj = mesh("review_horizon",points,[(i,i+1,i+3,i+2) for i in range(0,len(points)-2,2)],sky)
    for face in obj.data.polygons:
        if face.normal.y>0:
            face.flip()
    color = obj.data.color_attributes.new(name="twilight",type="FLOAT_COLOR",domain="POINT")
    for i,entry in enumerate(color.data):
        rgb = tuple((int(colors[i//2][j:j+2],16)/255)**2.2 for j in (0,2,4))
        entry.color = (*rgb,1)
    nodes = sky.node_tree.nodes
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "twilight"
    emission = nodes.new("ShaderNodeEmission")
    sky.node_tree.links.new(attr.outputs["Color"],emission.inputs["Color"])
    # Orthographic cameras behind the bend must see through the back of the sky.
    mix = nodes.new("ShaderNodeMixShader")
    sky.node_tree.links.new(nodes.new("ShaderNodeNewGeometry").outputs["Backfacing"],mix.inputs[0])
    sky.node_tree.links.new(emission.outputs[0],mix.inputs[1])
    sky.node_tree.links.new(nodes.new("ShaderNodeBsdfTransparent").outputs[0],mix.inputs[2])
    sky.node_tree.links.new(mix.outputs[0],nodes["Material Output"].inputs["Surface"])
    moon = bpy.data.lights.new("review_port_moon","SUN")
    moon.energy = .60
    moon.color = (.48,.62,1)
    moon.angle = math.radians(12)
    lamp = bpy.data.objects.new("review_port_moon",moon)
    bpy.context.collection.objects.link(lamp)
    lamp.rotation_euler = (.74,-.51,-.72)
