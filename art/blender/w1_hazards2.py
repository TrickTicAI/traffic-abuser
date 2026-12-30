"""Sample the approved enamel and steel as vertex paint, with no texture atlas."""
from pathlib import Path

import bpy
import numpy as np

import kit


def finish_metal(material, reference, crop, strength):
    """Transfer a little surface variation onto the casting's existing vertices."""
    path = Path(__file__).resolve().parents[1] / "inputs" / reference
    source = bpy.data.images.load(str(path))
    w, h = source.size
    raw = np.empty(w*h*4, dtype=np.float32)
    source.pixels.foreach_get(raw)
    left, top, right, bottom = crop
    sample = raw.reshape(h,w,4)[h-bottom:h-top,left:right,:3].mean(axis=2)
    bpy.data.images.remove(source)
    grain = np.clip((sample-np.median(sample))/max(sample.std(),.002), -2.5, 2)
    shader = material.node_tree.nodes["Principled BSDF"]
    colour = np.array(shader.inputs["Base Color"].default_value[:3])
    attr = material.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "paint"
    material.node_tree.links.new(attr.outputs["Color"],shader.inputs["Base Color"])
    for obj in kit.parts:
        if material.name not in obj.data.materials:
            continue
        paint = obj.data.color_attributes.new(name="paint",type="BYTE_COLOR",domain="POINT")
        for vertex in obj.data.vertices:
            position = vertex.co + obj.location
            gy = round((position.z + .31*position.x)*19) % grain.shape[0]
            gx = round((position.y + .67*position.x)*23) % grain.shape[1]
            paint.data[vertex.index].color = (*np.clip(colour*(1+strength*grain[gy,gx]),0,1),1)
