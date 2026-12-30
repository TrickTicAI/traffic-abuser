"""Build one weighted mesh in bind space; keep actions on the armature."""
import bmesh
import bpy
from mathutils import Vector


class Rig:
    def __init__(self):
        self.bones = {}
        self.verts = []
        self.weights = []
        self.faces = []
        self.surfaces = []
        self.materials = []
        self.smooth = []

    def bone(self, name, head, tail, parent=None):
        self.bones[name] = (head, tail, parent)

    def shell(self, rings, weights, material, smooth=True):
        """Closed loft; each ring's skin can blend the bones on either side."""
        count = len(rings[0])
        start = len(self.verts)
        for ring, group in zip(rings, weights, strict=True):
            assert len(ring) == count
            self.verts.extend(ring)
            self.weights.extend([group] * count)
        faces = [tuple(range(start, start + count))]
        for i in range(len(rings)-1):
            a = start + i * count
            for j in range(count):
                k = (j + 1) % count
                faces.append((a+j, a+k, a+k+count, a+j+count))
        end = start + count * len(rings)
        faces.append(tuple(range(end-count, end)))
        self.faces.extend(faces)
        if material not in self.materials:
            self.materials.append(material)
        self.surfaces.extend([self.materials.index(material)] * len(faces))
        self.smooth.extend([False] + [smooth] * (len(faces)-2) + [False])

    def bind(self):
        skeleton = bpy.data.armatures.new("Runner")
        rig = bpy.data.objects.new("Runner", skeleton)
        bpy.context.collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        for name, (head, tail, parent) in self.bones.items():
            bone = skeleton.edit_bones.new(name)
            bone.head, bone.tail = head, tail
            if parent:
                bone.parent = skeleton.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        mesh = bpy.data.meshes.new("RunnerGloves")
        mesh.from_pydata(self.verts, [], self.faces)
        for mat in self.materials:
            mesh.materials.append(mat)
        for face, index, smooth in zip(mesh.polygons, self.surfaces, self.smooth, strict=True):
            face.material_index, face.use_smooth = index, smooth
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(mesh)
        bm.free()
        gloves = bpy.data.objects.new("Gloves", mesh)
        bpy.context.collection.objects.link(gloves)
        groups = {name: gloves.vertex_groups.new(name=name) for name in self.bones}
        for i, weights in enumerate(self.weights):
            for name, value in weights.items():
                groups[name].add([i], value, "REPLACE")
        gloves.parent = rig
        gloves.modifiers.new("Runner skin", "ARMATURE").object = rig
        return rig


def translate(bone, vector):
    bone.location = bone.bone.matrix_local.to_quaternion().inverted() @ Vector(vector)


def animate(rig, name, frames, pose):
    scene = bpy.context.scene
    scene.render.fps = 30
    rig.animation_data_create()
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    rig.animation_data.action = action
    # Sample the designed arc at output frame rate. Every action is standalone.
    for frame in range(frames + 1):
        pose(frame / frames)
        for bone in rig.pose.bones:
            if bone.name == "root" or bone.name.startswith("attach_"):
                continue
            bone.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=bone.name)
            if bone.name.startswith("arm_"):
                bone.keyframe_insert(data_path="location", frame=frame, group=bone.name)
    rig.animation_data.action = None
    return action
