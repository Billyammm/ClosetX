"""Save a .blend holding only the try-on template. Usage: see ../SKILL.md (args: garment.glb output.blend)."""
import os
import sys

import bpy

SRC, OUT = (os.path.abspath(a) for a in sys.argv[sys.argv.index("--") + 1:])
PARTS = {"ShirtRig", "Body_Occluder", "Shirt_Blank"}

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
rig = bpy.data.objects["ShirtRig"]
for bone in rig.pose.bones:
    bone.custom_shape = None  # the importer's Icosphere
for o in list(bpy.data.objects):
    if o.name not in PARTS:
        bpy.data.objects.remove(o)
for c in list(bpy.data.collections):
    if not c.all_objects:
        bpy.data.collections.remove(c)
rig.show_in_front = True
bpy.data.objects["Body_Occluder"].display_type = "WIRE"
bpy.data.orphans_purge(do_recursive=True)
bpy.ops.file.pack_all()
assert {o.name for o in bpy.data.objects} == PARTS
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print("SAVED", OUT)
