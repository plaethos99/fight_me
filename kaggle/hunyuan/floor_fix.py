"""Remove the flat floor slab Hunyuan3D sometimes puts under a T-pose figure.

Hunyuan meshes are Y-up. A slab shows up as a thin, wide plate at the lowest Y,
often welded to the feet. When one is found, the mesh is cut just above the
plate's top surface, the open foot soles are capped flat, and the largest piece
is kept. Meshes without a slab come back unchanged.
"""
import numpy as np
import trimesh


def _boundary_loops(faces):
    """Closed loops of boundary edges (edges used by one face), as vertex index lists."""
    e = np.sort(np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]]), axis=1)
    uniq, counts = np.unique(e, axis=0, return_counts=True)
    nxt = {}
    for a, b in uniq[counts == 1]:
        nxt.setdefault(a, []).append(b)
        nxt.setdefault(b, []).append(a)
    loops, seen = [], set()
    for start in list(nxt):
        if start in seen:
            continue
        loop, prev, cur = [start], None, start
        seen.add(start)
        while True:
            cand = [n for n in nxt[cur] if n != prev and (n not in seen or (n == start and len(loop) > 2))]
            if not cand:
                break
            n = cand[0]
            if n == start:
                loops.append(loop)
                break
            loop.append(n)
            seen.add(n)
            prev, cur = cur, n
    return loops


def find_slab(mesh: trimesh.Trimesh):
    """A slab is the only thing that reaches far in front of / behind the body (Z is depth;
    a T-pose figure is ~0.2 h deep). Returns {"lo", "hi"} as fractions of the height, or None."""
    v = mesh.vertices
    y = v[:, 1]
    ymin, h = y.min(), np.ptp(y)
    far = np.abs(v[:, 2] - np.median(v[:, 2])) > 0.4 * h
    if far.sum() < 100:
        return None
    lo, hi = (y[far].min() - ymin) / h, (y[far].max() - ymin) / h
    if hi - lo > 0.06:                                 # thick: not a flat slab, leave it alone
        return None
    return {"lo": round(float(lo), 4), "hi": round(float(hi), 4), "width": round(float(np.ptp(v[far, 2]) / h), 2)}


def remove_floor(mesh: trimesh.Trimesh):
    """Cut off a slab lying at the feet. Return (mesh, info); info is None when there is no
    slab at the bottom (none at all, or one higher up, which a cut can't fix)."""
    slab = find_slab(mesh)
    if slab is None or slab["lo"] > 0.03:
        return mesh, None
    y = mesh.vertices[:, 1]
    ymin, h = y.min(), np.ptp(y)
    y_cut = ymin + (slab["hi"] + 0.003) * h
    # slice_faces_plane is plain numpy (Trimesh.slice_plane would also import shapely)
    sv, sf, _ = trimesh.intersections.slice_faces_plane(mesh.vertices, mesh.faces, plane_normal=np.array([0., 1., 0.]),
                                                        plane_origin=np.array([0., y_cut, 0.]))
    cut = trimesh.Trimesh(sv, sf, process=True)       # process merges the duplicated cut vertices
    # keep the largest connected piece (drops any slab scraps that stuck up past the cut)
    parts = cut.split(only_watertight=False, repair=False)
    if len(parts):
        cut = max(parts, key=lambda m: len(m.faces))
    # cap the foot openings left on the cut plane with flat fans
    cv, cf = cut.vertices, cut.faces
    new_v, new_f = [cv], [cf]
    nv = len(cv)
    capped = 0
    for loop in _boundary_loops(cf):
        pts = cv[loop]
        if np.abs(pts[:, 1] - y_cut).max() > 1e-3 * h or len(loop) < 3:
            continue                                     # not a hole on the cut plane: leave it
        c = pts.mean(axis=0)
        new_v.append(c[None])
        ring = np.array(loop)
        tri = np.stack([np.full(len(ring), nv), ring, np.roll(ring, -1)], axis=1)
        # the cap must face down (-Y)
        n = np.cross(cv[tri[:, 1]] - c, cv[tri[:, 2]] - c).sum(axis=0)   # summed: robust for non-convex soles
        if n[1] > 0:
            tri = tri[:, [0, 2, 1]]
        new_f.append(tri)
        nv += 1
        capped += 1
    out = trimesh.Trimesh(np.concatenate(new_v), np.concatenate(new_f), process=True)
    info = {"slab": slab, "cut_at": round(float((y_cut - ymin) / h), 4),
            "caps": capped, "faces_before": int(len(mesh.faces)), "faces_after": int(len(out.faces))}
    return out, info


if __name__ == "__main__":
    import sys
    for src in sys.argv[1:-1]:
        m = trimesh.load(src, force="mesh")
        out, info = remove_floor(m)
        print(src.replace("\\", "/").split("/")[-1], "slab", find_slab(m), "fix", info, "height", round(float(np.ptp(m.vertices[:, 1])), 3),
              "->", round(float(np.ptp(out.vertices[:, 1])), 3), "boundary edges",
              int((np.unique(np.sort(out.edges, 1), axis=0, return_counts=True)[1] == 1).sum()))
        if info:
            out.export(sys.argv[-1] + "/" + src.replace("\\", "/").split("/")[-1].replace("_shape", "_shape_fixed"))
