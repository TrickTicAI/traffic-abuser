"""Machined castings, safety paint and lamp fittings for the refinery hazards.

Dimensions and coordinates use kit's Godot model frame. Paired castings record
their solid directly from the profile used to draw them.
"""
import math
import bmesh
import bpy
import kit
from mathutils import Vector
from kit import box, cyl, mat, prism


def iron():
    return mat("press_cast_iron", "676971", .46, .28)


def edge():
    return mat("milled_edge", "747982", .38, .65)


def recess():
    return mat("graphite_inset", "323339", .57, .2)


def yellow():
    return mat("safety_enamel", "F9B934", .45, .15)


def red():
    return mat("warning_ruby", "F90718", .42, .02, 4.0)


def deck_steel():
    steel = mat("graphite_deck", "30343B", .84, .12)
    steel.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = .16
    return steel


def chrome():
    return mat("polished_ram", "D8E3EE", .26, .68)


def solid_box(name, size, center, material, bevel=.045):
    box(name, size, center, material, bevel)
    kit.hull_box(name, size, center)


def casting(name, outline, depth, material, z=0, bevel=.055):
    """A solid profile in the x/y elevation; the collision extrusion is identical."""
    prism(name, outline, depth, (0, 0, z), material, axis="z", bevel=bevel)
    kit.hull_prism(name, outline, depth, z, axis="z")


def bolt(x, y, z, radius=.044):
    cyl("bolt", radius, .028, (x, y, z), edge(), "z", 6, 0, False)


def eye(name, x, y, z, side, radius):
    cyl("lens_socket", radius * 1.65, .065, (x, y, z), recess(), "z", 8, .012)
    cyl("lens_bezel", radius * 1.18, .036, (x, y, z + side * .041), edge(), "z", 12, .008)
    cyl(name, radius, .028, (x, y, z + side * .065),
        mat("sensor_turquoise", "14E6F5", .22, .08, 3), "z", 12, .006)


def stripes(width, height, center, pitch, material=None, axis="z", lean=.65):
    """Clipped diagonal paint bars on a flat plate; no overhanging corners."""
    def clip(points, boundary, sign):
        clipped = []
        for a, b in zip(points, points[1:] + points[:1]):
            inside_a = sign * (a[0] - boundary) >= 0
            inside_b = sign * (b[0] - boundary) >= 0
            if inside_a:
                clipped.append(a)
            if inside_a != inside_b:
                t = (boundary - a[0]) / (b[0] - a[0])
                clipped.append((boundary, a[1] + (b[1] - a[1]) * t))
        return clipped

    left, right = -width / 2, width / 2
    lo, hi = -height / 2, height / 2
    shear = height * lean
    start = left - abs(shear) - .31 * pitch
    while start < right + abs(shear):
        end = start + pitch * .51
        points = [(start, lo), (end, lo), (end + shear, hi), (start + shear, hi)]
        points = clip(clip(points, left, 1), right, -1)
        if len(points) >= 3:
            with kit.looks_only():
                prism("paint_stripe", points, .008, center, material or yellow(), axis=axis, bevel=0)
        start += pitch


def mesh(name, vertices, faces, material):
    """Closed indexed mesh from points specified in the game frame."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([kit.g(*v) for v in vertices], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return kit._obj(name, me, material, 0)


def rectangular_ring(name, width, depth, border, height, y, material, chamfer=.07):
    """One switchable node for all four sides of an open, chamfered light guide."""
    def outline(w, d, cut):
        a, b = w / 2, d / 2
        return [(a-cut,b), (-a+cut,b), (-a,b-cut), (-a,-b+cut),
                (-a+cut,-b), (a-cut,-b), (a,-b+cut), (a,b-cut)]
    verts = []
    for level in [y - height / 2, y + height / 2]:
        for w, d, c in [(width, depth, chamfer), (width-2*border, depth-2*border, max(.01, chamfer-border*.5))]:
            verts.extend((x, level, z) for x, z in outline(w, d, c))
    faces = []
    for i in range(8):
        j = (i + 1) % 8
        for a, b in [(0, 16), (16, 24), (24, 8), (8, 0)]:
            faces.append((a+i, a+j, b+j, b+i))
    return mesh(name, verts, faces, material)


def pipe(name, route, radius, material, sides=10):
    """Sweep a circular section along a bent centre line with mitred joints."""
    points = [Vector(p) for p in route]
    vertices = []
    for i, p in enumerate(points):
        before = (p - points[i-1]).normalized() if i else Vector((0,0,0))
        after = (points[i+1] - p).normalized() if i+1 < len(points) else Vector((0,0,0))
        tangent = (before+after).normalized()
        u = tangent.cross(Vector((0,0,1))).normalized()
        v = tangent.cross(u)
        for k in range(sides):
            angle = math.tau * k / sides
            vertices.append(p + radius*(u*math.cos(angle) + v*math.sin(angle)))
    last = (len(points)-1)*sides
    faces = [tuple(reversed(range(sides))), tuple(range(last,last+sides))]
    for i in range(len(points)-1):
        for k in range(sides):
            a, b = i*sides+k, i*sides+(k+1)%sides
            faces.append((a,b,b+sides,a+sides))
    return mesh(name, vertices, faces, material)
