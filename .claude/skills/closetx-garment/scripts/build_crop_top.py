"""Build crop_top.glb from shirt.glb. Usage: see ../SKILL.md (args: source.glb output.glb)."""
import sys

import bmesh
import bpy
from mathutils import Vector

SRC, OUT = sys.argv[sys.argv.index("--") + 1:]

# Heights are shirt.glb edge loops, in metres.
HEM_TOP = 0.94      # top loop of the finished hem that moves up
JOIN = 1.185        # torso loop the hem joins
BELOW_JOIN = 1.16   # loop just under JOIN; its texture goes on the row above the hem
TAPER_TOP = 1.30
TAPER, LONGER, SLEEVE = 0.05, 0.06, 0.042
SHOULDER_LIFT, SHOULDER_RADIUS = 0.005, 0.05  # keeps XL skin covered with arms raised


def smooth(a, b, x):
    t = max(0, min(1, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
shirt = bpy.data.objects["Shirt_Blank"]
mesh = shirt.data
if mesh.has_custom_normals:
    bpy.context.view_layer.objects.active = shirt
    bpy.ops.mesh.customdata_custom_splitnormals_clear()

bm = bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
shapes = bm.verts.layers.shape
keys = [k for k in shapes.keys() if k != "Basis"]
weights = bm.verts.layers.deform.active
uv = bm.loops.layers.uv.active
group = {g.name: g.index for g in shirt.vertex_groups}


def ring(z):
    found = [v for v in bm.verts if abs(v.co.z - z) < .0008]
    assert len(found) == 128, f"expected a 128-point loop at z={z}, found {len(found)}"
    return found


def extent(points):
    return max(v.co.x for v in points), max(v.co.y for v in points)


hem_ring, join_ring = ring(HEM_TOP), ring(JOIN)
ring_size = {}


def column(v):
    """The JOIN point above/below v. Rings are scaled to match: layers are only 2.5 mm apart."""
    z = round(v.co.z, 2)
    if z not in ring_size:
        ring_size[z] = extent(ring(v.co.z))
    (w, d), (jw, jd) = ring_size[z], extent(join_ring)
    return min(join_ring, key=lambda j: (v.co.x * jw / w - j.co.x) ** 2 + (v.co.y * jd / d - j.co.y) ** 2)


# The row above the hem takes the texture of the cloth that sat just below JOIN.
strip = {}
for f in bm.faces:
    if all(BELOW_JOIN - .002 < v.co.z < JOIN + .002 for v in f.verts):
        corners = [(column(l.vert), l.vert in join_ring, l[uv].uv.copy()) for l in f.loops]
        patch = strip.setdefault(frozenset(c[0] for c in corners), {})
        for col, top, coord in corners:
            patch[(col, top)] = coord
for f in bm.faces:
    in_row = all(v in hem_ring or .9195 < v.co.z < .9208 for v in f.verts)
    if in_row and any(v in hem_ring for v in f.verts):
        cols = {l: column(l.vert) for l in f.loops}
        patch = strip[frozenset(cols.values())]
        assert len(patch) == 4
        for l, col in cols.items():
            drop = 0 if l.vert in hem_ring else (HEM_TOP - l.vert.co.z) / (JOIN - BELOW_JOIN)
            l[uv].uv = patch[(col, True)].lerp(patch[(col, False)], drop)

# Remove the middle band and slide the finished hem up to JOIN.
bmesh.ops.delete(bm, context="VERTS",
                 geom=[v for v in bm.verts if HEM_TOP + .002 <= v.co.z <= JOIN - .002])
(hem_w, hem_d), (join_w, join_d) = extent(hem_ring), extent(join_ring)
rx, ry = join_w / hem_w, join_d / hem_d
hem = [v for v in bm.verts if v.co.z < HEM_TOP + .002]
delta = {v: {k: v[shapes[k]] - v.co for k in keys} for v in bm.verts}


def gap(v, j):
    return ((v.co.x * rx - j.co.x) ** 2 + (v.co.y * ry - j.co.y) ** 2) ** .5


near = {v: min(join_ring, key=lambda j: gap(v, j)) for v in hem}
assert len({near[v] for v in hem_ring}) == 128 and max(gap(v, near[v]) for v in hem_ring) < .002
for v in hem:
    target = near[v]
    delta[v] = {k: delta[target][k].copy() for k in keys}
    copied = dict(target[weights].items())
    v[weights].clear()
    for g, w in copied.items():
        v[weights][g] = w
for v in hem:
    if v in hem_ring:
        v.co = near[v].co.copy()
    else:
        v.co = Vector((v.co.x * rx, v.co.y * ry, v.co.z + JOIN - HEM_TOP))

# Taper the torso, rescale Longer to the new length, shorten the sleeves, lift the shoulder tops.
bottom = min(v.co.z for v in bm.verts)
for v in bm.verts:
    low = smooth(0, 1, (TAPER_TOP - v.co.z) / (TAPER_TOP - bottom))
    arm = sum(v[weights].get(group[n], 0) for n in ("UpperArm.L", "UpperArm.R"))
    if low > 0 and arm < .05:
        v.co.x *= 1 - TAPER * low
        v.co.y *= 1 - TAPER * low
    delta[v]["Longer"] = Vector((0, 0, -LONGER * low))
    side = 1 if v.co.x > 0 else -1
    along = Vector((.188 * side, 0, -.207)).normalized()
    t = (v.co - Vector((.21 * side, 0, 1.43))).dot(along)
    v.co -= along * SLEEVE * smooth(.05, .20, t) * smooth(.25, .85, arm)
    near_top = 1 - (v.co - Vector((.238 * side, 0, 1.443))).length / SHOULDER_RADIUS
    v.co += Vector((.5 * side, 0, .866)) * SHOULDER_LIFT * smooth(0, 1, near_top)

for v in bm.verts:
    v[shapes["Basis"]] = v.co
    for k in keys:
        v[shapes[k]] = v.co + delta[v][k]
join_z = join_ring[0].co.z
bmesh.ops.remove_doubles(bm, dist=1e-4, verts=[v for v in bm.verts if abs(v.co.z - join_z) < .002])
for f in bm.faces:
    f.smooth = True
bm.to_mesh(mesh)
bm.free()

bpy.ops.object.select_all(action="DESELECT")
for name in ("Shirt_Blank", "Body_Occluder", "ShirtRig"):
    bpy.data.objects[name].select_set(True)
bpy.ops.export_scene.gltf(
    filepath=OUT, export_format="GLB", use_selection=True, export_animations=False,
    export_image_format="JPEG", export_image_quality=90,
    export_skins=True, export_morph=True, export_morph_normal=True)
print("BUILT", OUT, len(mesh.vertices), "points, hem at", round(min(v.co.z for v in mesh.vertices), 3))
