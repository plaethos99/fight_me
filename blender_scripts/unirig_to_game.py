"""Convert UniRig-rigged .glb fighters into FIGHT ME Godot models WITHOUT losing UniRig's neural skinning weights.

What it does:
  1. Imports a UniRig-rigged .glb (preserving its Armature, hierarchy, textures, and neural vertex weights).
  2. Normalizes scale to 1.80 m tall, feet resting at Z = 0, centered on X = 0, facing -Y (glTF/Godot +Z),
     with the fighter's left side on +X.
  3. Identifies the humanoid bones (supports Mixamo names, VRM/VRoid names, OR generic bone_0..N skeletons
     via hierarchy + 3D joint positions) and renames them to FIGHT ME's canonical names:
       hip, sp, (sp1), ch, (neck), hd,
       (lclav), ls, le, lhand, (rclav), rs, re, rhand,
       lh, lk, lf, rh, rk, rf
     Renaming bones in Blender automatically renames their vertex groups, keeping 100% of UniRig's skinning!
  4. Normalizes & limits vertex weights to 4 bones/vertex for clean GPU skinning in Godot.
  5. Exports <out_dir>/<fighter>.glb ready for Godot.

Usage:
  blender -b -P blender_scripts/unirig_to_game.py -- <input.glb | folder> <out_folder> [--height 1.8]
"""
import math
import os
import re
import sys

import bpy
from mathutils import Matrix, Vector

TARGET_HEIGHT = 1.80

# Known Mixamo / VRM / standard humanoid bone name aliases (lowercased, stripped of prefixes)
ALIASES = {
    "hip":   ["hip", "hips", "pelvis", "j_bip_c_hips", "root"],
    "sp":    ["sp", "spine", "j_bip_c_spine"],
    "sp1":   ["sp1", "spine1", "spine_01", "abdomen"],
    "ch":    ["ch", "spine2", "chest", "upperchest", "upper_chest", "j_bip_c_chest", "j_bip_c_upperchest"],
    "neck":  ["neck", "j_bip_c_neck"],
    "hd":    ["hd", "head", "j_bip_c_head"],
    "lclav": ["lclav", "leftshoulder", "shoulder_l", "clavicle_l", "j_bip_l_shoulder"],
    "ls":    ["ls", "leftarm", "leftupperarm", "upperarm_l", "upper_arm_l", "j_bip_l_upperarm"],
    "le":    ["le", "leftforearm", "leftlowerarm", "lowerarm_l", "forearm_l", "j_bip_l_lowerarm"],
    "lhand": ["lhand", "lefthand", "hand_l", "j_bip_l_hand"],
    "rclav": ["rclav", "rightshoulder", "shoulder_r", "clavicle_r", "j_bip_r_shoulder"],
    "rs":    ["rs", "rightarm", "rightupperarm", "upperarm_r", "upper_arm_r", "j_bip_r_upperarm"],
    "re":    ["re", "rightforearm", "rightlowerarm", "lowerarm_r", "forearm_r", "j_bip_r_lowerarm"],
    "rhand": ["rhand", "righthand", "hand_r", "j_bip_r_hand"],
    "lh":    ["lh", "leftupleg", "leftthigh", "thigh_l", "upperleg_l", "j_bip_l_upperleg"],
    "lk":    ["lk", "leftleg", "leftcalf", "leftshin", "shin_l", "lowerleg_l", "j_bip_l_lowerleg"],
    "lf":    ["lf", "leftfoot", "foot_l", "j_bip_l_foot"],
    "rh":    ["rh", "rightupleg", "rightthigh", "thigh_r", "upperleg_r", "j_bip_r_upperleg"],
    "rk":    ["rk", "rightleg", "rightcalf", "rightshin", "shin_r", "lowerleg_r", "j_bip_r_lowerleg"],
    "rf":    ["rf", "rightfoot", "foot_r", "j_bip_r_foot"],
}

REQUIRED = ["hip", "sp", "ch", "hd", "ls", "le", "lhand", "rs", "re", "rhand", "lh", "lk", "lf", "rh", "rk", "rf"]


def clean_name(n):
    s = n.lower().strip()
    if ":" in s:
        s = s.split(":")[-1]
    s = re.sub(r"[^a-z0-9_]", "", s)
    return s


def fighter_id(path):
    stem = os.path.splitext(os.path.basename(path))[0]
    stem = re.sub(r"_rigged$", "", stem)
    stem = re.sub(r"_seed\d+$", "", stem)
    return stem


def world_bbox(meshes):
    xs, ys, zs = [], [], []
    for m in meshes:
        mw = m.matrix_world
        for v in m.data.vertices:
            p = mw @ v.co
            xs.append(p.x); ys.append(p.y); zs.append(p.z)
    return Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))


def normalize_rig_and_meshes(arm, meshes, target_h):
    """Scale to target_h, place feet at Z=0, center X=0, and ensure the character faces -Y (left on +X)."""
    bpy.context.view_layer.update()
    bmin, bmax = world_bbox(meshes)
    h = bmax.z - bmin.z
    if h < 1e-4:
        raise RuntimeError("Degenerate mesh height")

    # Find top-level root object (usually the armature or an empty parent)
    root = arm
    while root.parent is not None:
        root = root.parent

    # Check if character is facing +Y instead of -Y by looking at feet (toes extend toward front)
    foot_ys = []
    for m in meshes:
        mw = m.matrix_world
        z_cut = bmin.z + 0.08 * h
        for v in m.data.vertices:
            p = mw @ v.co
            if p.z < z_cut:
                foot_ys.append(p.y)
    if foot_ys:
        mid_y = 0.5 * (bmin.y + bmax.y)
        avg_foot_y = sum(foot_ys) / len(foot_ys)
        # In Blender, facing -Y means toes extend toward -Y (avg_foot_y < mid_y)
        if avg_foot_y > mid_y + 0.02 * h:
            root.rotation_euler.z += math.pi
            bpy.context.view_layer.update()
            bmin, bmax = world_bbox(meshes)

    scale = target_h / (bmax.z - bmin.z)
    root.scale = tuple(c * scale for c in root.scale)
    bpy.context.view_layer.update()

    bmin, bmax = world_bbox(meshes)
    cx = 0.5 * (bmin.x + bmax.x)
    cy = 0.5 * (bmin.y + bmax.y)
    root.location.x -= cx
    root.location.y -= cy
    root.location.z -= bmin.z
    bpy.context.view_layer.update()


def map_by_aliases(arm):
    """Try direct name matching against Mixamo/VRM/standard aliases."""
    mapping = {}
    used = set()
    bones_by_clean = {clean_name(b.name): b.name for b in arm.data.bones}
    for target, aliases in ALIASES.items():
        for a in aliases:
            if a in bones_by_clean and bones_by_clean[a] not in used:
                mapping[target] = bones_by_clean[a]
                used.add(bones_by_clean[a])
                break
    return mapping


def map_by_topology(arm, meshes):
    """Fallback for generic UniRig bone names (e.g. bone_0, bone_1...):
    classify humanoid joints from hierarchy + world-space T-pose positions."""
    mw = arm.matrix_world
    bmin, bmax = world_bbox(meshes)
    H = max(bmax.z - bmin.z, 1e-4)

    bones = list(arm.data.bones)
    pos = {b.name: mw @ b.head_local for b in bones}
    tail = {b.name: mw @ b.tail_local for b in bones}
    children = {b.name: [c.name for c in b.children] for b in bones}
    parent = {b.name: (b.parent.name if b.parent else None) for b in bones}

    def ancestors(n):
        res, cur = [], parent[n]
        while cur:
            res.append(cur)
            cur = parent[cur]
        return res

    def depth(n):
        return len(ancestors(n))

    mapping = {}
    # 1. Root / hip: bone closest to center X=0 and Z around 0.45-0.58 H with >= 2 branches
    candidates = [b.name for b in bones if len(children[b.name]) >= 2 and abs(pos[b.name].x) < 0.12 * H and 0.35 * H < pos[b.name].z < 0.65 * H]
    if not candidates:
        candidates = [b.name for b in bones if parent[b.name] is None]
    hip = min(candidates, key=lambda n: (depth(n), abs(pos[n].z - 0.52 * H) + abs(pos[n].x)))
    mapping["hip"] = hip

    # Helper: pick bones in a region
    def pick_chain(side_sign, is_arm):
        if is_arm:
            # Arm bones are above 0.65 H and extend laterally along side_sign * X
            pool = [b.name for b in bones if side_sign * pos[b.name].x > 0.05 * H and pos[b.name].z > 0.65 * H]
            if not pool:
                return []
            # Find wrist/hand: furthest lateral bone that still has reasonable thickness (not a tiny fingertip)
            # Pick the deepest/furthest bone with multiple children (fingers) or ~85-92% of max reach
            max_x = max(side_sign * pos[n].x for n in pool)
            hand_cands = [n for n in pool if len(children[n]) >= 2 and side_sign * pos[n].x > 0.65 * max_x]
            if hand_cands:
                hand = min(hand_cands, key=lambda n: side_sign * pos[n].x)
            else:
                hand = min(pool, key=lambda n: abs(side_sign * pos[n].x - 0.85 * max_x))
            chain = [hand]
            cur = parent[hand]
            while cur and cur != hip and side_sign * pos[cur].x > 0.02 * H and pos[cur].z > 0.62 * H:
                chain.append(cur)
                cur = parent[cur]
            chain.reverse()  # shoulder/clav -> upperarm -> forearm -> hand
            return chain
        else:
            # Leg bones are below 0.56 H on side_sign * X
            pool = [b.name for b in bones if side_sign * pos[b.name].x > 0.02 * H and pos[b.name].z < 0.56 * H]
            if not pool:
                return []
            # Foot/ankle: lowest bone around 0.03-0.12 H (before toe)
            foot_cands = [n for n in pool if 0.02 * H < pos[n].z < 0.14 * H]
            foot = min(foot_cands or pool, key=lambda n: abs(pos[n].z - 0.06 * H))
            chain = [foot]
            cur = parent[foot]
            while cur and cur != hip and pos[cur].z < 0.56 * H:
                chain.append(cur)
                cur = parent[cur]
            chain.reverse()  # thigh -> knee -> ankle
            return chain

    for s_sign, L in ((1.0, "l"), (-1.0, "r")):
        arm_chain = pick_chain(s_sign, True)
        if len(arm_chain) >= 4:
            mapping[L + "clav"] = arm_chain[0]
            mapping[L + "s"] = arm_chain[1]
            mapping[L + "e"] = arm_chain[2]
            mapping[L + "hand"] = arm_chain[3]
        elif len(arm_chain) == 3:
            mapping[L + "s"] = arm_chain[0]
            mapping[L + "e"] = arm_chain[1]
            mapping[L + "hand"] = arm_chain[2]

        leg_chain = pick_chain(s_sign, False)
        if len(leg_chain) >= 3:
            mapping[L + "h"] = leg_chain[0]
            mapping[L + "k"] = leg_chain[1]
            mapping[L + "f"] = leg_chain[-1]

    # Spine & head: center-line chain going upward from hip to highest bone
    center = [b.name for b in bones if abs(pos[b.name].x) < 0.08 * H and pos[b.name].z > pos[hip].z + 0.02 * H]
    if center:
        head = max(center, key=lambda n: pos[n].z)
        # If head is just a top-of-skull tip above 0.94 H, step one down
        if pos[head].z > 0.94 * H and parent[head] in center:
            head = parent[head]
        mapping["hd"] = head
        spine_chain = []
        cur = parent[head]
        while cur and cur != hip:
            spine_chain.append(cur)
            cur = parent[cur]
        spine_chain.reverse()  # bottom -> top
        if len(spine_chain) >= 4:
            mapping["sp"] = spine_chain[0]
            mapping["sp1"] = spine_chain[1]
            mapping["ch"] = spine_chain[-2]
            mapping["neck"] = spine_chain[-1]
        elif len(spine_chain) == 3:
            mapping["sp"] = spine_chain[0]
            mapping["ch"] = spine_chain[1]
            mapping["neck"] = spine_chain[2]
        elif len(spine_chain) == 2:
            mapping["sp"] = spine_chain[0]
            mapping["ch"] = spine_chain[1]
        elif len(spine_chain) == 1:
            mapping["sp"] = spine_chain[0]
            mapping["ch"] = spine_chain[0]

    return mapping


def rename_bones_preserving_weights(arm, mapping):
    """Rename bones in the Armature. Blender automatically renames matching vertex groups on skinned meshes."""
    # Two-pass rename avoids collisions if a target name already exists on another bone
    temp_map = {}
    for target, src in mapping.items():
        if src in arm.data.bones:
            tmp = f"__fm_tmp_{target}"
            arm.data.bones[src].name = tmp
            temp_map[target] = tmp
    for target, tmp in temp_map.items():
        if tmp in arm.data.bones:
            arm.data.bones[tmp].name = target


def clean_weights(meshes):
    """Limit to 4 influences per vertex and normalize for GPU skinning in Godot."""
    unweighted = 0
    total = 0
    for m in meshes:
        total += len(m.data.vertices)
        bpy.context.view_layer.objects.active = m
        bpy.ops.object.select_all(action="DESELECT")
        m.select_set(True)
        try:
            bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
            bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
        except Exception:
            pass
        unweighted += sum(1 for v in m.data.vertices if not v.groups)
    return total, unweighted


def convert_one(in_path, out_dir, target_h):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ext = os.path.splitext(in_path)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=in_path)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=in_path)
    else:
        raise RuntimeError(f"Unsupported format: {ext}")

    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not arms:
        raise RuntimeError(f"No Armature found in {in_path} (is it rigged by UniRig?)")
    if not meshes:
        raise RuntimeError(f"No Mesh found in {in_path}")
    arm = arms[0]

    normalize_rig_and_meshes(arm, meshes, target_h)

    mapping = map_by_aliases(arm)
    missing = [k for k in REQUIRED if k not in mapping]
    method = "aliases"
    if missing:
        topo = map_by_topology(arm, meshes)
        for k, v in topo.items():
            if k not in mapping and v not in mapping.values():
                mapping[k] = v
        method = "aliases+topology" if len(missing) < len(REQUIRED) else "topology"

    missing = [k for k in REQUIRED if k not in mapping]
    rename_bones_preserving_weights(arm, mapping)
    total_v, unw_v = clean_weights(meshes)

    fid = fighter_id(in_path)
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, f"{fid}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_skins=True,
        export_all_influences=False,
        export_yup=True,
    )
    print(f"UNIRIG_OK {fid} | method={method} | mapped={len(mapping)} | missing={missing} | verts={total_v} | unweighted={unw_v} -> {out_path}")


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) < 2:
        print("Usage: blender -b -P unirig_to_game.py -- <input.glb | folder> <out_folder> [--height 1.8]")
        sys.exit(2)
    src, out_dir = argv[0], argv[1]
    target_h = TARGET_HEIGHT
    if "--height" in argv:
        target_h = float(argv[argv.index("--height") + 1])

    if os.path.isdir(src):
        files = sorted(
            os.path.join(src, f) for f in os.listdir(src)
            if f.lower().endswith(("_rigged.glb", ".glb")) and not f.startswith(".")
        )
        # Prefer *_rigged.glb if both raw and rigged exist in the same folder
        rigged = [f for f in files if f.lower().endswith("_rigged.glb")]
        if rigged:
            files = rigged
    else:
        files = [src]

    for f in files:
        try:
            convert_one(f, out_dir, target_h)
        except Exception as e:
            print(f"UNIRIG_FAIL {os.path.basename(f)}: {e}")


if __name__ == "__main__":
    main()
