"""Hard-surface helpers for Traffic Abuser models (run inside Blender).

Coordinates are given in Godot's frame: x right, y up, front of a vehicle
toward -z, origin on the road. g() maps them to Blender (z up) so the glTF
export lands back in Godot unchanged. Parts named light_* stay separate
objects so the game can find and switch them: light_blink_l*, light_blink_r*,
light_brake*, light_sensor*, light_head*, light_hazard*. Parts named beam_*
(laser beams, light cones) and fx_* (flames, projected markers, glows) stay
separate too. Materials named livery_* are recoloured per vehicle by the game.

Traffic Abuser rebuild additions:
- moving(name, pivot, ...): everything built inside the with-block belongs to
  one moving part, exported as its own node named `name` whose origin is the
  pivot (where the motion happens). Parts can nest (a hook under a trolley).
- hull_box / hull_prism / top / volume / hull_info / cargo: the collision hull
  written beside the GLB as <name>.hull.json, in the format of
  src/hull.gd. All coordinates are Godot model
  frame at the rest pose; inside moving() each entry records its "part".
- looks_only(): parts built inside may stick out of the hull (at most 0.25 m
  thick by the design's rule); the hull check skips them. They export as
  looks_<material> meshes. beam_ and fx_ parts are not solid and are not
  checked against the hull either. running_gear() (used by wheel()) marks
  wheels below the hull floor; they export as gear_<material> and are skipped.
  A moving part's merged meshes are named <class>_<material>_<part>.
- out_of_reach(reason, above_y): a tall set piece whose parts above that
  height (at least 12 m) carry no hull; the checks skip mesh above it.
- no_collision(reason): scenery nothing can touch (road markings, far
  background, cards). The model has no hull shapes on purpose; the hull file
  records the reason and the checks skip it.
"""

from contextlib import contextmanager
import math
import bmesh
import bpy
from mathutils import Matrix, Vector

_mats = {}
parts = []
_part = []          # stack of moving-part names; the innermost owns new objects
_looks = [False]
_gear = [False]
moving_parts = {}   # name -> {pivot, motion, axis, range, parent, note}
hull = {"mass_kg": 0, "center_of_mass": [0, 0, 0],
        "wheels": {"half_track": 0, "front_z": 0, "rear_z": 0},
        "shapes": [], "tops": [], "cargo": [], "volumes": []}
SEPARATE = ("light_", "beam_", "fx_")


def _r(v):
    return [round(float(c), 4) for c in v]


def _tag(entry):
    if _part:
        entry["part"] = _part[-1]
    return entry


@contextmanager
def moving(name, pivot, motion, axis=(0, 1, 0), range=None, note=""):
    """Build a moving part. pivot: Godot model-frame point where the motion
    happens (hinge, swing axis, slide origin). motion: "rotate" or "translate"
    along/around axis (Godot model frame). range: [min, max] in degrees or
    metres from the rest pose as built. note: one line for the game."""
    assert name not in moving_parts, name
    moving_parts[name] = {"pivot": _r(pivot), "motion": motion, "axis": _r(axis),
                          "range": list(range) if range else None,
                          "parent": _part[-1] if _part else None, "note": note}
    _part.append(name)
    try:
        yield
    finally:
        _part.pop()


@contextmanager
def looks_only():
    """Thin decoration (mirrors, rails, antennas) that the hull need not cover."""
    _looks.append(True)
    try:
        yield
    finally:
        _looks.pop()


@contextmanager
def running_gear():
    """Wheels, tyres and axle hardware below the hull floor: the vehicle's
    ray-cast wheels carry it, so the hull check skips these. kit.wheel() uses
    it already; wrap other wheel-level parts (mud flaps, axles) in it."""
    _gear.append(True)
    try:
        yield
    finally:
        _gear.pop()


def hull_info(mass_kg, center_of_mass, half_track=0.0, front_z=0.0, rear_z=0.0):
    hull["mass_kg"] = mass_kg
    hull["center_of_mass"] = _r(center_of_mass)
    hull["wheels"] = {"half_track": half_track, "front_z": front_z, "rear_z": rear_z}


def no_collision(reason):
    """This model is never touched (a decal, a distant backdrop): it carries no
    hull shapes and the hull file says why. Do not use it for anything a
    player or vehicle can reach."""
    assert reason.strip(), "say why nothing can touch this model"
    hull["no_collision"] = reason.strip()


def out_of_reach(reason, above_y):
    """A tall set piece (a port crane): everything above `above_y` metres is
    drawn without a hull, because no player or vehicle gets there. The hull
    covers what stands below it; the checks skip mesh above it. At least 12 m:
    the tallest roof is 4.0 m and nothing in the game throws a runner higher."""
    assert reason.strip() and above_y >= 12.0, "out_of_reach needs a reason and a height of at least 12 m"
    hull["out_of_reach"] = {"above_y": float(above_y), "reason": reason.strip()}


def hull_box(name, size, center, rot_x_deg=0.0):
    """A solid box of the collision hull (Godot frame; optional tilt about x)."""
    hull["shapes"].append(_tag({"name": name, "type": "box", "center": _r(center), "size": _r(size),
                                "rot_x_deg": rot_x_deg}))


def hull_prism(name, outline, depth, center=0.0, axis="x"):
    """A convex outline extruded along an axis. Axis "x": outline is [z, y]
    pairs extruded across the width centred on x = center. Axis "z": [x, y]
    pairs extruded along the length centred on z = center."""
    hull["shapes"].append(_tag({"name": name, "type": "prism", "axis": axis, "center": center,
                                "depth": depth, "outline": [_r(p) for p in outline]}))


def top(name, x0, x1, z0, z1, y0, y1=None):
    """A walkable surface: y0 at z0, y1 at z1 (a ramp is one entry)."""
    hull["tops"].append(_tag({"name": name, "x0": x0, "x1": x1, "z0": z0, "z1": z1,
                              "y0": y0, "y1": y0 if y1 is None else y1}))


def volume(name, kind, size, center, rot_x_deg=0.0):
    """A non-solid box the game uses: kind kill, throw, warn, trigger,
    pickup, finish or nearmiss."""
    hull["volumes"].append(_tag({"name": name, "kind": kind, "center": _r(center), "size": _r(size),
                                 "rot_x_deg": rot_x_deg}))


def cargo(model, center, size):
    hull["cargo"].append({"model": model, "center": _r(center), "size": _r(size)})


def g(x, y, z):
    return Vector((x, -z, y))


def mat(name, color, rough=0.6, metal=0.0, emit=0.0, image=None, scale=(1, 1)):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    rgb = [int(color[i : i + 2], 16) / 255 for i in (0, 2, 4)] if isinstance(color, str) else list(color)
    rgb = [c ** 2.2 for c in rgb]  # display hex to linear
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
        bsdf.inputs["Emission Strength"].default_value = emit
    if image:
        tex = m.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(image), check_existing=True)
        tex.image.pack()
        m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    _mats[name] = m
    return m


def _obj(name, mesh, material, bevel, segments=1):
    o = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(material)
    if bevel:
        b = o.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = segments
        b.limit_method = "ANGLE"
        b.harden_normals = False
    for p in o.data.polygons:
        p.use_smooth = False
    o["ta_part"] = _part[-1] if _part else ""
    o["ta_looks"] = bool(_looks[-1])
    o["ta_gear"] = bool(_gear[-1])
    parts.append(o)
    return o


def box(name, size, center, material, bevel=0.03, rot=(0, 0, 0), segments=1):
    """An axis-aligned box in Godot coordinates; rot is Godot Euler XYZ in radians."""
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sz, sy), verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = _obj(name, me, material, bevel, segments)
    o.location = g(*center)
    o.rotation_euler = (rot[0], -rot[2], rot[1])
    return o


def prism(name, outline, depth, center, material, axis="x", bevel=0.02):
    """Extrude a 2D outline. axis "x": outline is (z, y) pairs in Godot (a side profile),
    extruded across the vehicle width. axis "z": outline is (x, y) pairs (a cross
    section), extruded along the vehicle length."""
    bm = bmesh.new()
    verts = []
    for a, b in outline:
        if axis == "x":
            verts.append(bm.verts.new(g(-depth / 2, b, a)))
        else:
            verts.append(bm.verts.new(g(a, b, -depth / 2)))
    face = bm.faces.new(verts)
    shift = g(depth, 0, 0) if axis == "x" else g(0, 0, depth)
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    bmesh.ops.translate(bm, vec=shift, verts=[e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = _obj(name, me, material, bevel)
    o.location = g(*center)
    return o


def cyl(name, radius, length, center, material, axis="x", verts=20, bevel=0.02, smooth=True, radius2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=radius,
                          radius2=radius if radius2 is None else radius2, depth=length)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = _obj(name, me, material, bevel)
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = abs(p.normal.z) < 0.5
    o.location = g(*center)
    # Blender cone axis is z (Godot y). Turn it to the requested Godot axis.
    if axis == "x":
        o.rotation_euler = (0, math.pi / 2, 0)
    elif axis == "z":
        o.rotation_euler = (math.pi / 2, 0, 0)
    return o


def lathe(name, profile, center, material, axis="z", verts=24, caps=True):
    """Spin a (offset, radius) profile around a Godot axis through center."""
    bm = bmesh.new()
    rings = []
    for off, r in profile:
        ring = []
        for k in range(verts):
            a = math.tau * k / verts
            u, w = r * math.cos(a), r * math.sin(a)
            if axis == "z":
                p = (u, w, off)
            elif axis == "x":
                p = (off, u, w)
            else:
                p = (u, off, w)
            ring.append(bm.verts.new(g(*p)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(verts):
            n = (k + 1) % verts
            bm.faces.new((a[k], a[n], b[n], b[k]))
    if caps:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = _obj(name, me, material, 0)
    for p in o.data.polygons:
        p.use_smooth = True
    o.location = g(*center)
    return o


def wheel(name, x, y, z, radius=0.5, width=0.36, side=1):
    with running_gear():
        return _wheel(name, x, y, z, radius, width, side)


def _wheel(name, x, y, z, radius=0.5, width=0.36, side=1):
    tyre = mat("tyre", "151618", 0.92)
    hub = mat("hub", "4A4E55", 0.4, 0.7)
    t = lathe(name + "_tyre", [(-width / 2, radius * 0.8), (-width / 2 - 0.0, radius * 0.97), (-width / 2 + 0.05, radius),
                               (width / 2 - 0.05, radius), (width / 2, radius * 0.97), (width / 2, radius * 0.8)],
              (x, y, z), tyre, axis="x", verts=18)
    h = cyl(name + "_hub", radius * 0.56, 0.04, (x + side * (width / 2 + 0.005), y, z), hub, axis="x", verts=16, bevel=0)
    c = cyl(name + "_cap", radius * 0.18, 0.08, (x + side * (width / 2 + 0.03), y, z), hub, axis="x", verts=8, bevel=0)
    rim = lathe(name + "_rim", [(-0.02, radius * 0.6), (0.02, radius * 0.6), (0.02, radius * 0.66), (-0.02, radius * 0.66)],
                (x + side * (width / 2 + 0.01), y, z), mat("rim", "2A2C30", 0.5, 0.5), axis="x", verts=14, caps=False)
    return [t, h, c, rim]


def bake_uvs():
    """Box-project UVs (1 UV unit per metre) so tiling textures keep their scale."""
    for o in parts:
        if o.type != "MESH" or o.data.uv_layers:
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        uv = bm.loops.layers.uv.new("UVMap")
        sx, sy, sz = o.scale
        for f in bm.faces:
            n = f.normal
            for loop in f.loops:
                co = loop.vert.co
                if abs(n.z) >= max(abs(n.x), abs(n.y)):
                    loop[uv].uv = (co.x, co.y)
                elif abs(n.x) >= abs(n.y):
                    loop[uv].uv = (co.y, co.z)
                else:
                    loop[uv].uv = (co.x, co.z)
        bm.to_mesh(o.data)
        bm.free()


def finish(root_name):
    """Apply modifiers, merge every non-separate part per material into one
    mesh (few draw calls), keep light_/beam_/fx_ parts separate, and parent all
    under one root. Each moving part becomes an empty named after it at its
    pivot, holding its own merged meshes (origin at the pivot)."""
    bake_uvs()
    deps = bpy.context.evaluated_depsgraph_get()
    for o in list(parts):
        if o.modifiers:
            me = bpy.data.meshes.new_from_object(o.evaluated_get(deps))
            o.modifiers.clear()
            o.data = me
    bpy.ops.object.select_all(action="DESELECT")
    groups = {}
    for o in parts:
        part = o.get("ta_part", "")
        # Mesh names start with their class so the checks can tell them apart:
        # body_ (solid), looks_ (thin decoration), gear_ (wheels); a moving
        # part's meshes end with _<part>.
        if o.name.startswith(SEPARATE):
            key = o.name
        else:
            cls = "gear_" if o.get("ta_gear", False) else "looks_" if o.get("ta_looks", False) else "body_"
            key = cls + o.data.materials[0].name + (f"_{part}" if part else "")
        groups.setdefault((part, key), []).append(o)
    root = bpy.data.objects.new(root_name, None)
    bpy.context.collection.objects.link(root)
    empties = {}

    def empty(name):
        if name not in empties:
            info = moving_parts[name]
            e = bpy.data.objects.new(name, None)
            bpy.context.collection.objects.link(e)
            pivot = g(*info["pivot"])
            parent = info["parent"]
            e.parent = empty(parent) if parent else root
            e.location = pivot - (g(*moving_parts[parent]["pivot"]) if parent else Vector())
            empties[name] = e
        return empties[name]

    for (part, key), objs in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        o.name = key
        if part:
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            o.data.transform(Matrix.Translation(-g(*moving_parts[part]["pivot"])))
            o.parent = empty(part)
            o.location = Vector()
        else:
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
            o.parent = root
    for name in moving_parts:
        empty(name)
    parts.clear()
    return root


def hull_record(kind):
    """The hull file's content (see src/hull.gd)."""
    out = {"kind": kind, **hull}
    assert not (out.get("no_collision") and out["shapes"]), "no_collision() and hull shapes together"
    if moving_parts:
        out["parts"] = moving_parts
    return out
