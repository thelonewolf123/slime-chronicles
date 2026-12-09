"""Low-poly asset kit for Slime Chronicles, run inside Blender (bpy).

A character is a set of primitive "parts", each rigidly bound to one bone,
joined into a single skinned mesh, animated with keyframed bone rotations and
exported as one .glb that Godot's CreatureModel can play by short animation
name ("Idle", "Walk", ...).

Conventions
- Units are metres. The character stands on Z=0 and faces -Y (Blender front),
  which is +Z in glTF/Godot: what scripts/enemy/enemy.gd expects.
- Flat shading and solid colour materials, matching the Quaternius-style
  models already in the game. Material names are the keys Godot tint tables
  use (story.mjs `tint: { MaterialName: '=#hex' }`).
- Angles in key poses are degrees, in each bone's local space (euler XYZ).

Usage (inside a generator script):
    import sys; sys.path.insert(0, "<skill>/scripts"); import lowpoly as lp
    lp.reset()
    skin = lp.mat("Skin", "#6f9a3c")
    lp.part("sphere", "head", (0, 0, 1.0), (0.3, 0.28, 0.3), mat=skin, bone="head")
    arm = lp.rig([("root", (0,0,0), (0,0,0.3), None), ...])
    body = lp.bind(arm)
    lp.anim(arm, "Idle", 48, {0: {...}, 24: {...}, 48: {...}})
    lp.export_glb("/abs/path/model.glb")
    lp.preview("/abs/path/preview.png")
"""

import math
import os
import sys

import bpy
import mathutils

FPS = 24
_parts = []


# --- scene -------------------------------------------------------------------

def reset():
    """Empty scene with sane units and frame rate."""
    global _parts
    _parts = []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.unit_settings.system = "METRIC"


def hex_color(h):
    h = h.lstrip("#")
    srgb = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    # Principled base colour is linear.
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    return (lin[0], lin[1], lin[2], 1.0)


def mat(name, hex_value, roughness=0.85, metallic=0.0, emission=None, strength=1.0):
    """Solid-colour Principled material (exports cleanly to glTF)."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_color(hex_value)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission:
        bsdf.inputs["Emission Color"].default_value = hex_color(emission)
        bsdf.inputs["Emission Strength"].default_value = strength
    m.diffuse_color = hex_color(hex_value)  # viewport / workbench colour
    return m


# --- parts -------------------------------------------------------------------

def part(kind, name, loc, scale=(1, 1, 1), rot=(0, 0, 0), mat=None, bone=None,
         segments=8, rings=6, depth=1.0, radius=0.5, radius2=0.0, smooth=False, subdiv=0):
    """Add a primitive part, bake its transform, colour it and tag its bone.

    kind: sphere | ico | cube | cylinder | cone | torus
    Sizes: sphere/ico `scale` = the three radii; cube `scale` = full extents;
    cylinder/cone use `radius`/`depth` (cone: radius at the base, radius2 at
    the tip, pointing +Z before rotation, so a tapered limb is a cone);
    torus uses radius (major) and radius2 (minor).
    rot is in degrees (XYZ euler) and applied after scale.
    smooth=True shades smooth; subdiv=N applies N levels of Subdivision Surface
    (use 1-2 for the anime style; keep 0 for faceted low-poly).
    """
    ops = bpy.ops.mesh
    if kind == "sphere":
        ops.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1.0)
    elif kind == "ico":
        ops.primitive_ico_sphere_add(subdivisions=1, radius=1.0)
    elif kind == "torus":
        ops.primitive_torus_add(major_radius=radius, minor_radius=radius2 or radius * 0.15,
                                major_segments=segments * 2, minor_segments=4)
    elif kind == "cube":
        ops.primitive_cube_add(size=1.0)
    elif kind == "cylinder":
        ops.primitive_cylinder_add(vertices=segments, radius=radius, depth=depth)
    elif kind == "cone":
        ops.primitive_cone_add(vertices=segments, radius1=radius, radius2=radius2, depth=depth)
    else:
        raise ValueError("unknown part kind " + kind)
    obj = bpy.context.active_object
    obj.name = name
    obj.location = loc
    obj.scale = scale
    obj.rotation_euler = [math.radians(a) for a in rot]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    _finish(obj, smooth, subdiv)
    if mat is not None:
        obj.data.materials.append(mat)
    obj["bone"] = bone or ""
    _parts.append(obj)
    return obj


def _select_only(obj):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def _apply_mod(obj, mod):
    _select_only(obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def _finish(obj, smooth, subdiv):
    if subdiv:
        mod = obj.modifiers.new("Subdiv", "SUBSURF")
        mod.levels = subdiv
        mod.render_levels = subdiv
        _apply_mod(obj, mod)
    for poly in obj.data.polygons:
        poly.use_smooth = bool(smooth)


def limb(name, a, b, r_a, r_b, mat=None, bone=None, segments=10, smooth=True, subdiv=0):
    """Tapered cone from point a (radius r_a) to point b (radius r_b)."""
    a = mathutils.Vector(a)
    b = mathutils.Vector(b)
    d = b - a
    obj = part("cone", name, (0, 0, 0), radius=r_a, radius2=r_b, depth=d.length,
               mat=mat, bone=bone, segments=segments, smooth=smooth, subdiv=subdiv)
    q = mathutils.Vector((0, 0, 1)).rotation_difference(d.normalized())
    m = mathutils.Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4()
    obj.data.transform(m)
    obj.data.update()
    return obj


def skin(name, objs, mat, voxel=0.008, smooth_iter=6, smooth_factor=0.5, tris=6000):
    """Fuse overlapping parts into ONE organic, smooth-shaded skin.

    Voxel remesh unions the parts (no seams at neck, shoulders, hips), a smooth
    pass rounds the junctions into anime-style curves, and a decimate brings it
    to roughly `tris` triangles. The skin is weighted to the rig automatically
    in bind() (bone heat), so it bends smoothly instead of rigidly.
    """
    for o in objs:
        if o in _parts:
            _parts.remove(o)
    _select_only(objs[0])
    for o in objs[1:]:
        o.select_set(True)
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    rm = obj.modifiers.new("Remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel
    rm.adaptivity = 0.0
    _apply_mod(obj, rm)
    if smooth_iter:
        sm = obj.modifiers.new("Smooth", "SMOOTH")
        sm.factor = smooth_factor
        sm.iterations = smooth_iter
        _apply_mod(obj, sm)
    current = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if tris and current > tris:
        dec = obj.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = tris / current
        _apply_mod(obj, dec)
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    obj["bone"] = ""
    obj["auto"] = 1
    _parts.append(obj)
    return obj


def sculta_asset(species, out_glb):
    """Build (or reuse) a Sculta-modelled GLB from asset-src/citizens/sculta.

    The Sculta scripts are the modelling source of truth. The GLB is rebuilt
    when it is missing or older than any builder file.
    """
    import subprocess
    builder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "citizens", "sculta")
    srcs = [os.path.join(builder, n) for n in os.listdir(builder) if n.endswith(".py")]
    stale = (not os.path.exists(out_glb) or
             os.path.getmtime(out_glb) < max(os.path.getmtime(s) for s in srcs))
    if stale:
        subprocess.run(["python3", os.path.join(builder, "anatomy.py"), species], check=True)
    return out_glb


def import_sculta(path, rigid=None, auto=("Skin",), exclude=None):
    """Import a Sculta GLB as parts.

    rigid: {object name: bone} parts bound to one bone (eyes).
    auto:  names that get automatic (bone heat) weights in bind().
    Every other part copies weights from the first auto part (clothes, hair,
    nails, lips), so it follows the skin it sits on.
    exclude: {object name: [bone, ...]} skin dominated by these bones is ignored
    when that part copies weights (a tunic skirt must not follow the hands).
    """
    rigid = rigid or {}
    exclude = exclude or {}
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(path))
    new = [o for o in bpy.data.objects if o not in before]
    out = {}
    for o in new:
        if o.type != "MESH":
            continue
        _select_only(o)
        if o.data.users > 1:
            # Sculta instances mirrored copies of one mesh; give each part its
            # own data so its transform can be applied.
            o.data = o.data.copy()
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if o.name in rigid:
            o["bone"] = rigid[o.name]
        elif o.name in auto:
            # Sculta's boolean seams leave near-duplicate vertices; bone heat
            # fails to solve on them, so weld them first.
            import bmesh
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
            bm.to_mesh(o.data)
            bm.free()
            o["bone"] = ""
            o["auto"] = 1
        else:
            o["bone"] = ""
            o["transfer"] = 1
            o["exclude"] = ",".join(exclude.get(o.name, []))
        _parts.append(o)
        out[o.name] = o
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    return out


def _transfer_weights(src, dst):
    _select_only(dst)
    mod = dst.modifiers.new("WeightTransfer", "DATA_TRANSFER")
    mod.object = src
    mod.use_vert_data = True
    mod.data_types_verts = {"VGROUP_WEIGHTS"}
    mod.vert_mapping = "POLYINTERP_NEAREST"
    mod.layers_vgroup_select_src = "ALL"
    mod.layers_vgroup_select_dst = "NAME"
    bpy.ops.object.datalayout_transfer(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def _proxy_weights(arm, obj, voxel=0.012):
    """Bone heat on a coarse voxel proxy, then copied to obj (fallback when
    heat weighting fails on a dense mesh)."""
    proxy = obj.copy()
    proxy.data = obj.data.copy()
    bpy.context.scene.collection.objects.link(proxy)
    rm = proxy.modifiers.new("Remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel
    _apply_mod(proxy, rm)
    _select_only(proxy)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    if not proxy.vertex_groups:
        raise RuntimeError("automatic weights failed on proxy for " + obj.name)
    for mod in list(proxy.modifiers):
        proxy.modifiers.remove(mod)
    proxy.parent = None
    _transfer_weights(proxy, obj)
    bpy.data.objects.remove(proxy)


def ellipsoid_point(center, radii, direction):
    """Point on an ellipsoid surface along `direction` from its centre (for
    seating eyes, buttons and studs exactly on a curved surface)."""
    c = mathutils.Vector(center)
    d = mathutils.Vector(direction).normalized()
    k = 1.0 / math.sqrt(sum((d[i] / radii[i]) ** 2 for i in range(3)))
    return c + d * k


def mirror(obj, name=None, bone=None):
    """Duplicate a part mirrored across X (left <-> right)."""
    dup = obj.copy()
    dup.data = obj.data.copy()
    dup.name = name or obj.name.replace("_L", "_R")
    bpy.context.collection.objects.link(dup)
    dup.scale = (-1, 1, 1)
    bpy.context.view_layer.objects.active = dup
    for o in bpy.context.selected_objects:
        o.select_set(False)
    dup.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    # Negative scale flips normals; fix them.
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    b = bone or obj["bone"]
    if b.endswith("_L"):
        b = b[:-2] + "_R"
    dup["bone"] = b
    _parts.append(dup)
    return dup


def deform(obj, fn):
    """Move every vertex of a part: fn(Vector) -> Vector (world space)."""
    for v in obj.data.vertices:
        v.co = fn(v.co.copy())
    obj.data.update()


# --- rig ---------------------------------------------------------------------

def rig(bones, name="Armature"):
    """bones: [(name, head, tail, parent_or_None), ...] in world metres."""
    data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for bname, head, tail, parent in bones:
        eb = data.edit_bones.new(bname)
        eb.head = head
        eb.tail = tail
        eb.roll = 0.0
        if parent:
            eb.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
    return arm


def bind(arm, name="Body"):
    """Join all parts into one skinned mesh.

    Parts tagged with a bone are rigidly weighted to it; skins made by skin()
    get automatic (bone heat) weights so they deform smoothly.
    """
    for obj in [p for p in _parts if p.get("auto")]:
        _select_only(obj)
        arm.select_set(True)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        for mod in list(obj.modifiers):
            obj.modifiers.remove(mod)
        obj.parent = None
        if not obj.vertex_groups or not any(v.groups for v in obj.data.vertices[:2000]):
            for vg in list(obj.vertex_groups):
                obj.vertex_groups.remove(vg)
            print("bone heat failed on %s, using a voxel proxy" % obj.name)
            _proxy_weights(arm, obj)
    # parts that follow the skin they sit on (clothes, hair, nails, lips)
    source = next((p for p in _parts if p.get("auto")), None)
    for obj in [p for p in _parts if p.get("transfer")]:
        if source is None:
            raise RuntimeError("weight transfer needs an auto-weighted skin")
        skip = [b for b in obj.get("exclude", "").split(",") if b]
        if not skip:
            _transfer_weights(source, obj)
            continue
        tmp = source.copy()
        tmp.data = source.data.copy()
        bpy.context.scene.collection.objects.link(tmp)
        names = {vg.index: vg.name for vg in tmp.vertex_groups}
        drop = []
        for v in tmp.data.vertices:
            if v.groups:
                top = max(v.groups, key=lambda g: g.weight)
                if names[top.group] in skip:
                    drop.append(v)
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(tmp.data)
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.verts[v.index] for v in drop], context="VERTS")
        bm.to_mesh(tmp.data)
        bm.free()
        _transfer_weights(tmp, obj)
        bpy.data.objects.remove(tmp)
        # whatever partial arm influence survived the transfer, drop it
        for vg in list(obj.vertex_groups):
            if vg.name in skip:
                obj.vertex_groups.remove(vg)
        _select_only(obj)
        bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for obj in _parts:
        if obj.get("auto") or obj.get("transfer"):
            obj.select_set(True)
            continue
        bone = obj["bone"] or arm.data.bones[0].name
        vg = obj.vertex_groups.new(name=bone)
        vg.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
        obj.select_set(True)
    bpy.context.view_layer.objects.active = _parts[0]
    bpy.ops.object.join()
    body = bpy.context.active_object
    body.name = name
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    body.parent = arm
    return body


# --- animation ---------------------------------------------------------------

def anim(arm, name, length, keys, loop=True, interpolation="BEZIER"):
    """Create one action from key poses and stash it as an NLA track.

    keys: {frame: {bone: (rx, ry, rz) | {"rot": (..), "loc": (..)}}}
    Bones absent from a key are reset to rest pose at that frame, so every
    action is self-contained. With loop=True the first key is copied to
    `length` so the cycle closes seamlessly.
    """
    if loop and length not in keys:
        keys = dict(keys)
        keys[length] = keys[min(keys)]
    arm.animation_data_create()
    arm.animation_data.action = None
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    arm.animation_data.action = action
    all_bones = [pb.name for pb in arm.pose.bones]
    for frame in sorted(keys):
        pose = keys[frame]
        for bname in all_bones:
            pb = arm.pose.bones[bname]
            spec = pose.get(bname, (0, 0, 0))
            if isinstance(spec, dict):
                rot = spec.get("rot", (0, 0, 0))
                loc = spec.get("loc", (0, 0, 0))
            else:
                rot, loc = spec, (0, 0, 0)
            pb.rotation_euler = [math.radians(a) for a in rot]
            pb.location = loc
            pb.keyframe_insert("rotation_euler", frame=frame)
            pb.keyframe_insert("location", frame=frame)
    _set_interpolation(action, interpolation)
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0, action)
    arm.animation_data.action = None
    return action


def _set_interpolation(action, mode):
    curves = []
    try:  # Blender 4.4+ layered (slotted) actions
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    curves.extend(bag.fcurves)
    except AttributeError:
        pass
    if not curves and hasattr(action, "fcurves"):
        curves = list(action.fcurves)
    for fc in curves:
        for kp in fc.keyframe_points:
            kp.interpolation = mode


# --- output ------------------------------------------------------------------

def export_glb(path):
    """One GLB with every NLA track as a named animation."""
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_animation_mode="NLA_TRACKS",
        export_apply=True,
        export_yup=True,
        export_skins=True,
        export_morph=False,
    )


def preview(path, pose_action=None, frame=0, size=640):
    """Render front, 3/4 and side views side by side into one PNG (Workbench)."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "MATERIAL"
    shading.show_cavity = False
    shading.show_object_outline = True
    shading.show_specular_highlight = True
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.film_transparent = False
    scene.world = scene.world or bpy.data.worlds.new("World")
    arm = next((o for o in scene.objects if o.type == "ARMATURE"), None)
    if arm is not None and pose_action:
        arm.animation_data.action = bpy.data.actions[pose_action]
        _assign_slot(arm)
    scene.frame_set(frame)

    meshes = [o for o in scene.objects if o.type == "MESH"]
    depsgraph = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in meshes:
        ev = o.evaluated_get(depsgraph)
        pts.extend(ev.matrix_world @ v.co for v in ev.data.vertices)
    lo = mathutils.Vector([min(p[i] for p in pts) for i in range(3)])
    hi = mathutils.Vector([max(p[i] for p in pts) for i in range(3)])
    center = (lo + hi) / 2
    extent = max(hi - lo)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = extent * 1.25
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    import os
    base, ext = os.path.splitext(path)
    shots = []
    for i, yaw in enumerate((0, 35, 90)):
        a = math.radians(yaw)
        d = extent * 3
        cam.location = center + mathutils.Vector((math.sin(a) * d, -math.cos(a) * d, extent * 0.35))
        direction = center - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        shot = "%s_%d%s" % (base, i, ext)
        scene.render.filepath = shot
        bpy.ops.render.render(write_still=True)
        shots.append(shot)
    bpy.data.objects.remove(cam)
    _stitch(shots, path)
    if arm is not None:
        arm.animation_data.action = None
    return path


def _assign_slot(arm):
    ad = arm.animation_data
    if hasattr(ad, "action_slot") and ad.action and hasattr(ad.action, "slots"):
        if ad.action_slot is None and len(ad.action.slots):
            ad.action_slot = ad.action.slots[0]


def _stitch(shots, out):
    images = [bpy.data.images.load(s) for s in shots]
    w, h = images[0].size
    canvas = bpy.data.images.new("sheet", w * len(images), h)
    px = [0.0] * (w * len(images) * h * 4)
    for k, img in enumerate(images):
        src = list(img.pixels)
        for y in range(h):
            row = src[y * w * 4:(y + 1) * w * 4]
            start = (y * w * len(images) + k * w) * 4
            px[start:start + w * 4] = row
    canvas.pixels = px
    canvas.filepath_raw = out
    canvas.file_format = "PNG"
    canvas.save()
    import os
    for s in shots:
        os.remove(s)


def save_blend(path):
    """Save the current scene as a .blend source next to the export (ASSET_PIPELINE.md §4)."""
    import os as _os
    path = _os.path.abspath(path)
    _os.makedirs(_os.path.dirname(path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=path, check_existing=False, compress=True)
    print("SAVED_BLEND", path)


# --- shared CLI for simple generators ------------------------------------------

def cli(category, name):
    """Parse `-- [out.glb] [preview.png] [--blend path]` and return
    (out, preview, blend) with the standard defaults for <category>/<name>."""
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    blend, args, i = None, [], 0
    while i < len(raw):
        a = raw[i]
        if a == "--blend":
            i += 1
            blend = raw[i]
        elif a.startswith("--blend="):
            blend = a.split("=", 1)[1]
        else:
            args.append(a)
        i += 1
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.abspath(args[0] if args else os.path.join(
        here, "..", "..", "assets", "models", category, name + ".glb"))
    preview_path = os.path.abspath(args[1]) if len(args) > 1 else None
    blend_path = os.path.abspath(blend) if blend else os.path.join(
        here, "..", "blend", category, name + ".blend")
    return out, preview_path, blend_path


def tri_count():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        ev = obj.evaluated_get(depsgraph)
        mesh = ev.to_mesh()
        mesh.calc_loop_triangles()
        total += len(mesh.loop_triangles)
        ev.to_mesh_clear()
    return total


def finish(out, preview_path, blend_path):
    """Save the .blend, export the .glb, print the EXPORTED line, preview."""
    os.makedirs(os.path.dirname(out), exist_ok=True)
    save_blend(blend_path)
    export_glb(out)
    print("EXPORTED", out, "tris=%d" % tri_count())
    if preview_path:
        preview(preview_path)
