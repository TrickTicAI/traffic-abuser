"""Dry Run, 60 m before Dispatch's gap warning, from a 3.2 m van roof.

Uses the exported GLBs, including the UV canvas and the lane-state meshes.
The review road narrows to two lanes and bends past the cantilever.
"""
import math
import tempfile
from pathlib import Path

import blf
import bpy
import imbuf
from mathutils import Matrix

import kit
from props import mesh
import w2_signal as signal

MODELS = Path(__file__).resolve().parents[3] / "assets" / "models"
PLAYER_EYE, PLAYER_LOOK = (0,4.82,0),(0,7.4,-60)
EYE_TARGET = (0,13,-60)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 158,6.8,.146


def frame(s):
    angle = max(s-62,0)/115
    if s<=62:
        return 0,-s,0
    return 115*(1-math.cos(angle)),-62-115*math.sin(angle),angle


def point(s,u,y):
    x,z,a = frame(s)
    return (x+u*math.cos(a),y,z+u*math.sin(a))


def half_width(s):
    return 6.6-1.8*min(1,max(0,(s-64)/29))


def ribbon(name,start,end,band,height,material):
    count = max(1,math.ceil((end-start)/2))
    stations = [start + (end-start)*i/count for i in range(count+1)]
    pts = [point(s,u,height) for s in stations for u in band(s)]
    faces = [(i,i+1,i+3,i+2) for i in range(0,len(pts)-2,2)]
    return mesh(name,pts,faces,material)


def preview_message(canvas):
    """Bind a sample of 2-1's advisory onto the imported UVs for this sheet alone."""
    buf = imbuf.new((720,140))
    blf.size(0,70)
    blf.color(0,1,.65,.12,1)
    with blf.bind_imbuf(0,buf):
        for line,y in (("GAP 30 M",78),("MIN SPEED 24",9)):
            width,_ = blf.dimensions(0,line)
            blf.position(0,(720-width)/2,y,0)
            blf.draw_buffer(0,line)
    with tempfile.TemporaryDirectory() as tmp:
        path = str(Path(tmp)/"sample_message.png")
        imbuf.write(buf,filepath=path)
        sample = bpy.data.images.load(path)
        sample.pack()
    mat = kit.mat("review_message","24180E",.77)
    nodes = mat.node_tree.nodes
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = sample
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Emission Color"].default_value = (1,.43,.045,1)
    mat.node_tree.links.new(tex.outputs["Alpha"],bsdf.inputs["Emission Strength"])
    canvas.data.materials[0] = mat


def place(name,s,u,offset=0,yaw=0,closed=0):
    """Locate using a feature's offset from its authored origin (e.g. the blank's centre)."""
    bpy.ops.import_scene.gltf(filepath=str(MODELS/("w2_"+name+".glb")))
    objs = list(bpy.context.selected_objects)
    turn = -frame(s)[2]+math.radians(yaw)
    xf = (Matrix.Translation(kit.g(*point(s,u,0))) @ Matrix.Rotation(turn,4,"Z")
          @ Matrix.Translation(kit.g(-offset,0,0)))
    for obj in objs:
        if not obj.parent:
            obj.matrix_world = xf @ obj.matrix_world
        base = obj.name.split(".")[0]
        if name=="board_3" and base=="light_board":
            preview_message(obj)
        if base.startswith(("light_arrow_","light_cross_")):
            lane = int(base.rsplit("_",1)[1])
            obj.hide_render = (lane==closed) if "arrow" in base else (lane!=closed)


def build():
    kit.no_collision("Review layout of separately exported assets and scale witnesses.")
    road = kit.mat("pale_road_witness","928C86",.9)
    sand = kit.mat("sand",(.80,.52,.30),1)
    ribbon("road",-6,143,lambda s:(-half_width(s),half_width(s)),0,road)
    for side in (-1,1):
        ribbon("verge",-6,143,lambda s:tuple(side*(half_width(s)+d) for d in (0,5.3)),
               -.025,sand)
        ribbon("edge_line",-6,143,lambda s:tuple(side*(half_width(s)-d) for d in (.24,.38)),
               .008,signal.faded())
    for s in range(-4,141,12):
        lines = (-1.8,1.8) if s<66 else (0,)
        for x in lines:
            ribbon("lane_line",s,s+4,lambda _: (x-.08,x+.08),.009,signal.faded())
    place("board_3",60,0,closed=2)
    place("board_2",98,0)
    place("board_side",127,half_width(127))
    # Turn the left blank about its own panel centre to face the arriving van.
    place("sign_blank_a",19,-9.10,offset=2.50,yaw=24)
    place("sign_blank_b",29,8.25,offset=1.65)
    place("sign_chevron",17,7.92,offset=1.32)
    for x,s in ((0,1.0),(-3.6,32)):
        kit.box("scale_van",(2.5,3.2,5.1),(x,1.6,-s),signal.faded(),.045)
        kit.box("roof_front",(2.5,.055,.10),(x,3.17,-s-2.49),signal.rust(),.008)
    bpy.context.view_layer.update()
