"""Fix the first shirt.glb once. Usage: see ../SKILL.md (args: original.glb output.glb).

The original is in Git: git show c8b47db:web/tryon/shirt.glb. Running this on a fixed shirt is refused.
"""
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from check_garment import Garment  # noqa: E402
from fit import LINING_UV, WELD, clear_skin, export, match_shoulder_weights, repair, spread_lining  # noqa: E402

SRC, OUT = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
shirt = bpy.data.objects["Shirt_Blank"]
mesh = shirt.data
collapsed = sum((loop.uv - Vector(LINING_UV)).length < 1e-4 for loop in mesh.uv_layers.active.data)
assert collapsed > 1000, "this shirt is already fixed"
if mesh.has_custom_normals:
    bpy.context.view_layer.objects.active = shirt
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
bm = bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
spread_lining(bm, bm.loops.layers.uv.active)
for f in bm.faces:
    f.smooth = True
bm.to_mesh(mesh)
bm.free()
match_shoulder_weights(Garment(), shirt)
clear_skin(shirt)
for name in ("Shirt_Normal", "Shirt_AO"):
    repair(bpy.data.images[name])
export(OUT)
print("BUILT", OUT, len(mesh.vertices), "points")
