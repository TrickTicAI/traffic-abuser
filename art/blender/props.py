"""Hard-surface profiles and inlaid optics shared by the Traffic Abuser props."""

import math

import bmesh
import bpy
import kit


def mesh(name, vertices, faces, material, bevel=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata([kit.g(*v) for v in vertices], [], faces)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(data)
    bm.free()
    return kit._obj(name, data, material, bevel)


def arc(name, inner, outer, start, end, depth, center, material,
        axis="z", steps=24, bevel=0):
    """Annular sector with flat faces and closed ends, measured in radians."""
    full = math.isclose(end - start, math.tau)
    count = steps if full else steps + 1
    x, y, z = center
    vertices = []
    for i in range(count):
        angle = start + (end - start) * i / steps
        for radius, off in ((outer, -depth/2), (inner, -depth/2),
                            (inner, depth/2), (outer, depth/2)):
            u, v = radius * math.cos(angle), radius * math.sin(angle)
            vertices.append((x+u, y+v, z+off) if axis == "z" else (x+u, y+off, z+v))
    faces = []
    for i in range(steps):
        a, b = i * 4, (i+1) % count * 4
        for j in range(4):
            k = (j+1) % 4
            faces.append((a+j, b+j, b+k, a+k))
    if not full:
        faces += [(0, 1, 2, 3), tuple(range(steps*4, steps*4+4))]
    return mesh(name, vertices, faces, material, bevel)


def projector(radius, height, material):
    return arc("fx_ring", radius - 0.018, radius, 0, math.tau, 0.004,
               (0, height, 0), material, axis="y", steps=48)


def sodium_projection(radius, height):
    """Orange-gold core and soft falloff in a single switchable glTF mesh."""
    material = optical_material("sodium_projection", "FF680D", 1, 1.25)
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["IOR"].default_value = 1.0
    shader.inputs["Roughness"].default_value = 1.0
    profile = [(-0.049, 0), (-0.018, 0.22), (-0.006, 0.98),
               (0.006, 0.98), (0.018, 0.24), (0.05, 0)]
    points, opacity, faces = [], [], []
    sides = 36
    for band, (offset, alpha) in enumerate(profile):
        for i in range(sides):
            angle = math.tau * i / sides
            points.append(((radius + offset) * math.cos(angle), height,
                           (radius + offset) * math.sin(angle)))
            opacity.append(alpha)
            if band:
                a = (band - 1) * sides + i
                b = (band - 1) * sides + (i + 1) % sides
                faces.append((a, b, b + sides, a + sides))
    fade(mesh("fx_ring", points, faces, material), opacity)


def chamfered(x, y, width, height, corner):
    """Octagonal X/Y plate outline with clipped corners."""
    w, h, c = width / 2, height / 2, corner
    return [(x+u, y+v) for u, v in ((-w+c,-h),(w-c,-h),(w,-h+c),(w,h-c),
                                      (w-c,h),(-w+c,h),(-w,h-c),(-w,-h+c))]


def plate(name, outline, depth, z, material, bevel=0):
    return kit.prism(name, outline, depth, (0, 0, z), material, axis="z", bevel=bevel)


def optical_material(name, color, alpha, emission):
    material = kit.mat(name, color, rough=0.34, emit=emission)
    material.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = alpha
    material.surface_render_method = "BLENDED"
    material.use_transparency_overlap = False
    return material


def fade(obj, opacity):
    """Per-vertex opacity on a glTF colour attribute, for projected light."""
    material = obj.data.materials[0]
    nodes = material.node_tree.nodes
    shader = nodes["Principled BSDF"]
    rgb = tuple(shader.inputs["Base Color"].default_value)[:3]
    colors = obj.data.color_attributes.new(name="optics", type="FLOAT_COLOR", domain="POINT")
    for entry, alpha in zip(colors.data, opacity, strict=True):
        entry.color = (*rgb, alpha)
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = colors.name
    material.node_tree.links.new(attr.outputs["Color"], shader.inputs["Base Color"])
    material.node_tree.links.new(attr.outputs["Alpha"], shader.inputs["Alpha"])
    return obj


def circuit(name, objects):
    """One switchable glTF mesh for several lenses on the same circuit."""
    bpy.ops.object.select_all(action="DESELECT")
    deps = bpy.context.evaluated_depsgraph_get()
    for obj in objects:
        if obj.modifiers:
            data = bpy.data.meshes.new_from_object(obj.evaluated_get(deps))
            obj.modifiers.clear()
            obj.data = data
        obj.select_set(True)
    head = objects[0]
    bpy.context.view_layer.objects.active = head
    for obj in objects[1:]:
        kit.parts.remove(obj)
    bpy.ops.object.join()
    head.name = name
    return head


def gem(name, rings, materials):
    """Cut a stone from ordered cross-sections; each triangular facet has a tint."""
    count = len(rings[0])
    coords = [point for ring in rings for point in ring]
    faces = [tuple(reversed(range(count)))]
    colors = [0]
    for r in range(len(rings)-1):
        for j in range(count):
            k = (j+1) % count
            p, q = r*count, (r+1)*count
            faces += [(p+j,p+k,q+k), (p+j,q+k,q+j)]
            colors += [(r+j)%len(materials), (2*j+r+1)%len(materials)]
    faces.append(tuple(range(len(coords)-count,len(coords))))
    colors.append(0)
    obj = mesh(name, coords, faces, materials[0])
    for material in materials[1:]:
        obj.data.materials.append(material)
    for face, color in zip(obj.data.polygons,colors,strict=True):
        face.material_index = color
    return obj


def frame(name, outer, inner, depth, z, material, bevel=0):
    """An open-backed bezel between two matching X/Y outlines."""
    n = len(outer)
    verts = [(x,y,level) for level in (z-depth/2,z+depth/2)
             for outline in (outer,inner) for x,y in outline]
    quads = []
    for j in range(n):
        k = (j+1)%n
        for loop1,loop2 in ((0,1),(1,3),(3,2),(2,0)):
            quads.append((n*loop1+j,n*loop1+k,n*loop2+k,n*loop2+j))
    return mesh(name,verts,quads,material,bevel)
