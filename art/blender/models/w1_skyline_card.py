"""Emissive 1,200 m port panorama from the first version's backdrop-skyline.png.
R1 cropped isolated 1/255 alpha noise above the antennae, preserving the source
width, real silhouette and partial opacity of the mast lights.
R2 matched the outer twelve pixel columns in premultiplied alpha and feathered
the cut bottom of the haze after viewing the first sheet.
R3 tightened the eye-level framing to inspect the skyline against the reference.
R4 lowered the emission after the district view showed the distant wharf
competing with the nearer city. The image is embedded at its native width."""

from pathlib import Path
import bpy
import kit
import numpy as np
from w1_skyline import textured_quads

EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = (180, 55, .85)
PLAYER_VIEW = (0, 48, 1500)


def build():
    kit.no_collision("Distant image plane 1.5 km beyond the road.")
    source_path = Path(__file__).resolve().parents[4] / "leap/art/inputs/backdrop-skyline.png"
    material = bpy.data.materials.get("harbour_panorama")
    if not material:
        source = bpy.data.images.load(str(source_path))
        width, height = source.size
        pixels = np.empty((height, width, 4), dtype="float32")
        source.pixels.foreach_get(pixels.ravel())
        # The source has isolated 1/255 alpha noise above the antennae.
        rows = np.where((pixels[:, :, 3] > 1.1 / 255).any(axis=1))[0]
        cropped = pixels[rows[0]:rows[-1] + 1].copy()
        cropped[:, :, 3][cropped[:, :, 3] <= 1.1 / 255] = 0
        # Join adjacent identical cards using only the outer twelve source
        # columns. Work in premultiplied alpha to keep crane rigging clean.
        edge = 12
        premul = cropped.copy()
        premul[:, :, :3] *= premul[:, :, 3:4]
        weight = np.linspace(0, .5, edge, dtype="float32")[None, :, None]
        left, right = premul[:, :edge].copy(), premul[:, -edge:].copy()
        premul[:, -edge:] = right * (1 - weight) + left[:, ::-1] * weight
        premul[:, :edge] = left * (1 - weight[:, ::-1]) + right[:, ::-1] * weight[:, ::-1]
        cropped[:, :, 3] = premul[:, :, 3]
        cropped[:, :, :3] = premul[:, :, :3] / np.maximum(premul[:, :, 3:4], 1e-7)
        cropped[:12, :, 3] *= np.linspace(0, 1, 12)[:, None]
        bpy.data.images.remove(source)
        image = bpy.data.images.new("approved_harbour_panorama", width=width,
                                    height=len(cropped), alpha=True)
        image.pixels.foreach_set(cropped.ravel())
        image.pack()
        material = kit.mat("harbour_panorama", "FFFFFF", 1)
        material.use_backface_culling = True
        material.surface_render_method = "BLENDED"
        nodes = material.node_tree.nodes
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = image
        shader = nodes["Principled BSDF"]
        links = material.node_tree.links
        links.new(tex.outputs["Color"], shader.inputs["Base Color"])
        links.new(tex.outputs["Color"], shader.inputs["Emission Color"])
        links.new(tex.outputs["Alpha"], shader.inputs["Alpha"])
        shader.inputs["Emission Strength"].default_value = .62
        shader.inputs["Specular IOR Level"].default_value = 0
    image = material.node_tree.nodes["Image Texture"].image
    height = 1200 * image.size[1] / image.size[0]
    textured_quads("light_skyline", [(-600, 0, 0), (600, 0, 0), (600, height, 0), (-600, height, 0)],
                   [(0, 0), (1, 0), (1, 1), (0, 1)], material)
