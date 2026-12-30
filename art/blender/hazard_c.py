"""Foundry metalwork shared by the burner, magnet crane and pursuit drone."""
import math

import bpy

import kit


def palette():
    return {key: kit.mat(key, color, rough, metal, emit) for key, color, rough, metal, emit in (
        ('graphite', '343941', .46, .46, 0), ('cast_steel', '535C66', .38, .60, 0),
        ('edge_steel', '89929B', .32, .72, 0), ('recess', '1C2027', .60, .25, 0),
        ('safety_yellow', 'EDA914', .44, .22, 0), ('warning_lens', 'FF3D0B', .30, .12, 2.8),
        ('sensor_glass', '06D6FF', .22, .13, 3.4))}


def block(name, size, center, material, bevel=.035):
    kit.hull_box(name, size, center)
    return kit.box(name, size, center, material, bevel)


def plate(name, outline, depth, z, material, bevel=.035):
    kit.hull_prism(name, outline, depth, z, axis='z')
    return kit.prism(name, outline, depth, (0, 0, z), material, axis='z', bevel=bevel)


def axial_hull(name, center, radius, depth, axis='x', sides=16):
    x, y, z = center
    lateral, along = (z, x) if axis == 'x' else (x, z)
    outline = [(lateral + radius * math.cos(math.tau * i / sides),
                y + radius * math.sin(math.tau * i / sides)) for i in range(sides)]
    kit.hull_prism(name, outline, depth, along, axis)


def rod(name, a, b, radius, material, sides=10):
    start, end = kit.g(*a), kit.g(*b)
    o = kit.cyl(name, radius, (end - start).length, (0, 0, 0), material,
                axis='y', verts=sides, bevel=0)
    o.location = (start + end) * .5
    o.rotation_euler = (end - start).to_track_quat('Z', 'Y').to_euler()
    return o


class Surface:
    """Rings of vertices can share one node, including its local scaling pivot."""
    def __init__(self):
        self.vertices, self.faces, self.slots = [], [], []

    def ring(self, points):
        offset = len(self.vertices)
        self.vertices.extend(kit.g(*p) for p in points)
        return list(range(offset, len(self.vertices)))

    def connect(self, a, b, slot=0):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            self.faces.append((a[i], a[j], b[j], b[i]))
            self.slots.append(slot(i) if callable(slot) else slot)

    def object(self, name, materials, center, smooth=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        obj = kit._obj(name, mesh, materials[0], 0)
        for m in materials[1:]:
            mesh.materials.append(m)
        for face, index in zip(mesh.polygons, self.slots):
            face.material_index = index
            face.use_smooth = smooth
        obj.location = kit.g(*center)
        return obj


def band(name, center, axis, profile, materials, faces=32, stripes=0):
    """Turn a section around an axis. A twist between rows rakes the paint."""
    surface = Surface()
    rings = []
    for along, radius, twist, _slot in profile:
        points = []
        for i in range(faces):
            a = math.tau * i / faces + twist
            c, s = math.cos(a) * radius, math.sin(a) * radius
            points.append({'x': (along, c, s), 'y': (c, along, -s), 'z': (c, s, along)}[axis])
        rings.append(surface.ring(points))
    for i, (a, b) in enumerate(zip(rings, rings[1:])):
        slot = profile[i][3]
        surface.connect(a, b, (lambda j: j // (faces // (2 * stripes)) % 2) if slot is None else slot)
    return surface.object(name, materials, center)


def stripe_panel(name, center, length, height, materials, pitch=.42, flush=False):
    """A clipped diagonal paint panel in the x/y plane, on both faces when repeated."""
    x, y, z = center
    kit.box(name, (length, height, .028), center, materials['recess'], .008)
    # Clip each slanted stripe to the two panel ends.
    left, right = -length / 2, length / 2
    start = left - pitch
    while start < right:
        lean = min(height * .8, pitch * .8)
        poly = [(start, -height/2), (start + pitch*.52, -height/2),
                (start + pitch*.52 + lean, height/2), (start + lean, height/2)]
        for edge, sign in ((left, 1), (right, -1)):
            clipped = []
            for p, q in zip(poly, poly[1:] + poly[:1]):
                inside = (p[0] - edge) * sign >= 0
                if inside:
                    clipped.append(p)
                if inside != ((q[0] - edge) * sign >= 0):
                    k = (edge - p[0]) / (q[0] - p[0])
                    clipped.append((edge, p[1] + k * (q[1] - p[1])))
            poly = clipped
        if len(poly) >= 3 and max(t[0] for t in poly) - min(t[0] for t in poly) > .001:
            if flush:
                surface = Surface()
                front = math.copysign(.016, z)
                indices = surface.ring([(px, py, front) for px, py in poly])
                surface.faces.append(indices if z > 0 else indices[::-1])
                surface.slots.append(0)
                surface.object(name + '_paint', [materials['safety_yellow']], center)
            else:
                kit.prism(name + '_paint', poly, .035, center, materials['safety_yellow'], axis='z', bevel=0)
        start += pitch
