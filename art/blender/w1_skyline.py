"""Night Shift's window atlases, district masonry and distant harbour fittings."""

import math
import random

import bpy
import numpy as np

import kit
from props import mesh


def wall():
    return kit.mat("midnight_curtain_wall", "273241", .48, .24)


def concrete():
    return kit.mat("blue_slate_precast", "475160", .82)


def steel():
    return kit.mat("weathered_zinc", "5B6269", .58, .38)


def charcoal():
    return kit.mat("plant_graphite", "292D36", .73, .18)


def cyan():
    return kit.mat("crown_turquoise", "34DFEE", .35, emit=1.6)


def beacon(label, x, base, z, height=2.1, radius=.31):
    kit.cyl("lightning_rod", .17, height, (x, base + height / 2, z), steel(), "y", 8, 0)
    kit.cyl("beacon_collar", radius + .06, .26, (x, base + height - .12, z), charcoal(), "y", 10, 0)
    kit.cyl("light_beacon_" + label, radius, .58, (x, base + height + .28, z),
            kit.mat("ruby_obstruction_glass", "FF2937", .28, emit=3), "y", 10, .07)


def window_material(kind):
    """32 bays by 32 floors. One cell covers about 2.4 m wide by 3.2 m tall."""
    name = "occupied_" + kind
    if material := bpy.data.materials.get(name):
        return material
    seed, warm_share = {"office": (148, .46), "flats": (41, .77), "terraces": (97, .55),
                        "quayside": (512, .89), "wheelhouse": (98, .62)}[kind]
    rng = random.Random(seed)
    dark = [(27, 36, 48), (31, 43, 55), (36, 47, 60), (35, 49, 61)]
    warm = [(236, 186, 103), (255, 214, 146), (204, 140, 74), (251, 226, 185)]
    cool = [(151, 198, 214), (174, 204, 210), (113, 152, 176), (214, 224, 210)]
    atlas = np.zeros((256, 256, 4), dtype=np.uint8)
    atlas[:, :, :3] = (25, 32, 43)
    atlas[:, :, 3] = 255
    for row in range(32):
        y = row * 8
        floor = rng.choices([.01, .23, .46, .79], [2, 4, 5, 2])[0]
        if kind == "terraces" and row % 9 == 3:
            floor = .94
        if kind == "quayside" and row % 5 == 1:
            floor = .80
        if kind == "wheelhouse":
            floor = .85
        atlas[y:y + 1, :, :3] = (41, 51, 63)
        for col in range(32):
            x = col * 8
            if col % 3 == 0:
                tone = warm if rng.random() < warm_share else cool
            rgb = rng.choice(tone if rng.random() < floor else dark)
            if kind == "wheelhouse":
                atlas[y + 1:y + 7, x:x + 7, :3] = rgb
            else:
                atlas[y + 2:y + 6, x + 1:x + 7, :3] = rgb
            atlas[y + 5, x + 1:x + 7, :3] = np.multiply(rgb, .73).astype('uint8')
    image = bpy.data.images.new(name + "_grid", width=256, height=256, alpha=False)
    image.pixels.foreach_set((atlas.astype('float32') / 255).ravel())
    image.pack()
    material = kit.mat(name, "FFFFFF", .65)
    material.use_backface_culling = True
    nodes = material.node_tree.nodes
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = image
    shader = nodes["Principled BSDF"]
    links = material.node_tree.links
    links.new(tex.outputs["Color"], shader.inputs["Base Color"])
    links.new(tex.outputs["Color"], shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = 2.6 if kind == "wheelhouse" else .98
    return material


def footprint(x, z, width, depth, corner):
    a, b, c = width / 2, depth / 2, corner
    return [(x + u, z + v) for u, v in ((-a + c, b), (a - c, b), (a, b - c), (a, -b + c),
                                        (a - c, -b), (-a + c, -b), (-a, -b + c), (-a, b - c))]


def course(name, x, z, width, depth, corner, bottom, top, material):
    outline = footprint(x, z, width, depth, corner)
    pts = [(u, y, v) for y in (bottom, top) for u, v in outline]
    n = len(outline)
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return mesh(name, pts, faces + [tuple(reversed(range(n))), tuple(range(n, 2 * n))], material)


class Facades:
    """One outward-wound, switchable window shell for every tier and wing."""

    def __init__(self, kind):
        self.material = window_material(kind)
        self.vertices = []
        self.uvs = []

    def storeys(self, x, z, width, depth, corner, bottom, top, *, offset=0, body=None):
        course("structure", x, z, width, depth, corner, bottom, top, body or wall())
        outline = footprint(x, z, width, depth, corner)
        for i, (a, b) in enumerate(outline):
            c, d = outline[(i + 1) % len(outline)]
            length = math.hypot(c - a, d - b)
            if length < 2.25:
                continue
            nx, nz = -(d - b) / length, (c - a) / length
            # Leave solid corner piers. Offset glass enough to avoid z-fighting at 300 m.
            dx, dz = (c - a) / length * .26, (d - b) / length * .26
            left = (a + dx + nx * .055, b + dz + nz * .055)
            right = (c - dx + nx * .055, d - dz + nz * .055)
            lo, hi = bottom + .12, top - .12
            self.vertices.extend([(left[0], lo, left[1]), (right[0], lo, right[1]),
                                  (right[0], hi, right[1]), (left[0], hi, left[1])])
            u = (i * 7 + offset) / 32
            v = (i * 3 + offset) / 32
            du = max(1, round((length - .52) / 2.4)) / 32
            dv = max(1, round((hi - lo) / 3.2)) / 32
            self.uvs.extend([(u, v), (u + du, v), (u + du, v + dv), (u, v + dv)])

    def finish(self):
        return textured_quads("light_windows", self.vertices, self.uvs, self.material)


def textured_quads(name, verts, uvs, material):
    data = bpy.data.meshes.new(name)
    data.from_pydata([kit.g(*v) for v in verts], [], [tuple(range(i, i + 4))
                     for i in range(0, len(verts), 4)])
    layer = data.uv_layers.new(name="UVMap")
    for loop in data.loops:
        layer.data[loop.index].uv = uvs[loop.vertex_index]
    return kit._obj(name, data, material, 0)


def air_handler(x, base, z, size=1):
    k = size
    kit.box("air_handler", (3.8 * k, 1.45 * k, 2.6 * k), (x, base + .725 * k, z), steel(), .11 * k)
    for dx in (-.88, .88):
        kit.cyl("fan_well", .72 * k, .12 * k, (x + dx * k, base + 1.46 * k, z), charcoal(), "y", 12, 0)


def tube(name, points, radius, material, sides=6):
    """Continuous pipe or guard rail through stations given in the Godot frame."""
    from mathutils import Vector
    pts = list(map(Vector, points))
    coords = []
    for i, p in enumerate(pts):
        axis = (pts[min(i + 1, len(pts) - 1)] - pts[max(0, i - 1)]).normalized()
        ref = Vector((0, 1, 0)) if abs(axis.y) < .93 else Vector((0, 0, 1))
        u = axis.cross(ref).normalized()
        v = axis.cross(u)
        coords.extend([p + radius * (u * math.cos(j * math.tau / sides) + v * math.sin(j * math.tau / sides))
                       for j in range(sides)])
    faces = [(i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j)
             for i in range(len(pts) - 1) for j in range(sides)]
    faces.extend([tuple(reversed(range(sides))), tuple(range(len(coords) - sides, len(coords)))])
    return mesh(name, coords, faces, material)


def halo(name, center, diameter, tint):
    """Two feathered discs. Crossing planes keep a halo visible as the road bends."""
    from props import optical_material
    material = optical_material("halo_" + tint, tint, 1, 2.3)
    nodes = material.node_tree.nodes
    if not nodes.get("halo_opacity"):
        attr = nodes.new("ShaderNodeVertexColor")
        attr.name = "halo_opacity"
        attr.layer_name = "optics"
        shader = nodes["Principled BSDF"]
        shader.inputs["Specular IOR Level"].default_value = 0
        material.node_tree.links.new(attr.outputs["Color"], shader.inputs["Base Color"])
        material.node_tree.links.new(attr.outputs["Alpha"], shader.inputs["Alpha"])
    rgb = nodes["Principled BSDF"].inputs["Emission Color"].default_value[:3]
    vertices, faces, weights = [], [], []
    x, y, z = center
    for angle in (0, math.pi / 2):
        base = len(vertices)
        vertices.append(center)
        weights.append(.71)
        for scale, opacity in ((.29, .26), (1, 0)):
            for step in range(8):
                a = step * math.tau / 8
                h = math.cos(a) * diameter * scale / 2
                vertices.append((x+h*math.cos(angle), y+diameter*scale*math.sin(a)/2, z+h*math.sin(angle)))
                weights.append(opacity)
        for j in range(8):
            k = (j+1) % 8
            faces.extend([(base, base+1+j, base+1+k), (base+1+j, base+9+j, base+9+k, base+1+k)])
    data = bpy.data.meshes.new(name)
    data.from_pydata([kit.g(*p) for p in vertices], [], faces)
    colors = data.color_attributes.new(name="optics", type="FLOAT_COLOR", domain="POINT")
    for item, alpha in zip(colors.data, weights, strict=True):
        item.color = (*rgb, alpha)
    return kit._obj(name, data, material, 0)
