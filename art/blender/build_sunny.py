"""Build Sunny, the first Blender cloud (D20, PLAN.md section 15).

Run inside Blender (blender-lab connector or Blender's Text Editor):
    exec(open("<repo>/art/blender/build_sunny.py").read())

It rebuilds the "Sunny" scene from scratch every run and never touches other scenes.
1 Blender unit = 1 stud. Layout and colours are read from today's Part version
(assets/Templates/Clouds/Sunny.rbxm), relative to the Body centre.

Axes: Roblox (x, y, z) -> Blender (x, -z, y); the face is built toward Blender +Y.
Checked on import (2026-12-07, asset 113309692284724): the uploaded mesh's own
frame came out turned 180 degrees around Y (face at +Z, not a mirror), so the
template places CloudMesh with CFrame.Angles(0, math.pi, 0). The FBX also arrived
100x too big (1 cm read as 1 stud) and was scaled down in Studio. For new models,
build the face toward Blender -Y (Blender's own front) to avoid the turn.
"""

import bmesh
import bpy
from mathutils import Matrix, Vector

SCENE = "Sunny"

# Roblox Color3 values, sRGB
CREAM = (1.0, 0.9647, 0.8627)
INK = (0.1569, 0.1569, 0.2353)
BLUSH = (1.0, 0.8, 0.82)  # the Part blush is (1, .667, .706) at 30% transparency over cream
SUN = (1.0, 0.8039, 0.3137)

# (name, radius in studs, Roblox offset from Body centre)
PUFFS = [
    ("Body", 3.0, (0.0, 0.0, 0.0)),
    ("Puff1", 2.2, (-3.2, -0.6, 0.0)),
    ("Puff2", 2.2, (3.2, -0.6, 0.0)),
    ("Puff3", 2.0, (-1.4, 1.6, 0.4)),
    ("Puff4", 1.8, (1.6, 1.4, -0.4)),
    ("Puff5", 2.1, (0.0, -1.2, 1.4)),
]
EYES = [(-0.9, 0.4, -2.85), (0.9, 0.4, -2.85)]
EYE_R = 0.35
CHEEKS = [(-1.7, -0.3, -2.5), (1.7, -0.3, -2.5)]
CHEEK_R = 0.3
SUN_POS, SUN_R = (2.6, 3.2, 1.2), 1.2  # stays a Neon Part in Roblox; reference only

VOXEL = 0.2  # remesh detail in studs; smaller = smoother body
BODY_TRIS = 2400  # decimate target for the merged body
REFERENCE_OFFSET = 14.0  # the Part version sits this far to the right, for comparison


def rbx(v):
    x, y, z = v
    return Vector((x, -z, y))


def sphere_mesh(name, radius, centre, subdiv=3, squash=None):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    if squash:
        bmesh.ops.scale(bm, vec=squash, verts=bm.verts)
    bmesh.ops.translate(bm, vec=centre, verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return me


def paint(me, rgb):
    attr = me.color_attributes.get("Col") or me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for c in attr.data:
        c.color_srgb = (*rgb, 1.0)
    me.color_attributes.active_color = attr


def fresh_scene():
    old = bpy.data.scenes.get(SCENE)
    if old:
        for obj in list(old.collection.all_objects):
            data = obj.data
            bpy.data.objects.remove(obj)
            if data and data.users == 0:
                bpy.data.meshes.remove(data)
        for coll in list(old.collection.children_recursive):
            bpy.data.collections.remove(coll)
        bpy.data.scenes.remove(old)
    scn = bpy.data.scenes.new(SCENE)
    scn.unit_settings.system = "NONE"  # plain units: 1 unit = 1 stud
    return scn


def add(scn_coll, name, me):
    obj = bpy.data.objects.new(name, me)
    scn_coll.objects.link(obj)
    return obj


def build():
    scn = fresh_scene()
    bpy.context.window.scene = scn
    export = bpy.data.collections.new("Sunny_Export")
    ref = bpy.data.collections.new("Sunny_PartReference")
    scn.collection.children.link(export)
    scn.collection.children.link(ref)

    # 1. merged body: union of puffs through a voxel remesh, then decimate
    bm = bmesh.new()
    for name, r, off in PUFFS:
        tmp = sphere_mesh("tmp", r, rbx(off), subdiv=4)
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    raw = bpy.data.meshes.new("SunnyBodyRaw")
    bm.to_mesh(raw)
    bm.free()
    body = add(export, "SunnyBody", raw)
    rem = body.modifiers.new("Remesh", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = VOXEL
    dec = body.modifiers.new("Decimate", "DECIMATE")
    depsgraph = bpy.context.evaluated_depsgraph_get()
    tris = sum(len(p.vertices) - 2 for p in body.evaluated_get(depsgraph).data.polygons)
    dec.ratio = min(1.0, BODY_TRIS / max(tris, 1))
    depsgraph = bpy.context.evaluated_depsgraph_get()
    baked = bpy.data.meshes.new_from_object(body.evaluated_get(depsgraph))
    body.modifiers.clear()
    body.data = baked
    bpy.data.meshes.remove(raw)
    for p in baked.polygons:
        p.use_smooth = True
    paint(baked, CREAM)

    # 2. face: eyes and cheeks as separate islands in the same mesh
    parts = [body]
    for i, pos in enumerate(EYES):
        me = sphere_mesh(f"Eye{i}", EYE_R, rbx(pos), subdiv=2)
        paint(me, INK)
        parts.append(add(export, f"Eye{i}", me))
    for i, pos in enumerate(CHEEKS):
        # flattened against the face (thin along Blender Y, the face normal)
        me = sphere_mesh(f"Cheek{i}", CHEEK_R, rbx(pos), subdiv=2, squash=(1.3, 0.35, 1.0))
        paint(me, BLUSH)
        parts.append(add(export, f"Cheek{i}", me))
    for obj in parts[1:]:
        for p in obj.data.polygons:
            p.use_smooth = True

    # 3. join into one object, origin at the Body centre (world origin)
    merged = bmesh.new()
    for obj in parts:
        merged.from_mesh(obj.data)
    final = bpy.data.meshes.new("CloudMesh")
    merged.to_mesh(final)
    merged.free()
    for obj in parts:
        data = obj.data
        bpy.data.objects.remove(obj)
        bpy.data.meshes.remove(data)
    cloud = add(export, "CloudMesh", final)
    final.color_attributes.active_color = final.color_attributes["Col"]

    # 4. Part version next to it, for side by side screenshots (never exported)
    shift = Matrix.Translation((REFERENCE_OFFSET, 0, 0))
    for name, r, off in PUFFS:
        me = sphere_mesh(f"Ref{name}", r, rbx(off), subdiv=3)
        paint(me, CREAM)
        add(ref, f"Ref{name}", me).matrix_world = shift
    for i, pos in enumerate(EYES):
        me = sphere_mesh(f"RefEye{i}", EYE_R, rbx(pos), subdiv=2)
        paint(me, INK)
        add(ref, f"RefEye{i}", me).matrix_world = shift
    for i, pos in enumerate(CHEEKS):
        me = sphere_mesh(f"RefCheek{i}", CHEEK_R, rbx(pos), subdiv=2)
        paint(me, BLUSH)
        add(ref, f"RefCheek{i}", me).matrix_world = shift
    me = sphere_mesh("RefSun", SUN_R, rbx(SUN_POS), subdiv=3)
    paint(me, SUN)
    add(ref, "RefSun", me).matrix_world = shift

    # shown in the viewport by vertex colour
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            shading = area.spaces.active.shading
            shading.type = "SOLID"
            shading.color_type = "VERTEX"

    tri_count = sum(len(p.vertices) - 2 for p in final.polygons)
    dims = cloud.dimensions
    return {
        "object": cloud.name,
        "triangles": tri_count,
        "vertices": len(final.vertices),
        "size_studs_roblox_xyz": [round(dims.x, 2), round(dims.z, 2), round(dims.y, 2)],
        "bbox_centre_roblox": list(
            round(c, 3)
            for c in (lambda b: (b.x, b.z, -b.y))(sum((Vector(v) for v in cloud.bound_box), Vector()) / 8)
        ),
    }


def export_fbx(path):
    scn = bpy.data.scenes[SCENE]
    bpy.context.window.scene = scn
    cloud = scn.objects["CloudMesh"]
    for obj in scn.objects:
        obj.select_set(obj == cloud)
    bpy.context.view_layer.objects.active = cloud
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH"},
        axis_forward="-Z",
        axis_up="Y",
        bake_space_transform=True,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_NONE",
        mesh_smooth_type="FACE",
        colors_type="SRGB",
        add_leaf_bones=False,
        bake_anim=False,
    )
    return path


result = build()
