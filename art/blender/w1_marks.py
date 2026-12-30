"""Road paint stencils in the Godot x,z plane. Traffic approaches from +z."""

from math import hypot

import bpy
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt

import kit

PAINT_HEIGHT = 0.009


def rect(x0, z0, x1, z1):
    return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]


def open_mesh(name, coords, faces, material):
    """Keep the explicit winding of a single-sided skin, including detached lenses."""
    data = bpy.data.meshes.new(name)
    data.from_pydata(coords, [], faces)
    data.update()
    return kit._obj(name, data, material, 0)


def scratch(x, z, width, length):
    """A dragged-out fleck in the paint, wider at the lifted trailing end."""
    return [(x + dx*width, z + dz*length) for dx, dz in
            [(-0.24, -0.50), (0.40, -0.32), (0.52, -0.10),
             (0.10, 0.48), (-0.26, 0.28), (-0.43, -0.02)]]


def fissure(x, z, dx, dz, width):
    """A short tapered fracture. Its middle jogs as it crosses the old paint."""
    length = hypot(dx, dz)
    nx, nz = -dz / length, dx / length
    profile = [(0, 0), (0.29, 0.75), (0.43, 0.25), (0.55, 0.85), (1, 0.10),
               (0.58, -0.26), (0.44, -0.76), (0.27, -0.18)]
    return [(x + t*dx + width*n*nx, z + t*dz + width*n*nz) for t, n in profile]


def inside(x, z, ring):
    hits = 0
    for (ax, az), (bx, bz) in zip(ring, ring[1:] + ring[:1]):
        if (az > z) != (bz > z) and x < ax + (bx-ax)*(z-az)/(bz-az):
            hits += 1
    return hits % 2 == 1


def paint(stencils, cuts=(), tone="white", name="paint", rubs=()):
    """Union the stencils and cut through to asphalt before creating any faces."""
    colors = {"white": "DEDDD4", "yellow": "F1AE24", "red": "EF4835"}
    material = kit.mat("thermoplastic_" + tone, colors[tone], rough=0.54, emit=0.15)
    # Constrain each stencil boundary. Sample the centre of the resulting cells
    # to classify unions, holes, and chips that cross an outer edge.
    points, edges = [], []
    for ring in [*stencils, *cuts, *rubs]:
        base = len(points)
        points.extend(Vector(p) for p in ring)
        edges.extend((base+i, base+(i+1) % len(ring)) for i in range(len(ring)))
    vertices, _, triangles, *_ = delaunay_2d_cdt(points, edges, [], 0, 1e-6)
    used, coords, faces, abraded = {}, [], [], []
    for tri in triangles:
        x, z = sum((vertices[i] for i in tri), Vector((0, 0))) / 3
        if not any(inside(x, z, ring) for ring in stencils) or any(inside(x, z, ring) for ring in cuts):
            continue
        if any(inside(x, z, ring) for ring in rubs):
            abraded.append(len(faces))
        # CDT winds counterclockwise in x,z. Reverse for a +y road normal.
        face = []
        for index in reversed(tri):
            if index not in used:
                used[index] = len(coords)
                x, z = vertices[index]
                coords.append(kit.g(x, PAINT_HEIGHT, z))
            face.append(used[index])
        faces.append(face)
    obj = open_mesh(name, coords, faces, material)
    if abraded:
        exposed = {"white": "ADAFA7", "red": "C45542", "yellow": "BC9444"}
        binder = kit.mat("scuffed_" + tone, exposed[tone], rough=0.74, emit=0.11)
        obj.data.materials.append(binder)
        for index in abraded:
            obj.data.polygons[index].material_index = 1
    return obj


def arrow(kind, side=1):
    if kind == "ahead":
        outline = [(-0.37, 3), (-0.37, -0.42), (-1.27, -0.10), (0, -3),
                   (1.27, -0.10), (0.37, -0.42), (0.37, 3)]
        scuffs = [scratch(-0.23, 1.2, 0.09, 0.83), scratch(0.11, -1.64, 0.12, 0.48)]
        scuffs.append(fissure(-0.43, 0.16, 0.31, -0.25, 0.036))
        rubs = [scratch(-0.28, 1.25, 0.28, 1.14), scratch(0.92, -0.54, 0.14, 1.05)]
    elif kind == "turn":
        # Draw the right-hand die once and reflect x for the left turn.
        outline = [(-1.10, 3), (-1.10, -0.10), (-1.02, -0.78), (-0.75, -1.36),
                   (-0.32, -1.76), (0.14, -1.95), (0.14, -3), (1.50, -1.55),
                   (0.14, 0.13), (0.14, -1.16), (-0.10, -1.04), (-0.30, -0.76),
                   (-0.40, -0.33), (-0.40, 3)]
        scuffs = [scratch(-0.90, 1.32, 0.12, 0.71), scratch(0.44, -1.56, 0.10, 0.58)]
        scuffs.append(fissure(-0.46, 2.47, 0.16, -0.39, 0.049))
        rubs = [scratch(-0.96, 1.36, 0.30, 1.31), scratch(0.24, -2.23, 0.17, 0.96)]
    else:
        outline = [(-1.52, 3.5), (-1.32, 2.13), (-0.10, -0.93), (-0.90, -1.18),
                   (1.47, -3.5), (1.51, 0.10), (0.69, -0.58),
                   (-0.59, 2.48), (-0.76, 3.5)]
        scuffs = [scratch(-1.02, 2.48, 0.12, 0.68), scratch(0.82, -1.81, 0.13, 0.61)]
        scuffs.append(fissure(-0.38, -0.44, 0.35, 0.10, 0.052))
        rubs = [scratch(-1.13, 2.41, 0.27, 1.22), scratch(1.40, -1.22, 0.27, 1.35)]

    def handed(ring):
        return [(side*x, z) for x, z in ring]
    paint([handed(outline)], [handed(ring) for ring in scuffs], rubs=[handed(ring) for ring in rubs])


def gore():
    outer = [(-1.8, 0), (1.8, 0), (0, 24)]
    # Subtract the spaces between ribs from one wedge; its borders stay continuous.
    def gap(z0, z1):
        def width(z):
            return 1.8 * (1 - z/24) - 0.30
        return [(-width(z0), z0), (0, z0 + width(z0)), (width(z0), z0),
                (width(z1), z1), (0, z1 + width(z1)), (-width(z1), z1)]
    cuts = [gap(z, min(z + 2.55, 19.65)) for z in (0.36, 3.41, 6.46, 9.51, 12.56, 15.61, 18.66)]
    cuts[0][1] = (0, 0.36)  # Flat back edge of the first unpainted pocket.
    cuts.extend(scratch(1.75*(1-z/24) - 0.10, z, 0.075, 0.56) for z in (4.7, 9.4, 15.3))
    # Small transverse chips on the outlines and a tyre rub across two ribs.
    cuts += [fissure(-1.05, 10.32, 0.24, 0.19, 0.052), fissure(0.48, 17.75, -0.21, 0.18, 0.035)]
    paint([outer], cuts, rubs=[scratch(-0.95, 4.16, 0.24, 2.82),
                               scratch(0.75, 7.88, 0.18, 2.50), scratch(-0.29, 18.4, 0.10, 2.27)])


def chevrons():
    rings = []
    for z in (-4, 0, 4):
        rings.append([(-1.60, z+1.1), (0, z-0.50), (1.60, z+1.1),
                      (1.60, z+0.28), (0, z-1.32), (-1.60, z+0.28)])
    scuffs = [scratch(-1.09, -3.55, 0.13, 0.76), scratch(0.75, -0.31, 0.09, 0.57),
              fissure(1.47, 4.42, 0.23, 0.08, 0.068)]
    paint(rings, scuffs, tone="red", name="light_strip",
          rubs=[scratch(-1.04, -3.47, 0.37, 1.21), scratch(0.74, -0.29, 0.19, 0.84),
                scratch(-0.84, 3.90, 0.16, 1.31)])


def hatch():
    # Include the neighbouring repeats, then trim the continuous painted run to
    # its 12 m tile. The same cross-section meets itself at both tile ends.
    rings = []
    for z in (-7.5, -4.5, -1.5, 1.5, 4.5, 7.5):
        rings.append([(-1.55, z-2.62), (1.55, z+1.76), (1.55, z+2.62), (-1.55, z-1.76)])
    cuts = [rect(-2, -12, 2, -6), rect(-2, 6, 2, 12),
            scratch(0.88, -3.26, 0.11, 0.53), scratch(-0.97, -2.84, 0.12, 0.57),
            fissure(1.14, 3.69, 0.22, -0.34, 0.047), scratch(0.91, 5.76, 0.09, 0.36)]
    paint(rings, cuts, rubs=[scratch(0.87, -3.24, 0.18, 0.84),
                             scratch(-0.97, -2.82, 0.29, 1.07),
                             scratch(0.87, 2.72, 0.24, 0.93)])


def stop():
    paint([rect(-1.8, -0.25, 1.8, 0.25)],
          [scratch(-0.92, 0.16, 0.085, 0.32), scratch(0.88, -0.13, 0.09, 0.26),
           fissure(0.62, 0.33, 0.14, -0.34, 0.042)],
          rubs=[scratch(-0.96, 0.06, 0.21, 0.63), scratch(0.90, -0.03, 0.23, 1.02)])


def bars():
    starts = (-6, -4.24, -1.93, 1.21, 5.44)
    chips = [scratch(-0.87, -5.73, 0.10, 0.39), scratch(0.97, -3.76, 0.085, 0.30),
             scratch(0.81, -1.78, 0.08, 0.40), fissure(-0.97, 1.16, 0.19, 0.36, 0.047),
             scratch(0.91, 5.91, 0.12, 0.43)]
    paint([rect(-1.60, z, 1.60, z+0.56) for z in starts],
          chips,
          rubs=[scratch(x, z, 0.31, 0.82) for x, z in [(-1.00, -5.69), (0.99, -3.93),
                                                       (-0.78, 1.47), (0.88, 5.76)]])


def edge():
    paint([rect(-0.075, -6, 0.075, 6)],
          [scratch(-0.068, -2.48, 0.06, 0.55), scratch(0.044, 3.52, 0.025, 0.80),
           fissure(-0.09, 1.03, 0.07, -0.22, 0.026)], tone="yellow",
          rubs=[scratch(-0.057, -2.31, 0.08, 1.21), scratch(0.057, 3.64, 0.044, 1.68)])


def closed_lane():
    diagonal = [(-1.50, 3), (-0.75, 3), (1.50, -3), (0.75, -3)]
    paint([diagonal, [(-x, z) for x, z in diagonal]],
          [scratch(0.91, 2.52, 0.14, 0.63), scratch(-0.67, -1.69, 0.10, 0.52),
           fissure(-1.24, 2.02, 0.36, -0.12, 0.055)],
          rubs=[scratch(0.91, 2.48, 0.31, 1.23), scratch(-0.68, -1.70, 0.25, 1.12),
                scratch(0.74, -2.66, 0.17, 1.36)])


def studs():
    """Two sloping glass shoulders on a low-profile ribbed road marker."""
    shell = kit.mat("stud_cast_alloy", "687078", rough=0.45, metal=0.64)
    glass = kit.mat("stud_white_optic", "F1F6FA", rough=0.24, emit=3.2)
    lens_vertices, lens_faces = [], []
    # The glass shares edges with the bumper rim, centre rib and raised saddle.
    # The end lips taper away from the beam so the optic reads from either side.
    profile = [(-0.108, 0.0050, 0.090), (-0.093, 0.0060, 0.111),
               (-0.038, 0.0128, 0.130), (-0.023, 0.0145, 0.134),
               (0.023, 0.0145, 0.134), (0.038, 0.0128, 0.130),
               (0.093, 0.0060, 0.111), (0.108, 0.0050, 0.090)]
    for z in (-4, 0, 4):
        body_verts, body_faces = [], []
        for dz, y, half_width in profile:
            for x in (-half_width, -0.086, -0.006, 0.006, 0.086, half_width):
                h = 0.005 if abs(x) == half_width else y
                body_verts.append(kit.g(x, h, z+dz))
        for row in range(len(profile)-1):
            for col in range(5):
                i = 6*row + col
                face = (i, i+6, i+7, i+1)
                if col in (1, 3) and row in (1, 2, 4, 5):
                    start = len(lens_vertices)
                    lens_vertices.extend(body_verts[index] for index in face)
                    lens_faces.append(tuple(range(start, start+4)))
                else:
                    body_faces.append(face)
        open_mesh("casting", body_verts, body_faces, shell)
    open_mesh("light_stud", lens_vertices, lens_faces, glass)
