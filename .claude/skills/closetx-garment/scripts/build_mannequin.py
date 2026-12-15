"""Build the woman mannequin on ShirtRig from the CC0 base mesh. Usage: see ../SKILL.md
(args: human_base_meshes_bundle.blend output_path_without_extension).

Source: "Body Female - Realistic" by Dan Ulrich, Blender Human Base Meshes 1.4.1, CC0.
Only its proportions are kept: the torso is the convex outline of its cross-sections and the
head is a plain egg, so the result is a featureless shop form."""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from check_garment import KEYS, SIZES, TRYON  # noqa: E402
from fit import copy_bones  # noqa: E402

SOURCE, OUT = (os.path.abspath(a) for a in sys.argv[sys.argv.index("--") + 1:])
GLB, BLEND = OUT + ".glb", OUT + ".blend"
NAME = "Woman_Mannequin"
SCALE, SHIFT_Y = 1.07, .030  # base body to ShirtRig height; centres the torso on the rig
BOTTOM = .80  # closed cut below the hips, under every top's hem
TARGET = {"bust": (1.284, 92), "waist": (1.124, 74), "hips": (.860, 98)}  # height m, size M girth cm
GROWTH = {"bust": 36, "waist": 36, "hips": 34, "arm": 11.5}  # cm of girth per unit of shape key
ARM_GIRTH = 28  # cm, upper arm, size M
TRIANGLES = 10000
ARM_FULL = .18  # m along the upper arm bone where skin follows only the arm
M = dict(zip(KEYS, SIZES["M"]))
# Base arm centreline from armpit to fingertip (m, before SCALE), with the elbow and wrist rows.
ARM = np.array([(.185, .022, 1.200), (.200, .026, 1.163), (.218, .030, 1.113), (.238, .030, 1.055),
                (.262, .021, 1.005), (.281, .011, .971), (.296, .003, .946), (.311, -.005, .921),
                (.327, -.016, .893), (.344, -.030, .860), (.362, -.046, .822), (.383, -.062, .780),
                (.403, -.074, .735), (.416, -.080, .690)])
ELBOW, WRIST = 3, 9
CUT = 1  # row where the base arm is free of the torso
SHOULDER, BONE_ELBOW, BONE_WRIST = ((.184, .004, 1.390), (.398, 0, 1.223), (.573, 0, 1.030))


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def girth(points):
    """Tape measure: length of the convex outline, in cm."""
    points = sorted(map(tuple, points))

    def half(seq):
        line = []
        for q in seq:
            while len(line) > 1 and ((line[-1][0] - line[-2][0]) * (q[1] - line[-2][1])
                                     <= (line[-1][1] - line[-2][1]) * (q[0] - line[-2][0])):
                line.pop()
            line.append(q)
        return line[:-1]
    ring = np.array(half(points) + half(points[::-1]))
    return np.linalg.norm(ring - np.roll(ring, 1, 0), axis=1).sum() * 100


def section(points, faces, z):
    """Points where the surface crosses height z."""
    tri = points[faces]
    a = tri.reshape(-1, 3)
    b = np.roll(tri, -1, 1).reshape(-1, 3)
    hit = (a[:, 2] - z) * (b[:, 2] - z) < 0
    a, b = a[hit], b[hit]
    return a + (b - a) * ((z - a[:, 2]) / (b[:, 2] - a[:, 2]))[:, None]


def add_mesh(name, points, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p) for p in points], [], [tuple(f) for f in faces])
    o = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(o)
    return o


def loft(name, rings):
    """Closed surface through rings of equal length."""
    n, points = len(rings[0]), np.concatenate(rings)
    faces = [(r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i)
             for r in range(len(rings) - 1) for i in range(n)]
    faces += [tuple(range(n))[::-1], tuple(range(len(points) - n, len(points)))]
    return add_mesh(name, points, faces)


def apply_modifier(o, kind, **options):
    bpy.context.view_layer.objects.active = o
    modifier = o.modifiers.new("m", kind)
    for k, v in options.items():
        setattr(modifier, k, v)
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def coords(mesh):
    out = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", out)
    return out.reshape(-1, 3)


def triangles(mesh):
    mesh.calc_loop_triangles()
    return np.array([t.vertices for t in mesh.loop_triangles])


def relax(o, amount, rounds):
    """Smooth each vertex towards its neighbours by amount, with a shrink-back step (Taubin)."""
    p, mesh = coords(o.data), o.data
    edges = np.array([e.vertices for e in mesh.edges])
    degree = np.bincount(edges.ravel(), minlength=len(p))[:, None]
    weight = amount(p)[:, None]
    for _ in range(rounds):
        for step in (.6, -.61):
            total = np.zeros_like(p)
            np.add.at(total, edges[:, 0], p[edges[:, 1]])
            np.add.at(total, edges[:, 1], p[edges[:, 0]])
            p += step * weight * (total / degree - p)
    mesh.vertices.foreach_set("co", p.ravel())
    mesh.update()


# 1. Parts ---------------------------------------------------------------------------------------
def torso(points, faces, factors):
    """Convex outlines of the base body, sized by factors at the three tape heights."""
    turn = np.linspace(0, 2 * math.pi, 96, endpoint=False)
    ways = np.stack([np.cos(turn), np.sin(turn)], 1)
    heights = np.arange(BOTTOM, 1.512, .006)
    reach, middle = [], []
    for z in heights:
        cut = section(points, faces, z)
        side = np.interp(z, [.93, 1.00, 1.09, 1.20, 1.25, 1.36, 1.40], [.205, .150, .137, .140, .158, .200, .200])
        ring = cut[np.abs(cut[:, 0]) < side][:, :2]
        ring = np.concatenate([ring, ring * (-1, 1)])
        c = (0, (ring[:, 1].min() + ring[:, 1].max()) / 2)
        middle.append(c[1])
        reach.append(((ring - c) @ ways.T).max(0))
    reach, middle = np.array(reach), np.array(middle)
    kernel = np.exp(-.5 * (np.arange(-9, 10) / 3.5) ** 2)
    kernel /= kernel.sum()

    def soften(a):
        padded = np.pad(a, [(9, 9)] + [(0, 0)] * (a.ndim - 1), "edge")
        return np.apply_along_axis(lambda c: np.convolve(c, kernel, "valid"), 0, padded)
    around = np.arange(96)
    wrap = np.exp(-.5 * (np.minimum(around, 96 - around) / 4.5) ** 2)  # rounds the outline's flat sides
    reach = np.fft.ifft(np.fft.fft(soften(reach), axis=1) * np.fft.fft(wrap / wrap.sum()), axis=1).real
    middle = soften(middle)
    reach *= 1 - .45 * ease(1.45, 1.51, heights)[:, None]  # ends inside the neck
    at = sorted(zip([TARGET[k][0] for k in TARGET], [factors[k] for k in TARGET]))
    factor = np.interp(heights, [z for z, _ in at] + [1.385], [f for _, f in at] + [1])
    factor = soften(factor)
    slope = (np.roll(reach, -1, 1) - np.roll(reach, 1, 1)) / (2 * (turn[1] - turn[0]))
    normal = np.stack([-ways[:, 1], ways[:, 0]], 1)
    rings = []
    for z, r, s, c, f in zip(heights, reach, slope, middle, factor):
        outline = (r[:, None] * ways + s[:, None] * normal) * f + (0, c)
        rings.append(np.column_stack([outline, np.full(len(turn), z)]))
    for inset, drop in ((.965, .007), (.90, .012)):  # rounded lower edge
        centre = rings[0].mean(0)
        low = centre + (outline_at_bottom(rings, drop == .007) - centre) * inset
        low[:, 2] = BOTTOM - drop
        rings.insert(0, low)
    return loft("torso", rings)


def outline_at_bottom(rings, first):
    return rings[0] if first else rings[1]


def head():
    """Plain egg on a plain neck; no face, ears or hair."""
    turn = np.linspace(0, 2 * math.pi, 48, endpoint=False)
    neck = [np.column_stack([.054 * w * np.cos(turn), y + .056 * w * np.sin(turn), np.full(48, z)])
            for z, y, w in ((1.40, .030, .80), (1.46, .022, 1), (1.50, .014, .99),
                            (1.54, .008, 1), (1.58, .004, 1.02), (1.62, .004, .95))]
    egg = []
    for a in np.linspace(-math.pi / 2 + .05, math.pi / 2 - .05, 30):
        wide = math.cos(a) * (1 - .10 * (1 - math.sin(a)) * .5)
        egg.append(np.column_stack([.077 * wide * np.cos(turn),
                                    -.022 - .018 * max(0, -math.sin(a)) + .097 * wide * np.sin(turn),
                                    np.full(48, 1.640 + .122 * math.sin(a))]))
    return [loft("neck", neck), loft("egg", egg)]


def dense(line, n=400):
    """Evenly spaced, softened polyline with its arc length."""
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    t = np.linspace(0, s[-1], n)
    p = np.column_stack([np.interp(t, s, line[:, k]) for k in range(3)])
    for _ in range(300):
        p[1:-1] = (p[:-2] + 2 * p[1:-1] + p[2:]) / 4
    return t, p, s


def frame(p):
    along = unit(np.gradient(p, axis=0))
    side = unit(np.array([0, 1, 0]) - along * along[:, 1:2])
    return along, side, np.cross(along, side)


def arm(source, points, faces):
    """The base arm, moved from its own centreline to the ShirtRig arm bones."""
    t, line, rows = dense(ARM * SCALE + (0, SHIFT_Y, 0))
    along, side, up = frame(line)
    bone = [np.array(p) for p in (SHOULDER, BONE_ELBOW, BONE_WRIST)]
    upper = np.linalg.norm(bone[1] - bone[0])
    top = rows[ELBOW] - upper  # the shoulder's place on the base arm's scale
    hand = bone[2] + unit(bone[2] - bone[1]) * (rows[-1] - rows[WRIST])
    stops = np.array([top, rows[ELBOW], rows[WRIST], rows[-1]])
    to = np.column_stack([np.interp(t, stops, np.array([*bone, hand])[:, k]) for k in range(3)])
    for _ in range(300):
        to[1:-1] = (to[:-2] + 2 * to[1:-1] + to[2:]) / 4
    to_along, to_side, to_up = frame(to)

    bm = bmesh.new()
    bm.from_mesh(source)
    start = int(np.searchsorted(t, rows[CUT]))
    cut = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                                 plane_co=line[start], plane_no=-along[start], clear_outer=True)
    bmesh.ops.holes_fill(bm, edges=[e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)])
    seed = min(bm.verts, key=lambda v: (v.co - Vector(line[200])).length)
    part, stack = {seed}, [seed]
    while stack:
        for e in stack.pop().link_edges:
            for v in e.verts:
                if v not in part:
                    part.add(v)
                    stack.append(v)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in part], context="VERTS")
    assert all(e.is_manifold for e in bm.edges)
    at = np.array([v.co for v in bm.verts])
    near = np.argmin(np.linalg.norm(at[:, None] - line[None], axis=2), 1)
    d = at - line[near]
    end = ((at[:, None] - line[None, -1]) * along[-1]).sum(2)[:, 0].clip(0) * (near == len(t) - 1)
    first = section_girth(d, near, start, t, side, up)
    grow = 1 + (ARM_GIRTH / first - 1) * (1 - ease(rows[ELBOW] + .02, rows[WRIST], t[near]))
    a, b = (d * side[near]).sum(1) * grow, (d * up[near]).sum(1) * grow
    new = to[near] + to_side[near] * a[:, None] + to_up[near] * b[:, None] + to_along[near] * end[:, None]
    for v, p in zip(bm.verts, new):
        v.co = p
    mesh = bpy.data.meshes.new("arm")
    bm.to_mesh(mesh)
    bm.free()
    lower = bpy.data.objects.new("arm", mesh)
    bpy.context.scene.collection.objects.link(lower)

    # Plain upper arm and shoulder cap from the shoulder down into the base arm.
    turn = np.linspace(0, 2 * math.pi, 48, endpoint=False)
    r, rings = ARM_GIRTH / 100 / (2 * math.pi), []
    a0, a1 = np.array(SHOULDER), to[start]
    way = unit(a1 - a0)
    s, u = np.array([0, 1, 0.]), np.cross(way, [0, 1, 0.])
    length = np.linalg.norm(a1 - a0)
    for k in np.linspace(-.98, 0, 10):
        rings.append((a0 + way * r * 1.04 * k, r * 1.04 * math.sqrt(1 - k * k)))
    for k in np.linspace(.05, 1, 16):
        rings.append((a0 + way * length * k, r * (1.04 - .05 * ease(0, .8, k))))
    cap = loft("cap", [c + w * (np.cos(turn)[:, None] * s + np.sin(turn)[:, None] * u) for c, w in rings])
    return [lower, cap]


def section_girth(d, near, start, t, side, up):
    ring = (t[near] > t[start] + .01) & (t[near] < t[start] + .05)
    return girth(np.column_stack([(d[ring] * side[near[ring]]).sum(1), (d[ring] * up[near[ring]]).sum(1)]))


# 2. Assemble ------------------------------------------------------------------------------------
def assemble(source, points, faces, factors):
    parts = [torso(points, faces, factors), *head(), *arm(source, points, faces)]
    for o in parts[-2:]:
        other = o.copy()
        other.data = o.data.copy()
        bpy.context.scene.collection.objects.link(other)
        bm = bmesh.new()
        bm.from_mesh(other.data)
        for v in bm.verts:
            v.co.x *= -1
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(other.data)
        bm.free()
        parts.append(other)
    for o in parts:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(o.data)
        bm.free()
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    body = bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    body.name = body.data.name = NAME
    apply_modifier(body, "REMESH", mode="VOXEL", voxel_size=.0035)

    def blend(p):
        x, z = np.abs(p[:, 0]), p[:, 2]
        shoulder = np.exp(-(((x - .165) / .075) ** 2 + ((z - 1.36) / .10) ** 2))
        neck = np.exp(-(((z - 1.475) / .05) ** 2)) * (x < .16)
        jaw = np.exp(-(((z - 1.545) / .035) ** 2)) * (x < .16)
        joint = np.exp(-(((x - .310) / .045) ** 2)) * (z > 1.15)  # plain cap meets the base arm
        hand = ease(.52, .60, x) * .35
        rest = np.where(z < BOTTOM + .02, .1, .3)
        return np.clip(np.max([shoulder * 1.2, neck, jaw, joint, hand, rest], 0), 0, 1)
    relax(body, blend, 130)
    plain = body.modifiers.new("s", "SMOOTH")  # plain smoothing fills the armpit and neck creases
    plain.iterations, plain.factor = 300, .5
    group = body.vertex_groups.new(name="s")
    for i, w in enumerate(np.clip(blend(coords(body.data)) * 1.4 - .5, 0, 1)):
        if w:
            group.add([i], w, "REPLACE")
    plain.vertex_group = "s"
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.modifier_apply(modifier="s")
    body.vertex_groups.clear()
    return body


def tape(p, tri, arm_side):
    """Girths in cm with the arms left out."""
    out = {}
    for k, (z, _) in TARGET.items():
        ring = section(p, tri, z)
        out[k] = girth(ring[np.abs(ring[:, 0]) < arm_side[k]][:, :2])
    return out


# 3. Shape keys and weights ----------------------------------------------------------------------
def spread(mesh, w, rounds, fixed=None):
    """Average w over the surface; rows marked fixed keep their value."""
    edges = np.array([e.vertices for e in mesh.edges])
    degree = np.bincount(edges.ravel(), minlength=len(w))[:, None]
    for _ in range(rounds):
        total = np.zeros_like(w)
        np.add.at(total, edges[:, 0], w[edges[:, 1]])
        np.add.at(total, edges[:, 1], w[edges[:, 0]])
        softer = .5 * (w + total / degree)
        w = softer if fixed is None else np.where(fixed[:, None], w, softer)
    return w


def arm_part(mesh, p):
    """Share of the arm in each point (0 torso, 1 arm), place along the arm bone, offset from it."""
    x, head = np.abs(p[:, 0]), np.array((.21, 0, 1.43))
    way = unit(np.array(BONE_ELBOW) - head)
    out = np.column_stack([x, p[:, 1], p[:, 2]]) - head
    s = out @ way
    off = out - s[:, None] * way
    away = np.linalg.norm(off, axis=1)
    on = (x > .30) | ((s > ARM_FULL) & (away < .075))
    outside = ~on & ((away > .12) | (x < .095) | (s < -.09))
    share = spread(mesh, on.astype(float)[:, None], 600, on | outside)[:, 0]
    return share * share * (3 - 2 * share), s, off


def growth(mesh, p):
    """Movement of each point per unit of ChestWide, WaistWide and SleeveWide."""
    z, (bust, waist, hips) = p[:, 2], (TARGET[k] for k in ("bust", "waist", "hips"))
    is_arm, s, off = arm_part(mesh, p)
    centre_y = np.interp(z, [hips[0], waist[0], bust[0]], [.030, -.022, -.012])
    out = np.column_stack([p[:, 0], p[:, 1] - centre_y, np.zeros(len(p))])
    body = (1 - is_arm) * (1 - ease(1.29, 1.41, z))
    body = body[:, None]
    up = ease(waist[0] + .01, bust[0] - .02, z)
    chest = out * (GROWTH["bust"] / bust[1] * up)[:, None] * body
    low = np.interp(z, [hips[0], waist[0]], [GROWTH["hips"] / hips[1], GROWTH["waist"] / waist[1]])
    belly = out * (low * (1 - up))[:, None] * body
    radius = np.interp(s, [0, .28, .38, .47], [1, .85, .5, 0])
    sleeve = off * np.column_stack([np.sign(p[:, 0]), np.ones((len(p), 2))])
    sleeve = sleeve * (GROWTH["arm"] / ARM_GIRTH * radius * is_arm)[:, None]
    return {k: spread(mesh, v, 10) for k, v in (("ChestWide", chest), ("WaistWide", belly), ("SleeveWide", sleeve))}


def skin(body, rig, template):
    """Weights from Body_Occluder, softened over the surface, 4 bones at most."""
    old = template.data.shape_keys.key_blocks
    base = np.array([v.co for v in old["Basis"].data])
    shown = base + sum(M[k] * (np.array([v.co for v in old[k].data]) - base) for k in KEYS[:3])
    faces = [tuple(f.vertices) for f in template.data.polygons]
    tree = BVHTree.FromPolygons([tuple(p) for p in shown], faces)
    names = [g.name for g in template.vertex_groups]
    table = np.zeros((len(shown), len(names)))
    for v in template.data.vertices:
        for g in v.groups:
            table[v.index, g.group] = g.weight
    p = coords(body.data)
    weights = np.zeros((len(p), len(names)))
    for i, q in enumerate(p):
        near, _, f, _ = tree.find_nearest(Vector(q))
        corner = list(faces[f])
        share = 1 / (np.linalg.norm(shown[corner] - np.array(near), axis=1) + 1e-4)
        weights[i] = share @ table[corner] / share.sum()
    arms = [i for i, n in enumerate(names) if n.split(".")[0] in ("UpperArm", "Forearm", "Hand")]
    weights[:, arms] = 0  # the nearest point jumps between arm and side at the armpit, so set arms here
    for side, sign in (("L", 1), ("R", -1)):
        weights[np.ix_(p[:, 0] * sign < 0, [i for i, n in enumerate(names) if n == "Shoulder." + side])] = 0
    weights = spread(body.data, weights, 12)
    bare = weights.sum(1) < 1e-6  # far out on the arm, where no torso bone reaches
    weights[bare, names.index("Chest")] = 1
    weights /= weights.sum(1, keepdims=True)
    share, s, _ = arm_part(body.data, p)
    fore, hand = ease(.23, .33, s), ease(.50, .57, s)
    weights *= 1 - share[:, None]
    for side, sign in (("L", 1), ("R", -1)):
        mine = share * (p[:, 0] * sign > 0)
        for bone, w in (("UpperArm", 1 - fore), ("Forearm", fore - hand), ("Hand", hand)):
            weights[:, names.index(f"{bone}.{side}")] = mine * w
    weights[weights < np.sort(weights, 1)[:, -4:-3]] = 0
    weights[weights < .01] = 0
    weights /= weights.sum(1, keepdims=True)
    for k, name in enumerate(names):
        group = body.vertex_groups.new(name=name)
        for i in np.nonzero(weights[:, k])[0]:
            group.add([int(i)], weights[i, k], "REPLACE")
    body.parent = rig
    body.modifiers.new("Armature", "ARMATURE").object = rig


def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(TRYON, "shirt.glb"))
    with bpy.data.libraries.load(SOURCE) as (_, wanted):
        wanted.objects = ["GEO-body_female_realistic"]
    source = wanted.objects[0]
    assert source.asset_data is None or "CC0" in (source.asset_data.license or "CC0")
    mesh = source.data.copy()
    p = coords(mesh) * SCALE + (0, SHIFT_Y, 0)
    mesh.vertices.foreach_set("co", p.ravel())
    return mesh, p, triangles(mesh)


def main():
    source, points, faces = load()
    side = {"bust": .172, "waist": .16, "hips": .23}
    factors = {"bust": .92, "waist": 1.07, "hips": .96}
    for step in range(3):  # size the outline until the finished surface measures right
        body = assemble(source, points, faces, factors)
        now = tape(coords(body.data), triangles(body.data), side)
        print("SIZE pass", step, {k: round(v, 1) for k, v in now.items()})
        if step < 2:
            factors = {k: f * TARGET[k][1] / now[k] for k, f in factors.items()}
            bpy.data.objects.remove(body)
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    apply_modifier(body, "DECIMATE", ratio=TRIANGLES / len(triangles(body.data)))
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.beautify_fill(bm, faces=bm.faces, edges=bm.edges, method="ANGLE")  # no sliver triangles
    assert all(e.is_manifold for e in bm.edges), "the mannequin has holes"
    bm.to_mesh(body.data)
    bm.free()
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    p = coords(body.data)

    move = growth(body.data, p)
    basis = p - sum(M[k] * move[k] for k in move)
    body.data.vertices.foreach_set("co", basis.ravel())
    body.shape_key_add(name="Basis", from_mix=False)
    for k in move:
        key = body.shape_key_add(name=k, from_mix=False)
        key.data.foreach_set("co", (basis + move[k]).ravel())
        key.value = M[k]  # the files open at size M
    rig, template = bpy.data.objects["ShirtRig"], bpy.data.objects["Body_Occluder"]
    plain = body.data.copy()
    body.data.vertices.foreach_set("co", p.ravel())  # weights are matched on the size M shape
    skin(body, rig, template)
    body.data.vertices.foreach_set("co", basis.ravel())
    bpy.data.meshes.remove(plain)

    body.data.materials.clear()
    grey = bpy.data.materials.new("Mannequin_Mat")
    grey.use_nodes = True
    shader = next(n for n in grey.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (.62, .60, .58, 1)
    shader.inputs["Roughness"].default_value = .55
    body.data.materials.append(grey)
    body.data.shade_smooth()
    tri = triangles(body.data)
    for name, values in SIZES.items():
        shown = basis + sum(dict(zip(KEYS, values))[k] * move[k] for k in move)
        print("SIZE", name, {k: round(v, 1) for k, v in tape(shown, tri, side).items()})

    for bone in rig.pose.bones:
        bone.custom_shape = None  # the importer's Icosphere
    for o in list(bpy.data.objects):
        if o not in (rig, body):
            bpy.data.objects.remove(o)
    for c in list(bpy.data.collections):
        if not c.all_objects:
            bpy.data.collections.remove(c)
    bpy.data.orphans_purge(do_recursive=True)
    body.data.name = NAME
    for path in (GLB, BLEND):
        os.makedirs(os.path.dirname(path), exist_ok=True)
    rig.select_set(True)
    body.select_set(True)
    bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", use_selection=True, export_animations=False,
                              export_skins=True, export_morph=True, export_morph_normal=True)
    copy_bones(GLB)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=BLEND, compress=True)
    print("BUILT", len(body.data.vertices), "vertices", len(tri), "triangles", os.path.getsize(GLB), "bytes")


main()
