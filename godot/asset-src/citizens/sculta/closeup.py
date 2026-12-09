"""Close-up studio renders of a GLB (Blender, Workbench/Eevee).

blender -b -P closeup.py -- <in.glb> <out.png> <tx,ty,tz> <dist> [az1,az2,...] [elev]
Renders one tile per azimuth (degrees, 0 = from the front / -Y) and stitches them.
"""
import math
import os
import sys

import bpy
import mathutils

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
target = mathutils.Vector([float(v) for v in argv[2].split(",")])
dist = float(argv[3])
azs = [float(a) for a in (argv[4].split(",") if len(argv) > 4 else ["0", "40", "90"])]
elev = float(argv[5]) if len(argv) > 5 else 8.0

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(src))
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [
    e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
scene.render.resolution_x = 640
scene.render.resolution_y = 640
scene.view_settings.view_transform = "AgX" if "AgX" in [
    v.identifier for v in bpy.types.ColorManagedViewSettings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.57, 0.6, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
scene.world = world
for name, rot, energy in (("key", (50, 10, -35), 3.5), ("fill", (60, 0, 130), 1.2), ("rim", (20, 0, 180), 2.0)):
    ld = bpy.data.lights.new(name, "SUN")
    ld.energy = energy
    lo = bpy.data.objects.new(name, ld)
    lo.rotation_euler = [math.radians(a) for a in rot]
    scene.collection.objects.link(lo)
cam_data = bpy.data.cameras.new("cam")
cam_data.lens = 85
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

tiles = []
for i, az in enumerate(azs):
    a, e = math.radians(az), math.radians(elev)
    offset = mathutils.Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * dist
    cam.location = target + offset
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    path = out.replace(".png", "_%d.png" % i)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    tiles.append(path)

imgs = [bpy.data.images.load(p) for p in tiles]
w, h = imgs[0].size
sheet = bpy.data.images.new("sheet", w * len(imgs), h)
px = [0.0] * (w * len(imgs) * h * 4)
for k, im in enumerate(imgs):
    src_px = list(im.pixels)
    for y in range(h):
        row = src_px[y * w * 4:(y + 1) * w * 4]
        start = (y * w * len(imgs) + k * w) * 4
        px[start:start + w * 4] = row
sheet.pixels = px
sheet.filepath_raw = out
sheet.file_format = "PNG"
sheet.save()
for p in tiles:
    os.remove(p)
print("CLOSEUP", out)
