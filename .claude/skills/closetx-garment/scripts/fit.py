"""Fixes shared by the garment builds: skin clearance, texture repair, lining UVs, export."""
import json
import os
import struct

import bpy
import numpy as np
from check_garment import KEYS, POSES, SIZES, TRYON, Garment
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

WELD = 1e-4
MATCH = 0.5  # share of the skin's shoulder weights; 1 crumples the shoulders, 0 folds them
CLEAR, SPREAD, MAX_PUSH = 0.0015, 0.045, 0.016  # fit pass: cloth-to-skin gap, blend radius, limit
LINING_UV, LINING_PATCH = (0.5, 0.18), 0.008  # plain patch in the shirt textures
# Corrupted blocks in the first shirt.glb's normal and AO maps: x0, y0, x1, y1 from the top left, 0-1.
DAMAGE = [(.155, .755, .200, .795), (.650, .768, .692, .803), (.785, .738, .840, .785),
          (.072, .668, .100, .692), (.418, .682, .444, .696), (.925, .240, .945, .252)]


def smooth(a, b, x):
    t = max(0, min(1, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def match_shoulder_weights(g, shirt):
    """Cloth that follows the arm less than the skin does sinks in when the arm lifts."""
    def named(o, v):
        return {o.vertex_groups[w.group].name: w.weight for w in v.groups}
    body = g.body.data
    faces = [tuple(p.vertices) for p in body.polygons]
    tree = BVHTree.FromPolygons([v.co for v in body.vertices], faces)
    skin = [named(g.body, v) for v in body.vertices]
    for v in shirt.data.vertices:
        x = abs(v.co.x)
        amount = smooth(.07, .13, x) * (1 - smooth(.28, .36, x)) * smooth(1.33, 1.39, v.co.z) * MATCH
        if not amount:
            continue
        near_point, _, face, _ = tree.find_nearest(v.co)
        corners = faces[face]
        share = [1 / ((body.vertices[i].co - near_point).length + 1e-4) for i in corners]
        mixed = {n: w * (1 - amount) for n, w in named(shirt, v).items()}
        for i, s in zip(corners, share):
            for n, w in skin[i].items():
                mixed[n] = mixed.get(n, 0) + amount * w * s / sum(share)
        best = sorted(mixed.items(), key=lambda item: -item[1])[:4]  # glTF skins use 4 bones
        for w in list(v.groups):
            shirt.vertex_groups[w.group].remove([v.index])
        for n, w in best:
            shirt.vertex_groups[n].add([v.index], w / sum(w for _, w in best), "REPLACE")


def ease_out(g, shirt, moves, low):
    """One pass: move cloth above low that touches the skin outward, blended over SPREAD."""
    mesh, need = shirt.data, {}
    top = [v.index for v in mesh.vertices if v.co.z > low and abs(v.co.x) < .30]
    names = {w.index: w.name for w in shirt.vertex_groups}
    for pose in POSES:
        if pose == "down":  # arms resting on the sides press on the cloth
            continue
        g.set_pose(pose)
        turn = {b.name: b.matrix @ b.bone.matrix_local.inverted() for b in g.rig.pose.bones}
        for size in SIZES:
            g.set_size(size)
            tree = BVHTree.FromPolygons(*g.posed(g.body))
            cloth, _ = g.posed(shirt)
            for i in top:
                q, normal, _, d = tree.find_nearest(cloth[i])
                d = d if (cloth[i] - q).dot(normal) >= 0 else -d
                if d >= CLEAR:
                    continue
                skin_matrix = Matrix(((0,) * 4,) * 4)
                for w in mesh.vertices[i].groups:
                    skin_matrix += turn[names[w.group]] * w.weight
                push = skin_matrix.to_3x3().inverted() @ (normal * (CLEAR - d))
                if push.length > need.get(i, Vector()).length:
                    need[i] = push
    if not need:
        return 0
    at = np.array([mesh.vertices[i].co for i in need])
    push = np.array(list(need.values()))
    size = np.linalg.norm(push, axis=1)
    push *= np.minimum(1, MAX_PUSH / size)[:, None]
    for i, v in enumerate(mesh.vertices):
        near_by = np.clip(1 - np.linalg.norm(at - np.array(v.co), axis=1) / SPREAD, 0, 1)
        near_by = near_by ** 2 * (3 - 2 * near_by)
        if near_by.max() == 0:
            continue
        way = Vector((push * near_by[:, None]).sum(0))
        if way.length:
            moves[i] += way.normalized() * (np.linalg.norm(push, axis=1) * near_by).max()
    return size.max()


def clear_skin(shirt, low=1.36):
    """Run ease_out on the garment in the scene until no cloth above low touches the skin."""
    mesh = shirt.data
    garment = Garment()
    original = {k.name: [p.co.copy() for p in k.data] for k in mesh.shape_keys.key_blocks}
    moves = [Vector() for _ in mesh.vertices]
    for step in range(6):
        worst = ease_out(garment, shirt, moves, low)
        print(f"FIT pass {step}: deepest contact {worst * 1000:.1f} mm, "
              f"largest move {max(m.length for m in moves) * 1000:.1f} mm")
        if not worst:
            break
        for k in mesh.shape_keys.key_blocks:
            k.data.foreach_set("co", [c for p, m in zip(original[k.name], moves) for c in p + m])
        mesh.vertices.foreach_set("co", [c for p, m in zip(original["Basis"], moves) for c in p + m])
        mesh.update()
    garment.set_pose("rest")
    for o in (garment.body, shirt):
        for k in KEYS:
            if k in garment.keys(o):
                o.data.shape_keys.key_blocks[k].value = 0


def spread_lining(bm, uv):
    """The lining's UVs sat on one point; spread them in their plain patch so tangents are defined."""
    for f in bm.faces:
        if all((l[uv].uv - Vector(LINING_UV)).length < .001 for l in f.loops):
            for l in f.loops:
                x, y, z = l.vert.co
                l[uv].uv = Vector(LINING_UV) + Vector((x + .5 * y, z - 1.33 + .2 * y)) * LINING_PATCH


def repair(image):
    """Refill the corrupted blocks from the cloth around them."""
    w, h = image.size
    pixels = np.empty(w * h * 4, np.float32)
    image.pixels.foreach_get(pixels)
    full = pixels.reshape(h, w, 4)[::-1]
    for x0, y0, x1, y1 in DAMAGE:
        box = full[int(y0 * h):int(y1 * h), int(x0 * w):int(x1 * w), :3]
        cloth = np.abs(box - full[2, 2, :3]).max(2) > .02  # the corner is empty background
        bad = np.zeros(cloth.shape, bool)
        limit = .10 if "Normal" in image.name else .03
        for axis in (0, 1):
            jump = np.abs(np.diff(box, axis=axis)).max(2) > limit
            for shift in (slice(1, None), slice(None, -1)):
                where = [slice(None)] * 2
                where[axis] = shift
                bad[tuple(where)] |= jump
        for _ in range(w // 120):
            grown = bad.copy()
            grown[1:] |= bad[:-1]
            grown[:-1] |= bad[1:]
            grown[:, 1:] |= bad[:, :-1]
            grown[:, :-1] |= bad[:, 1:]
            bad = grown
        bad &= cloth
        for _ in range(3000):
            total, count = np.zeros_like(box), np.zeros(cloth.shape)
            for axis in (0, 1):
                for way in (1, -1):
                    ok = np.roll(cloth, way, axis)
                    edge = [slice(None)] * 2
                    edge[axis] = 0 if way == 1 else -1
                    ok[tuple(edge)] = False
                    total += np.roll(box, way, axis) * ok[..., None]
                    count += ok
            fill = bad & (count > 0)
            box[fill] = total[fill] / count[fill][:, None]
    image.pixels.foreach_set(full[::-1].ravel())
    image.update()
    image.pack()


def export(path):
    bpy.ops.object.select_all(action="DESELECT")
    for name in ("Shirt_Blank", "Body_Occluder", "ShirtRig"):
        bpy.data.objects[name].select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_animations=False,
        export_image_format="JPEG", export_image_quality=90,
        export_skins=True, export_morph=True, export_morph_normal=True)


def read_glb(path):
    data = open(path, "rb").read()
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + size]), data[20 + size:]


def copy_bones(path):
    """Put shirt.glb's exact bone transforms in the file; a Blender round trip rounds them."""
    exact = {n["name"]: n for n in read_glb(os.path.join(TRYON, "shirt.glb"))[0]["nodes"]}
    scene, rest = read_glb(path)
    for node in scene["nodes"]:
        if "mesh" not in node:
            for k in ("translation", "rotation", "scale"):
                node.pop(k, None)
                if k in exact[node["name"]]:
                    node[k] = exact[node["name"]][k]
    text = json.dumps(scene, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sIIII", b"glTF", 2, 20 + len(text) + len(rest), len(text), 0x4E4F534A) + text + rest)
