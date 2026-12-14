"""Turn tracked body landmarks (MediaPipe, cleaned by the 3d project's clean_tracking.py) into FIGHT ME
moves: per-frame joint angles in the game's own pose format (see index.html POSE SYSTEM).

Usage (pose-env python, run with -I):
  landmarks_to_game.py scan <clean_pose.json>
      lists strikes found in the clip (arm extensions, kicks) with their times
  landmarks_to_game.py cut <clean_pose.json> <out.json> <name> <arm|leg> <side l|r> <peak_s> [--pre S] [--post S]
      cuts the strike that peaks near peak_s into a game clip

Game conventions: the fighter faces +Z, Y is up, the fighter's left is +X. Joints are Euler angles in
degrees; hip/sp/ch/hd use three.js order YXZ (R = Ry Rx Rz), the limbs XYZ (R = Rx Ry Rz). At rest the
arms and legs hang straight down (bone along -Y); elbows bend about X with negative angles, knees with
positive angles; the foot points along +Z.
"""
import json
import math
import sys

import numpy as np

NOSE, LEAR, REAR = 0, 7, 8
LSH, RSH, LEL, REL, LWR, RWR = 11, 12, 13, 14, 15, 16
LHIP, RHIP, LKN, RKN, LAN, RAN, LHEEL, RHEEL, LTOE, RTOE = 23, 24, 25, 26, 27, 28, 29, 30, 31, 32


def load(path):
    with open(path, encoding="utf-8") as h:
        d = json.load(h)
    fps = d["fps"]
    frames = d["frames"]
    idx = [i for i, f in enumerate(frames) if f is not None]
    P = np.full((len(frames), 33, 3), np.nan)
    for i in idx:
        w = np.array(frames[i]["world"])[:, :3]
        P[i] = w * np.array([1.0, -1.0, -1.0])     # MediaPipe (x right, y down, z away) -> Y up, right-handed
    # fill gaps by linear interpolation over time
    for j in range(33):
        for c in range(3):
            col = P[:, j, c]
            good = ~np.isnan(col)
            if good.sum() >= 2:
                P[:, j, c] = np.interp(np.arange(len(col)), np.flatnonzero(good), col[good])
    return fps, P


def unit(v):
    n = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.maximum(n, 1e-9)


def horiz(v):
    v = np.array(v, dtype=float)
    v[..., 1] = 0
    return v


def gauss(x, sigma):
    if sigma <= 0:
        return x
    r = int(math.ceil(sigma * 3))
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    pad = np.pad(x, [(r, r)] + [(0, 0)] * (x.ndim - 1), mode="edge")
    out = np.zeros_like(x)
    for i, w in enumerate(k):
        out += w * pad[i:i + len(x)]
    return out


def arm_ext(P, side):
    s, e, w = (LSH, LEL, LWR) if side == "l" else (RSH, REL, RWR)
    full = np.linalg.norm(P[:, e] - P[:, s], axis=1) + np.linalg.norm(P[:, w] - P[:, e], axis=1)
    return np.linalg.norm(P[:, w] - P[:, s], axis=1) / np.maximum(full, 1e-6)


def peaks(sig, thresh, min_gap):
    out = []
    for i in range(1, len(sig) - 1):
        if sig[i] >= thresh and sig[i] >= sig[i - 1] and sig[i] >= sig[i + 1]:
            if out and i - out[-1] < min_gap:
                if sig[i] > sig[out[-1]]:
                    out[-1] = i
            else:
                out.append(i)
    return out


def scan(path):
    fps, P = load(path)
    hipy = (P[:, LHIP, 1] + P[:, RHIP, 1]) / 2
    ev = []
    for side in "lr":
        ext = gauss(arm_ext(P, side), 0.7)
        for i in peaks(ext, 0.93, int(fps * 0.25)):
            ev.append((i / fps, "arm", side, round(float(ext[i]), 3)))
        an = LAN if side == "l" else RAN
        rise = gauss(P[:, an, 1] - hipy, 0.7)          # ankle height relative to the hips (0 = hip height)
        for i in peaks(rise, -0.45, int(fps * 0.4)):
            ev.append((i / fps, "leg", side, round(float(rise[i]), 3)))
    ev.sort()
    lead = np.nanmean(np.sum((P[:, LAN] - P[:, RAN]) * 0, axis=1))
    print(json.dumps({"fps": fps, "frames": len(P), "seconds": round(len(P) / fps, 2), "events": ev}))


# ---------------------------------------------------------------- rotations
def frame_xy(x, yhint):
    """Right-handed frame with x exact and y as close to yhint as possible: columns [x, y, z]."""
    x = unit(x)
    z = unit(np.cross(x, yhint))
    y = np.cross(z, x)
    return np.stack([x, y, z], axis=-1)


def frame_xz(x, zhint):
    x = unit(x)
    y = unit(np.cross(zhint, x))
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=-1)


def euler_xyz(m):
    y = math.asin(max(-1, min(1, m[0, 2])))
    if abs(m[0, 2]) < 0.9999999:
        x = math.atan2(-m[1, 2], m[2, 2])
        z = math.atan2(-m[0, 1], m[0, 0])
    else:
        x = math.atan2(m[2, 1], m[1, 1])
        z = 0.0
    return np.degrees([x, y, z])


def euler_yxz(m):
    x = math.asin(-max(-1, min(1, m[1, 2])))
    if abs(m[1, 2]) < 0.9999999:
        y = math.atan2(m[0, 2], m[2, 2])
        z = math.atan2(m[1, 0], m[1, 1])
    else:
        y = math.atan2(-m[2, 0], m[0, 0])
        z = 0.0
    return np.degrees([x, y, z])


def rx(deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def slerp_half(R):
    """Rotation halfway from identity to R (axis-angle halving)."""
    ang = math.acos(max(-1, min(1, (np.trace(R) - 1) / 2)))
    if ang < 1e-6:
        return np.eye(3)
    axis = np.array([R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]]) / (2 * math.sin(ang))
    a = ang / 2
    K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    return np.eye(3) + math.sin(a) * K + (1 - math.cos(a)) * K @ K


def limb(parent_R, root, mid, end, bend_sign, prev_z, fallback_z):
    """Upper limb rotation (relative to parent) and hinge angle.
    The bone points from root to mid; the hinge (about local X) bends end-mid in the local YZ plane.
    bend_sign -1: elbow (forearm goes +Z), +1: knee (shin goes -Z)."""
    d = unit(mid - root)
    y = -d
    seg = end - mid
    perp = seg - np.dot(seg, y) * y
    n = np.linalg.norm(perp)
    if n > 0.02 * np.linalg.norm(seg):
        z = perp / n * (-bend_sign)
    else:
        z = prev_z if prev_z is not None else fallback_z
    z = unit(z - np.dot(z, y) * y)
    if prev_z is not None and np.dot(z, prev_z) < -0.2 and n < 0.15 * np.linalg.norm(seg):
        z = prev_z                                        # nearly straight: don't flip the hinge plane
    # How the limb is twisted about its own length is only known from the hinge plane, and when the limb
    # is nearly straight that plane is tracker noise: the upper arm would wring round from frame to frame
    # (seen in the roundhouse's swinging arms). So the twist comes from the plain, untwisted swing from
    # rest when the joint is straight, blending to the measured hinge plane as it bends past 15-45 degrees.
    cosang = np.dot(unit(seg), -y)                        # angle between bone and next segment
    ang = math.degrees(math.acos(max(-1, min(1, cosang))))
    rest_dir = parent_R @ np.array([0.0, -1.0, 0.0])
    R_swing = rot_between(rest_dir, d) @ parent_R
    z_swing = unit(R_swing[:, 2] - np.dot(R_swing[:, 2], y) * y)
    w = min(1.0, max(0.0, (ang - 15.0) / 30.0))
    w = w * w * (3 - 2 * w)
    zb = w * z + (1 - w) * z_swing
    if np.linalg.norm(zb - np.dot(zb, y) * y) > 1e-3:
        z = unit(zb - np.dot(zb, y) * y)
    else:
        z = z_swing
    # bend measured in the chosen hinge plane; a nearly straight limb never bends backwards
    s_forward = float(np.dot(unit(seg), z)) * (-bend_sign)
    if w < 1.0 and s_forward < 0:
        ang *= w
    x = np.cross(y, z)
    world = np.stack([x, y, z], axis=-1)
    rel = parent_R.T @ world
    return rel, world, bend_sign * ang, z


def quat_xyz(e):
    """three.js Euler XYZ (degrees, R = Rx Ry Rz) -> quaternion (w, x, y, z)."""
    x, y, z = [math.radians(v) / 2 for v in e]
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    return np.array([cx * cy * cz - sx * sy * sz, sx * cy * cz + cx * sy * sz, cx * sy * cz - sx * cy * sz, cx * cy * sz + sx * sy * cz])


def qmul(a, b):
    w1, x1, y1, z1 = a
    w2, x2, y2, z2 = b
    return np.array([w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2, w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2,
                     w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2, w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2])


def qconj(q):
    return np.array([q[0], -q[1], -q[2], -q[3]])


def slerp(a, b, t):
    d = float(np.dot(a, b))
    if d < 0:
        b, d = -b, -d
    if d > 0.9995:
        q = a + t * (b - a)
        return q / np.linalg.norm(q)
    th = math.acos(d)
    return (math.sin((1 - t) * th) * a + math.sin(t * th) * b) / math.sin(th)


def mat_q(q):
    w, x, y, z = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y)],
                     [2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x)],
                     [2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)]])


def rot_between(a, b):
    """Smallest rotation taking unit vector a onto unit vector b."""
    a, b = unit(a), unit(b)
    v = np.cross(a, b)
    c = float(np.dot(a, b))
    if c < -0.9999:                                       # opposite: turn half way round any perpendicular
        p = unit(np.cross(a, [1.0, 0.0, 0.0]) if abs(a[0]) < 0.9 else np.cross(a, [0.0, 1.0, 0.0]))
        return 2 * np.outer(p, p) - np.eye(3)
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + K + K @ K / (1 + c)


def convert(P, fwd):
    """Per-frame game joint angles. fwd: horizontal unit vector the fighter strikes along."""
    up = np.array([0.0, 1.0, 0.0])
    Z = unit(horiz(fwd))
    X = np.cross(up, Z)
    B = np.stack([X, up, Z], axis=-1)                     # game basis in tracker space
    G = P @ B                                             # landmarks in game space (fighter faces +Z)
    out = []
    prev = {}
    for t in range(len(G)):
        p = G[t]
        hipc = (p[LHIP] + p[RHIP]) / 2
        shc = (p[LSH] + p[RSH]) / 2
        trunk = shc - hipc
        R_hip = frame_xy(p[LHIP] - p[RHIP], trunk)
        R_ch = frame_xy(p[LSH] - p[RSH], trunk)
        rel = R_hip.T @ R_ch
        R_sp_rel = slerp_half(rel)
        R_ch_rel = R_sp_rel.T @ rel
        earc = (p[LEAR] + p[REAR]) / 2
        R_hd = frame_xz(p[LEAR] - p[REAR], p[NOSE] - earc)
        # tilt the head frame so "up" is neutral when looking straight ahead (nose sits below the ears)
        R_hd = R_hd @ rx(-20)
        pose = {"hip": euler_yxz(R_hip), "sp": euler_yxz(R_sp_rel), "ch": euler_yxz(R_ch_rel),
                "hd": euler_yxz(R_ch.T @ R_hd)}
        for side, (s, e, w) in (("l", (LSH, LEL, LWR)), ("r", (RSH, REL, RWR))):
            r, world, ang, z = limb(R_ch, p[s], p[e], p[w], -1, prev.get(side + "az"), R_ch[:, 2])
            prev[side + "az"] = z
            pose[side + "s"] = euler_xyz(r)
            pose[side + "e"] = np.array([ang, 0, 0])
        for side, (h, k, a, he, to) in (("l", (LHIP, LKN, LAN, LHEEL, LTOE)), ("r", (RHIP, RKN, RAN, RHEEL, RTOE))):
            r, world, ang, z = limb(R_hip, p[h], p[k], p[a], 1, prev.get(side + "lz"), R_hip[:, 2])
            prev[side + "lz"] = z
            pose[side + "h"] = euler_xyz(r)
            pose[side + "k"] = np.array([ang, 0, 0])
            shin_R = world @ rx(ang)
            v = shin_R.T @ (p[to] - p[he])
            phi = math.degrees(math.atan2(-v[1], v[2]))
            pose[side + "f"] = np.array([max(-60.0, min(80.0, phi)), 0, 0])
        pose["_hipc"] = hipc
        out.append(pose)
    return out


JOINTS = ["hip", "sp", "ch", "hd", "ls", "le", "rs", "re", "lh", "lk", "rh", "rk", "lf", "rf"]
LANDMARK_SIGMA = 1.2


def continuous_euler(e, yxz):
    """Every rotation has two Euler triples (plus 360-degree wraps): for R = A(a) B(b) C(c),
    also A(a+180) B(180-b) C(c+180). The extraction always picks |b| <= 90, so a limb swinging wide
    flips between the two from frame to frame, and interpolating between them flails the limb.
    Walk the frames and keep whichever equivalent triple is closest to the previous frame."""
    mid = 0 if yxz else 1            # the middle rotation: X for YXZ, Y for XYZ
    out = np.array(e, dtype=float)
    for t in range(1, len(out)):
        prev = out[t - 1]
        best, bd = None, 1e9
        alt = out[t].copy()
        alt[mid] = 180.0 - alt[mid]
        for k in range(3):
            if k != mid:
                alt[k] += 180.0
        for cand in (out[t], alt):
            c = cand + 360.0 * np.round((prev - cand) / 360.0)
            d = np.abs(c - prev).sum()
            if d < bd:
                best, bd = c, d
        out[t] = best
    return out


def mirror(P):
    """Swap left/right (a southpaw clip becomes orthodox): mirror across the body's sagittal plane."""
    swap = list(range(33))
    pairs = [(1, 4), (2, 5), (3, 6), (7, 8), (9, 10)] + [(a, a + 1) for a in range(11, 33, 2)]
    for a, b in pairs:
        swap[a], swap[b] = b, a
    return P[:, swap]


def level(P):
    """Rotate so his average hip-to-ankle line points straight down (tilted or handheld camera)."""
    down = np.nanmean(((P[:, LAN] + P[:, RAN]) / 2) - ((P[:, LHIP] + P[:, RHIP]) / 2), axis=0)
    a = unit(down)
    b = np.array([0.0, -1.0, 0.0])
    v = np.cross(a, b)
    c = float(np.dot(a, b))
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    R = np.eye(3) + K + K @ K / (1 + c)
    return P @ R.T, math.degrees(math.acos(max(-1, min(1, c))))


AIM_SIDE = None       # --aim l|r: steer that arm's straight punch at the target
HOLD_GUARD = 0.0      # --hold-guard k: arms move only (1-k) of their captured motion (kicks)
RETURN_GUARD = False  # --return-guard: punches end back in the --guard-from guard
GUARD_FROM = None     # --guard-from <idle clip.json>: hold that captured guard instead of the clip's first frame


def aim_arm(P, side, fwd, up_deg=6.0):
    """Straight punch tracked from a poor angle can go out sideways or low (the far arm's depth is a
    guess). As the arm reaches full extension, rotate elbow and wrist about the shoulder so the fist drives
    straight along the strike line, slightly up toward head height. Blended by how straight the arm is,
    so the wind-up and the retraction keep their tracked path."""
    s, e, w = (LSH, LEL, LWR) if side == "l" else (RSH, REL, RWR)
    F = unit(horiz(fwd))
    target = unit(F * math.cos(math.radians(up_deg)) + np.array([0.0, 1.0, 0.0]) * math.sin(math.radians(up_deg)))
    ext = gauss(arm_ext(P, side), 1.0)
    out = P.copy()
    for t in range(len(P)):
        k = min(1.0, max(0.0, (ext[t] - 0.70) / 0.25))
        k = k * k * (3 - 2 * k)
        if k <= 0:
            continue
        S = P[t, s]
        cur = unit(P[t, w] - S)
        R = rot_between(cur, target)
        ang = math.acos(max(-1.0, min(1.0, (np.trace(R) - 1) / 2)))
        if ang < 1e-4:
            continue
        axis = np.array([R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]]) / (2 * math.sin(ang))
        a2 = ang * k
        K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
        Rk = np.eye(3) + math.sin(a2) * K + (1 - math.cos(a2)) * K @ K
        out[t, e] = S + Rk @ (P[t, e] - S)
        out[t, w] = S + Rk @ (P[t, w] - S)
    return out


def cut(path, out, name, kind, side, peak_s, pre, post, exact=False, fwd_override=None, do_level=False):
    fps, P = load(path)
    tilt = 0.0
    if do_level:
        P, tilt = level(P)
    n = len(P)
    pk = int(round(peak_s * fps))
    win = int(fps * 0.3)
    hipy = (P[:, LHIP, 1] + P[:, RHIP, 1]) / 2
    if kind == "arm":
        sig = gauss(arm_ext(P, side), 0.7)
    else:
        sig = gauss(P[:, LAN if side == "l" else RAN, 1] - hipy, 0.7)
    lo, hi = max(0, pk - win), min(n, pk + win)
    if not exact:                      # straight strikes: centre on full extension
        pk = lo + int(np.argmax(sig[lo:hi]))
    # strike direction = forward: from the shoulders (arm) or hips (leg) to the striking end at the peak
    s_i, e_i = ((LSH, LWR) if side == "l" else (RSH, RWR)) if kind == "arm" else ((LHIP, LAN) if side == "l" else (RHIP, RAN))
    base = (P[pk, LSH] + P[pk, RSH]) / 2 if kind == "arm" else (P[pk, LHIP] + P[pk, RHIP]) / 2
    fwd = horiz(P[pk, e_i] - base)
    if kind == "leg":
        # a roundhouse ends across the body; aim along the hips-to-foot line at impact
        pass
    fwd = unit(fwd) if fwd_override is None else unit(np.array([fwd_override[0], 0.0, fwd_override[1]]))
    # orthodox check: the lead (front) foot should be the left one
    up = np.array([0.0, 1.0, 0.0])
    lead = np.median((P[:, LAN] - P[:, RAN]) @ fwd)
    mirrored = False
    if lead < 0:
        P = mirror(P)
        X = np.cross(up, fwd)
        # reflect positions across the vertical plane through fwd so geometry stays consistent
        hip = (P[:, LHIP] + P[:, RHIP]) / 2
        rel = P - hip[:, None, :]
        rel = rel - 2 * np.outer(rel.reshape(-1, 3) @ X, X).reshape(rel.shape)
        P = rel + hip[:, None, :]
        side = "r" if side == "l" else "l"
        mirrored = True
    a = max(0, pk - int(pre * fps))
    b = min(n, pk + int(post * fps) + 1)
    # smooth the tracked points over time first (tracker wobble twists near-straight limbs);
    # a sigma of ~1.2 frames keeps strike timing (a punch lasts 6-10 frames)
    lo, hi = max(0, a - 6), min(n, b + 6)
    Ps = gauss(P[lo:hi].copy(), LANDMARK_SIGMA)
    if AIM_SIDE:
        Ps = aim_arm(Ps, AIM_SIDE, fwd)
    poses = convert(Ps[a - lo:b - lo], fwd)
    T = len(poses)
    arr = {j: np.array([p[j] for p in poses]) for j in JOINTS}
    for j in JOINTS:
        arr[j] = gauss(continuous_euler(arr[j], j in ("hip", "sp", "ch", "hd")), 0.8)
    if HOLD_GUARD > 0:
        # keep the hands near the guard the move starts in: each arm joint turns only (1 - HOLD_GUARD) of
        # the way from its starting rotation, blended as rotations (Euler angles blended directly take
        # strange paths, e.g. crossing both hands in front of the hips)
        # The anchor is the captured guard stance when given (--guard-from idle.json): a clip's own first
        # frame may not be a guard (the roundhouse starts with the arms held out low).
        guard = json.load(open(GUARD_FROM, encoding="utf-8"))["stance"] if GUARD_FROM else None
        for j in ("ls", "le", "rs", "re"):
            q0 = quat_xyz(arr[j][0])
            qa = quat_xyz(guard[j]) if guard else q0
            eul = []
            for t in range(T):
                qt = quat_xyz(arr[j][t])
                delta = qmul(qt, qconj(q0))                          # captured motion since the start
                part = slerp(np.array([1.0, 0, 0, 0]), delta, 1.0 - HOLD_GUARD)
                eul.append(euler_xyz(mat_q(qmul(part, qa))))
            arr[j] = continuous_euler(np.array(eul), False)
    if RETURN_GUARD and GUARD_FROM and kind == "arm":
        # punches: after impact the punching arm comes straight back into the captured guard (the
        # tracked retraction of a hidden arm sags to the hip), and the other hand stays in its guard
        guard = json.load(open(GUARD_FROM, encoding="utf-8"))["stance"]
        pk_i = pk - a
        for j in ("ls", "le", "rs", "re"):
            striking = j[0] == side
            qa = quat_xyz(guard[j])
            eul = []
            for t in range(T):
                if striking:
                    w = 0.0 if t <= pk_i else min(1.0, (t - pk_i) / max(1, T - 1 - pk_i) * 2.4)
                    w = w * w * (3 - 2 * w)
                else:
                    w = 0.7
                eul.append(euler_xyz(mat_q(slerp(quat_xyz(arr[j][t]), qa, w))))
            arr[j] = continuous_euler(np.array(eul), False)
    hipc = np.array([p["_hipc"] for p in poses])
    f = gauss(hipc[:, 2] - hipc[0, 2], 1.0)              # forward root travel (m)
    keys = []
    for t in range(T):
        k = {j: [round(float(v), 2) for v in arr[j][t]] for j in JOINTS}
        k["f"] = round(float(f[t]), 4)
        keys.append({"t": round(t / fps, 4), "p": k, "e": "io"})
    peak_t = (pk - a) / fps
    clip = {"name": name, "dur": round((T - 1) / fps, 4), "keys": keys, "peak_t": round(peak_t, 4),
            "source": {"file": path, "start_s": round(a / fps, 3), "end_s": round((b - 1) / fps, 3), "fps": fps,
                       "kind": kind, "side": side, "mirrored": mirrored, "forward": [round(float(x), 3) for x in fwd]}}
    with open(out, "w", encoding="utf-8") as h:
        json.dump(clip, h)
    print("CUT_OK", json.dumps({k: clip[k] for k in ("name", "dur", "peak_t", "source")}))


def strikes(path):
    """Every fast hand movement, classified. Hand speed is measured relative to the shoulders (so stepping
    doesn't count). For each speed peak: how bent the elbow is at the end of the movement, how much the
    hand rose, and how far out it went. straight = arm ends near-straight; uppercut = ends bent with the
    hand rising a lot; hook = ends bent, hand travelling sideways/level. Kicks: ankle height peaks."""
    fps, P = load(path)
    P = gauss(P, LANDMARK_SIGMA)
    shc = (P[:, LSH] + P[:, RSH]) / 2
    hipc = (P[:, LHIP] + P[:, RHIP]) / 2
    out = []
    for side in "lr":
        s, e, w = (LSH, LEL, LWR) if side == "l" else (RSH, REL, RWR)
        rel = P[:, w] - shc
        sp = np.linalg.norm(np.gradient(rel, axis=0), axis=1) * fps
        sp = gauss(sp, 1.0)
        for i in peaks(sp, 2.5, int(fps * 0.25)):
            a = max(0, i - int(0.15 * fps))
            b = min(len(P) - 1, i + int(0.12 * fps))
            ua = unit(P[b, e] - P[b, s])
            fa = unit(P[b, w] - P[b, e])
            elbow = math.degrees(math.acos(max(-1, min(1, float(np.dot(ua, fa))))))   # 0 = straight
            rise = float(P[b, w, 1] - P[a, w, 1])
            hsh = float(P[b, w, 1] - shc[b, 1])
            ext = float(arm_ext(P[b:b + 1], side)[0])
            d = P[b, w] - P[a, w]
            d[1] = 0
            horiz = float(np.linalg.norm(d))
            kind = "straight" if elbow < 35 else ("uppercut" if rise > 0.18 and rise > horiz * 0.8 else "hook")
            out.append((round(i / fps, 2), "hand", side, kind, round(float(sp[i]), 1), round(elbow), round(rise, 2), round(horiz, 2), round(hsh, 2), round(ext, 2)))
        an = LAN if side == "l" else RAN
        rise = gauss(P[:, an, 1] - hipc[:, 1], 0.7)
        for i in peaks(rise, -0.45, int(fps * 0.4)):
            out.append((round(i / fps, 2), "kick", side, "foot_vs_hip", round(float(rise[i]), 2)))
    out.sort()
    print("# hand: t side kind speed(m/s) elbow_bend(deg) rise(m) sideways(m) wrist_vs_shoulder(m) ext")
    for r in out:
        print(" ".join(str(x) for x in r))


def guard_mask(P):
    """Frames where he stands in guard: both hands up near the head, arms bent, feet on the floor."""
    hipy = (P[:, LHIP, 1] + P[:, RHIP, 1]) / 2
    shy = (P[:, LSH, 1] + P[:, RSH, 1]) / 2
    ok = np.ones(len(P), bool)
    for side in "lr":
        w = LWR if side == "l" else RWR
        an = LAN if side == "l" else RAN
        ok &= P[:, w, 1] > shy - 0.25
        ok &= gauss(arm_ext(P, side), 0.7) < 0.85
        ok &= P[:, an, 1] - hipy < -0.55
    return ok


def scan_idle(path, source=None):
    fps, P = load(path)
    ok = guard_mask(P)
    vis = None
    if source:
        d = json.load(open(source, encoding="utf-8"))
        vis = np.array([min(f["image"][i][2] for i in (13, 14, 15, 16)) if f else 0 for f in d["frames"]])
    runs, start = [], None
    for i, g in enumerate(list(ok) + [False]):
        if g and start is None:
            start = i
        if not g and start is not None:
            if i - start >= fps * 1.2:
                v = round(float(vis[start:i].mean()), 3) if vis is not None else None
                runs.append((round(start / fps, 2), round(i / fps, 2), round((i - start) / fps, 2), v))
            start = None
    print(json.dumps({"guard_runs": runs}))


def loop(path, out, name, t0, t1, fwd_x, fwd_z, min_len=1.2, fade=0.3):
    """Cut a seamless idle loop from a guard stretch: the start/end pair with the most similar poses,
    at least min_len apart, then the last `fade` seconds blended into the start so it repeats cleanly.
    Also writes the loop's average pose (the style's base stance)."""
    fps, P = load(path)
    a, b = int(t0 * fps), int(t1 * fps)
    lo, hi = max(0, a - 6), min(len(P), b + 6)
    Ps = gauss(P[lo:hi].copy(), LANDMARK_SIGMA)[a - lo:b - lo]
    fwd = unit(np.array([fwd_x, 0.0, fwd_z]))
    lead = np.median((Ps[:, LAN] - Ps[:, RAN]) @ fwd)
    if lead < 0:
        raise SystemExit("southpaw stretch: mirror not implemented for loops")
    poses = convert(Ps, fwd)
    arr = {j: gauss(continuous_euler(np.array([p[j] for p in poses]), j in ("hip", "sp", "ch", "hd")), 0.8) for j in JOINTS}
    A = np.concatenate([arr[j] for j in JOINTS], axis=1)          # frames x 42
    n = len(A)
    best = None
    for s in range(0, n):
        for e in range(s + int(min_len * fps), n):
            d = np.abs(A[e] - A[s]).mean()
            d += 0.5 * np.abs((A[e] - A[e - 1]) - (A[s + 1] - A[s])).mean()     # match velocity too
            if best is None or d < best[0]:
                best = (d, s, e)
    _, s, e = best
    seg = A[s:e + 1].copy()
    L = len(seg)
    k = int(fade * fps)
    # Seamless wrap: over the last `fade` seconds, blend the tail into the frames that led into the
    # loop's first frame (A[s-k .. s]), so position and speed both match at the wrap.
    k = min(k, s, L - 2)
    for i in range(1, k + 1):
        w = i / k
        w = w * w * (3 - 2 * w)
        seg[L - 1 - k + i] = (1 - w) * seg[L - 1 - k + i] + w * A[s - k + i]
    seg[-1] = seg[0]
    keys = []
    for t in range(L):
        k_ = {}
        for ji, j in enumerate(JOINTS):
            k_[j] = [round(float(v), 2) for v in seg[t, ji * 3:ji * 3 + 3]]
        keys.append({"t": round(t / fps, 4), "p": k_, "e": "io"})
    mean = seg[:-1].mean(axis=0)
    stance = {j: [round(float(v), 2) for v in mean[ji * 3:ji * 3 + 3]] for ji, j in enumerate(JOINTS)}
    clip = {"name": name, "dur": round((L - 1) / fps, 4), "keys": keys, "loop": True, "stance": stance,
            "source": {"file": path, "start_s": round((a + s) / fps, 3), "end_s": round((a + e) / fps, 3), "fps": fps,
                       "kind": "idle", "forward": [round(float(x), 3) for x in fwd], "loop_error_deg": round(float(best[0]), 2)}}
    with open(out, "w", encoding="utf-8") as h:
        json.dump(clip, h)
    print("LOOP_OK", json.dumps({"dur": clip["dur"], "source": clip["source"], "stance": stance}))


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "scan":
        scan(sys.argv[2])
    elif cmd == "strikes":
        strikes(sys.argv[2])
    elif cmd == "scan-idle":
        scan_idle(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
    elif cmd == "loop":
        a = sys.argv
        loop(a[2], a[3], a[4], float(a[5]), float(a[6]), float(a[7]), float(a[8]))
    elif cmd == "cut":
        a = sys.argv
        opt = {"--pre": 0.35, "--post": 0.45}
        fo = None
        if "--aim" in a:
            AIM_SIDE = a[a.index("--aim") + 1]
        if "--hold-guard" in a:
            HOLD_GUARD = float(a[a.index("--hold-guard") + 1])
        RETURN_GUARD = "--return-guard" in a
        if "--guard-from" in a:
            GUARD_FROM = a[a.index("--guard-from") + 1]
        for i, x in enumerate(a):
            if x in opt:
                opt[x] = float(a[i + 1])
            if x == "--fwd":
                fo = (float(a[i + 1]), float(a[i + 2]))
        cut(a[2], a[3], a[4], a[5], a[6], float(a[7]), opt["--pre"], opt["--post"], exact="--exact" in a, fwd_override=fo, do_level="--level" in a)
