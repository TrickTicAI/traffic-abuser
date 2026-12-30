"""Compare a model's collision hull with its drawn mesh (run inside Blender,
after model.build() and before kit.finish()). Everything is in the Godot model
frame at the rest pose. The design's tolerances (the design notes,
"Player and vehicle physics"): collision matches the look within 0.10 m on
walkable tops and 0.15 m on sides; looks-only parts are at most 0.25 m thick;
no space a 0.34 m radius, 1.8 m capsule fits into is left inside the model.

Checks, each reported with its worst offenders so a round can fix them:
  outside   mesh vertices outside the hull by more than 0.15 m
  thick     looks_only parts (skipped by "outside") thicker than 0.25 m
  overreach hull surface points farther than 0.15 m from any drawn surface
            (an invisible wall)
  tops      each walkable top against a ray cast down onto the mesh (0.10 m)
  hollow    points inside the drawn model, at least the capsule radius from
            the hull (the player could stand inside what he sees)
Models with no hull shapes (pickups) are not checked.
"""

import math
from pathlib import Path
import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

SIDE, TOP, LOOKS, RADIUS = 0.15, 0.10, 0.25, 0.34


def godot(v):
    return (v.x, v.z, -v.y)


def blender(p):
    return Vector((p[0], -p[2], p[1]))


def _poly_sdf(outline, pts):
    """Signed distance from 2D points (N, 2) to a convex polygon (any winding)."""
    poly = np.array(outline, float)
    area = np.sum(poly[:, 0] * np.roll(poly[:, 1], -1) - np.roll(poly[:, 0], -1) * poly[:, 1])
    if area < 0:
        poly = poly[::-1]
    worst = np.full(len(pts), -np.inf)
    best = np.full(len(pts), np.inf)
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        e = b - a
        w = pts - a
        plane = (e[1] * w[:, 0] - e[0] * w[:, 1]) / np.linalg.norm(e)
        worst = np.maximum(worst, plane)
        t = np.clip((w @ e) / (e @ e), 0, 1)
        best = np.minimum(best, np.linalg.norm(w - np.outer(t, e), axis=1))
    return np.where(worst <= 0, worst, best)


def shape_sdf(s, pts):
    pts = np.asarray(pts, float)
    if s["type"] == "box":
        a = math.radians(s.get("rot_x_deg", 0.0))
        q = pts - np.array(s["center"])
        # Inverse of a rotation about x by a.
        y = q[:, 1] * math.cos(a) + q[:, 2] * math.sin(a)
        z = -q[:, 1] * math.sin(a) + q[:, 2] * math.cos(a)
        q = np.stack([q[:, 0], y, z], 1)
        d = np.abs(q) - np.array(s["size"]) / 2
        return np.linalg.norm(np.maximum(d, 0), axis=1) + np.minimum(d.max(1), 0)
    if s["axis"] == "x":
        p2, along = pts[:, [2, 1]], pts[:, 0] - s["center"]
    else:
        p2, along = pts[:, [0, 1]], pts[:, 2] - s["center"]
    d2 = _poly_sdf(s["outline"], p2)
    d1 = np.abs(along) - s["depth"] / 2
    return np.hypot(np.maximum(d2, 0), np.maximum(d1, 0)) + np.minimum(np.maximum(d2, d1), 0)


def hull_sdf(shapes, pts):
    out = np.full(len(pts), np.inf)
    for s in shapes:
        out = np.minimum(out, shape_sdf(s, pts))
    return out


def _surface_samples(s, step=0.2):
    """Surface points and their outward normals' Y components in Godot space."""
    if s["type"] == "box":
        a = math.radians(s.get("rot_x_deg", 0.0))
        h = np.array(s["size"]) / 2
        pts, normals = [], []
        for axis in range(3):
            u, v = [k for k in range(3) if k != axis]
            nu, nv = max(2, int(2 * h[u] / step) + 1), max(2, int(2 * h[v] / step) + 1)
            gu, gv = np.meshgrid(np.linspace(-h[u], h[u], nu), np.linspace(-h[v], h[v], nv))
            for sign in (-1, 1):
                p = np.zeros((gu.size, 3))
                p[:, u], p[:, v], p[:, axis] = gu.ravel(), gv.ravel(), sign * h[axis]
                pts.append(p)
                normals.append(np.full(len(p), sign * (0, math.cos(a), -math.sin(a))[axis]))
        p = np.concatenate(pts)
        y = p[:, 1] * math.cos(a) - p[:, 2] * math.sin(a)
        z = p[:, 1] * math.sin(a) + p[:, 2] * math.cos(a)
        return np.stack([p[:, 0], y, z], 1) + np.array(s["center"]), np.concatenate(normals)
    poly = np.array(s["outline"], float)
    half = s["depth"] / 2
    n = max(2, int(2 * half / step) + 1)
    ring, normals = [], []
    winding = np.sign(np.sum(poly[:, 0] * np.roll(poly[:, 1], -1) - np.roll(poly[:, 0], -1) * poly[:, 1]))
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        k = max(2, int(np.linalg.norm(b - a) / step) + 1)
        normals.extend([winding * (a[0] - b[0]) / np.linalg.norm(b - a)] * k)
        ring.extend(a + (b - a) * t for t in np.linspace(0, 1, k))
    ring = np.array(ring)
    pts = []
    for d in np.linspace(-half, half, n):
        pts.append(np.column_stack([ring, np.full(len(ring), d)]))
    lo, hi = poly.min(0), poly.max(0)
    gu, gv = np.meshgrid(np.arange(lo[0], hi[0] + step, step), np.arange(lo[1], hi[1] + step, step))
    cap = np.column_stack([gu.ravel(), gv.ravel()])
    cap = cap[_poly_sdf(poly, cap) <= 0]
    for d in (-half, half):
        pts.append(np.column_stack([cap, np.full(len(cap), d)]))
    ny = np.concatenate([np.tile(normals, n), np.zeros(2 * len(cap))])
    p = np.concatenate(pts)  # columns: outline u, outline v, along
    if s["axis"] == "x":
        return np.stack([p[:, 2] + s["center"], p[:, 1], p[:, 0]], 1), ny
    return np.stack([p[:, 0], p[:, 1], p[:, 2] + s["center"]], 1), ny


def _closure(regions, p, ny):
    """Match tests/hulls.gd _region_at for the fleet's authored solid closures."""
    for r in regions:
        if not r.get("reason", "").strip():
            raise ValueError("Hull closures must explain the closed space")
        facing = r.get("facing", "")
        if facing not in ("", "up", "down", "side"):
            raise ValueError("Unknown closure orientation " + facing)
        if (facing == "down" and ny > -0.7) or (facing == "up" and ny < 0.7) or (facing == "side" and abs(ny) > 0.7):
            continue
        for sign in ([1, -1] if r.get("mirror_x") else [1]):
            q = (sign * p[0], p[1], p[2])
            if all(lo <= value <= hi for lo, value, hi in zip(r["min"], q, r["max"])):
                return r["name"]
    return None


def _cargo_surface(cargo):
    """Raycast loaded tops on the actual GLBs. Never export them on the empty truck."""
    models = Path(__file__).resolve().parents[2] / "assets/models"
    verts, polys = [], []
    for name in sorted({c["model"] for c in cargo}):
        before = set(bpy.data.objects)
        try:
            bpy.ops.import_scene.gltf(filepath=str(models / (name + ".glb")))
            meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH"
                      and not o.name.startswith(("looks_", "fx_", "beam_", "light_"))]
            points, faces, _, _ = _mesh_data(meshes)
            for c in cargo:
                if c["model"] != name:
                    continue
                offset = blender(c["center"])
                base = len(verts)
                verts.extend(tuple(p + offset) for p in points)
                polys.extend([base + i for i in face] for face in faces)
        finally:
            for obj in set(bpy.data.objects) - before:
                bpy.data.objects.remove(obj, do_unlink=True)
    return BVHTree.FromPolygons(verts, polys)


def _mesh_data(objs):
    deps = bpy.context.evaluated_depsgraph_get()
    verts, polys, names, looks = [], [], [], []
    for o in objs:
        ev = o.evaluated_get(deps)
        me = ev.to_mesh()
        mw = o.matrix_world
        base = len(verts)
        for v in me.vertices:
            verts.append(mw @ v.co)
            names.append(o.name)
            looks.append(bool(o.get("ta_looks", False)))
        for p in me.polygons:
            polys.append([base + i for i in p.vertices])
        ev.to_mesh_clear()
    return verts, polys, names, looks


def _solid_parts(objs):
    """Per solid (not looks-only) part: its Godot-frame bounds and a BVH."""
    deps = bpy.context.evaluated_depsgraph_get()
    out = []
    for o in objs:
        if o.get("ta_looks", False):
            continue
        ev = o.evaluated_get(deps)
        me = ev.to_mesh()
        mw = o.matrix_world
        verts = [mw @ v.co for v in me.vertices]
        polys = [tuple(p.vertices) for p in me.polygons]
        ev.to_mesh_clear()
        if not polys:
            continue
        gv = np.array([godot(v) for v in verts])
        out.append((gv.min(0), gv.max(0), BVHTree.FromPolygons(verts, polys)))
    return out


_RAYS = (Vector((1, 0.013, 0.007)).normalized(), Vector((0.009, 0.011, 1)).normalized(),
         Vector((-0.012, 1, 0.005)).normalized())


def _inside(solid, p):
    lo, hi, bvh = solid
    if np.any(p < lo - 1e-3) or np.any(p > hi + 1e-3):
        return False
    origin = blender(p)
    votes = 0
    for d in _RAYS:
        hits, o = 0, origin.copy()
        for _ in range(64):
            hit = bvh.ray_cast(o, d)
            if hit[0] is None:
                break
            hits += 1
            o = hit[0] + d * 1e-4
        votes += hits % 2
    return votes >= 2


def check(parts, record):
    shapes = record.get("shapes", [])
    if not shapes:
        return {"checked": False, "reason": "no collision: " + record["no_collision"] if record.get("no_collision") else "no hull shapes"}
    # Beams and effects (laser beams, flames, markers) are not solid.
    # Running gear (wheels) sits below the hull floor on the vehicle's own wheels.
    objs = [o for o in parts if o.type == "MESH" and not o.name.startswith(("beam_", "fx_"))
            and not o.get("ta_gear", False)]
    verts, polys, names, looks = _mesh_data(objs)
    g = np.array([godot(v) for v in verts])
    looks = np.array(looks)
    d = hull_sdf(shapes, g)
    # kit.out_of_reach(reason, above_y): what stands above that height (a
    # crane's girder and boom) is drawn without a hull and is not checked.
    ceiling = float(record.get("out_of_reach", {}).get("above_y", np.inf))
    over = np.where(looks | (g[:, 1] >= ceiling), -1.0, d - SIDE)
    thick = []
    names_arr = np.array(names)
    for o in objs:
        if o.get("ta_looks", False):
            pts = g[names_arr == o.name]
            if len(pts) and float((pts.max(0) - pts.min(0)).min()) > LOOKS:
                thick.append({"part": o.name, "min_extent_m": round(float((pts.max(0) - pts.min(0)).min()), 3)})
    order = np.argsort(-over)
    worst_outside = []
    seen = set()
    for i in order[:400]:
        if over[i] <= 0 or len(worst_outside) >= 8:
            break
        if names[i] in seen:
            continue
        seen.add(names[i])
        worst_outside.append({"part": names[i], "by_m": round(float(d[i]), 3), "at": [round(float(c), 2) for c in g[i]]})
    solid = [i for i, lk in enumerate(looks) if not lk]
    solid_set = set(solid)
    bvh_polys = [p for p in polys if all(i in solid_set for i in p)]
    bvh = BVHTree.FromPolygons([tuple(v) for v in verts], bvh_polys)

    # Overreach: hull surface far from any drawn surface.
    reach = []
    closed = {}
    for s in shapes:
        pts, ny = _surface_samples(s)
        others = [o for o in shapes if o is not s]
        if others:
            exposed = hull_sdf(others, pts) > 0.01
            pts, ny = pts[exposed], ny[exposed]  # skip faces shared with or inside another shape
        worst, at = 0.0, None
        for p, normal_y in zip(pts, ny):
            hit = bvh.find_nearest(blender(p))
            dist = hit[3] if hit[0] is not None else 1e9
            if dist > SIDE and record.get("closures"):
                region = _closure(record["closures"], p, normal_y)
                if region is not None:
                    closed[region] = closed.get(region, 0) + 1
                    continue
            if dist > worst:
                worst, at = dist, p
        if worst > SIDE:
            reach.append({"shape": s["name"], "by_m": round(worst, 3), "at": [round(float(c), 2) for c in at]})

    # Tops against the mesh.
    tops = []
    cargo_bvh = None
    for t in record.get("tops", []):
        if t.get("cargo") and cargo_bvh is None:
            cargo_bvh = _cargo_surface(record["cargo"])
        surface = cargo_bvh if t.get("cargo") else bvh
        worst, at = 0.0, None
        xs = np.linspace(t["x0"] + 0.1, t["x1"] - 0.1, max(2, int((t["x1"] - t["x0"]) / 0.3)))
        zs = np.linspace(t["z0"] + 0.1, t["z1"] - 0.1, max(2, int((t["z1"] - t["z0"]) / 0.3)))
        for x in xs:
            for z in zs:
                k = (z - t["z0"]) / max(t["z1"] - t["z0"], 1e-3)
                y = t["y0"] + (t["y1"] - t["y0"]) * k
                hit = surface.ray_cast(blender((x, y + 1.5, z)), Vector((0, 0, -1)), 4.0)
                dy = abs(hit[0].z - y) if hit[0] is not None else 9.0
                if dy > worst:
                    worst, at = dy, (x, z)
        tops.append({"top": t["name"], "worst_m": round(float(worst), 3), "at_xz": [round(float(c), 2) for c in at] if at else None,
                     "ok": bool(worst <= TOP)})

    # Hollow: inside the drawn model but a capsule radius away from the hull.
    # "Inside" is ray parity against each solid part on its own (every part is
    # a closed shape), voted over three directions, so overlapping parts and
    # their edges do not confuse it.
    lo, hi = g[solid].min(0), g[solid].max(0)
    hi[1] = min(hi[1], ceiling)
    axes = [np.arange(lo[k] + 0.1, hi[k], 0.2) for k in range(3)]
    solids = _solid_parts(objs)
    # Only lattice points inside a solid part's own bounds can be inside it, so
    # each part is tested against its slice of the lattice and nothing else: a
    # 70 m crane's empty air is never visited. A cell found once is not retested.
    found = {}
    for part in solids:
        idx = [np.arange(np.searchsorted(axes[k], part[0][k] - 1e-3, "left"),
                         np.searchsorted(axes[k], part[1][k] + 1e-3, "right")) for k in range(3)]
        if min(len(i) for i in idx) == 0:
            continue
        cells = np.stack(np.meshgrid(*idx, indexing="ij"), -1).reshape(-1, 3)
        for start in range(0, len(cells), 200000):
            chunk = cells[start:start + 200000]
            pts = np.stack([axes[k][chunk[:, k]] for k in range(3)], -1)
            far = hull_sdf(shapes, pts) >= RADIUS
            for cell, point in zip(map(tuple, chunk[far]), pts[far]):
                if cell not in found and _inside(part, point):
                    found[cell] = point
    hollow = list(found.values())
    hollow_report = {"points": len(hollow)}
    if hollow:
        h = np.array(hollow)
        hollow_report["box_min"] = [round(float(c), 2) for c in h.min(0)]
        hollow_report["box_max"] = [round(float(c), 2) for c in h.max(0)]
    ok = bool(not worst_outside and not thick and not reach and all(t["ok"] for t in tops) and not hollow)
    return {"checked": True, "ok": ok, "outside": worst_outside, "thick": thick, "overreach": reach, "closures": closed, "tops": tops,
            "hollow": hollow_report, "tolerances_m": {"side": SIDE, "top": TOP, "looks_only": LOOKS, "capsule_radius": RADIUS}}


def draw(record, material):
    """Add the hull shapes as wireframe objects (for the review render)."""
    objs = []
    for s in record.get("shapes", []):
        bm = bmesh.new()
        if s["type"] == "box":
            bmesh.ops.create_cube(bm, size=1.0)
            sx, sy, sz = s["size"]
            bmesh.ops.scale(bm, vec=(sx, sz, sy), verts=bm.verts)
            a = math.radians(s.get("rot_x_deg", 0.0))
            from mathutils import Matrix
            bmesh.ops.transform(bm, matrix=Matrix.Rotation(a, 4, "X"), verts=bm.verts)
            bmesh.ops.translate(bm, vec=blender(s["center"]), verts=bm.verts)
        else:
            half = s["depth"] / 2
            ring = []
            for u, v in s["outline"]:
                if s["axis"] == "x":
                    ring.append([blender((s["center"] + side, v, u)) for side in (-half, half)])
                else:
                    ring.append([blender((u, v, s["center"] + side)) for side in (-half, half)])
            a = [bm.verts.new(r[0]) for r in ring]
            b = [bm.verts.new(r[1]) for r in ring]
            bm.faces.new(a)
            bm.faces.new(list(reversed(b)))
            for i in range(len(ring)):
                j = (i + 1) % len(ring)
                bm.faces.new((a[i], a[j], b[j], b[i]))
        me = bpy.data.meshes.new("hull_" + s["name"])
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("hull_" + s["name"], me)
        bpy.context.collection.objects.link(o)
        o.data.materials.append(material)
        w = o.modifiers.new("wire", "WIREFRAME")
        w.thickness = 0.04
        objs.append(o)
    return objs
