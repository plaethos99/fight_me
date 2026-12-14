"""Footwork from a tracked clip filmed from above (pose-env python, -I).

  footwork.py timeline <clean_pose.json> <source_pose.json>
      prints, every 0.25 s, his travel relative to the way he faces: forward / sideways speed (m/s)
  footwork.py cycle <clean_pose.json> <source_pose.json> <out.json> <name> <t0> <t1>
      cuts one step cycle (between two moments with both feet planted) into a looping game clip,
      with "stride" = [forward, sideways] metres travelled over the cycle

Two corrections for an elevated camera:
- level: the tracker's 3D points are in camera space, so a camera looking down makes the body lean.
  Everything is rotated so his average hip-to-ankle line points straight down.
- travel: the 3D points are centred on the hips (no travel). Travel comes from where his hips move in
  the picture, in metres via his body size, with picture-up turned into depth using the camera's tilt.
Facing: the hips of the captured guard sit ~50 degrees off the target line (mc_idle stance hip yaw), so
the direction he fights toward is the pelvis' forward turned back by that amount.
"""
import json
import math
import sys

import numpy as np

sys.path.insert(0, __file__.rsplit("\\", 1)[0].rsplit("/", 1)[0])
import landmarks_to_game as L

STANCE_YAW = math.radians(-50.0)       # hip yaw of the captured guard (mc_idle stance)


def level_rotation(P):
    down = np.nanmean(((P[:, L.LAN] + P[:, L.RAN]) / 2) - ((P[:, L.LHIP] + P[:, L.RHIP]) / 2), axis=0)
    a = L.unit(down)
    b = np.array([0.0, -1.0, 0.0])
    v = np.cross(a, b)
    c = float(np.dot(a, b))
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    R = np.eye(3) + K + K @ K / (1 + c)
    tilt = math.degrees(math.acos(max(-1, min(1, c))))
    return R, tilt


def analyse(clean, source):
    fps, P = L.load(clean)
    R, tilt = level_rotation(P)
    P = P @ R.T
    src = json.load(open(source, encoding="utf-8"))
    im = np.array([f["image"] for f in src["frames"]])
    asp = src["width"] / src["height"]
    hip_im = (im[:, 23, :2] + im[:, 24, :2]) / 2 * np.array([asp, 1.0])
    # metres per picture unit at his distance: real shoulder-to-ankle height / its picture height
    body_m = np.linalg.norm(((P[:, L.LSH] + P[:, L.RSH]) / 2) - ((P[:, L.LAN] + P[:, L.RAN]) / 2), axis=1)
    body_im = np.abs(((im[:, 27, 1] + im[:, 28, 1]) / 2) - ((im[:, 11, 1] + im[:, 12, 1]) / 2))
    body_im = body_im / max(math.cos(math.radians(tilt)), 0.3)          # picture height is foreshortened
    s = L.gauss(body_m / np.maximum(body_im, 1e-3), 15)
    sin_t = max(math.sin(math.radians(tilt)), 0.25)
    # ground travel in the levelled tracker frame (x right, y up, z toward the camera)
    d = np.gradient(L.gauss(hip_im, 4), axis=0)
    v = np.zeros((len(P), 3))
    v[:, 0] = d[:, 0] * s * fps
    v[:, 2] = d[:, 1] * s / sin_t * fps                                 # picture-down = toward camera
    # facing: pelvis forward, turned back by the stance's hip yaw, smoothed
    left = (P[:, L.LHIP] - P[:, L.RHIP])
    left[:, 1] = 0
    fwd_p = L.unit(np.cross(L.unit(left), np.array([0.0, 1.0, 0.0])))
    c, s_ = math.cos(-STANCE_YAW), math.sin(-STANCE_YAW)
    F = np.stack([c * fwd_p[:, 0] + s_ * fwd_p[:, 2], np.zeros(len(P)), -s_ * fwd_p[:, 0] + c * fwd_p[:, 2]], 1)
    F = L.unit(L.gauss(F, 10))
    Lft = np.cross(np.array([0.0, 1.0, 0.0]), F)
    vf = np.sum(v * F, 1)
    vs = np.sum(v * Lft, 1)
    return fps, P, F, vf, vs, tilt


def timeline(clean, source):
    fps, P, F, vf, vs, tilt = analyse(clean, source)
    print("TILT %.1f deg" % tilt)
    step = int(fps / 4)
    for i in range(0, len(P), step):
        a, b = i, min(len(P), i + step)
        f, sd = vf[a:b].mean(), vs[a:b].mean()
        spd = math.hypot(f, sd)
        lab = "-" if spd < 0.25 else ("FWD" if abs(f) > abs(sd) and f > 0 else "BACK" if abs(f) > abs(sd) else "LEFT" if sd > 0 else "RIGHT")
        print("%5.2fs  fwd %+.2f  side %+.2f  %s" % (a / fps, f, sd, lab))


def cycle(clean, source, out, name, t0, t1):
    fps, P, F, vf, vs, tilt = analyse(clean, source)
    a, b = int(t0 * fps), int(t1 * fps)
    fwd = L.unit(np.mean(F[a:b], axis=0))
    lo, hi = max(0, a - 12), min(len(P), b + 12)
    Ps = L.gauss(P[lo:hi].copy(), L.LANDMARK_SIGMA * 2)[a - lo:b - lo]    # 60 fps: same smoothing in time
    poses = L.convert(Ps, fwd)
    arr = {j: L.gauss(L.continuous_euler(np.array([p[j] for p in poses]), j in ("hip", "sp", "ch", "hd")), 1.6) for j in L.JOINTS}
    W = np.concatenate([arr[j] for j in L.JOINTS], axis=1)
    # one step cycle inside the window: the start/end pair (0.3-0.9 s apart) whose poses and speeds match
    # best, judged mostly on hips and legs (arms move freely while stepping)
    wt = np.concatenate([np.full(3, 3.0 if j in ("hip", "lh", "lk", "rh", "rk", "lf", "rf") else 0.5) for j in L.JOINTS])
    best = None
    for s0 in range(1, len(W) - 1):
        for e0 in range(s0 + int(0.3 * fps), min(len(W) - 2, s0 + int(0.9 * fps)) + 1):
            dd = (wt * np.abs(W[e0] - W[s0])).mean() + 0.5 * (wt * np.abs((W[e0 + 1] - W[e0]) - (W[s0 + 1] - W[s0]))).mean() * fps / 30
            if best is None or dd < best[0]:
                best = (dd, s0, e0)
    _, s0, e0 = best
    A = W[s0:e0 + 1].copy()
    a, b = a + s0, a + e0
    t0, t1 = a / fps, b / fps
    n = len(A)
    # seamless loop: blend the tail toward the start over the last 20%
    k = max(2, int(n * 0.2))
    for i in range(1, k + 1):
        w = i / k
        w = w * w * (3 - 2 * w)
        A[n - 1 - k + i] = (1 - w) * A[n - 1 - k + i] + w * A[0]
    step = max(1, int(round(fps / 30)))                    # keys at 30 per second are plenty
    idx = list(range(0, n - 1, step)) + [n - 1]
    keys = []
    for t in idx:
        keys.append({"t": round(t / fps, 4), "p": {j: [round(float(v), 2) for v in A[t, ji * 3:ji * 3 + 3]] for ji, j in enumerate(L.JOINTS)}, "e": "io"})
    dur = (n - 1) / fps
    stride = [round(float(vf[a:b].sum() / fps), 3), round(float(vs[a:b].sum() / fps), 3)]
    clip = {"name": name, "dur": round(dur, 4), "keys": keys, "loop": True, "stride": stride,
            "source": {"file": clean, "start_s": round(t0, 3), "end_s": round(t1, 3), "fps": fps, "kind": "step",
                       "forward": [round(float(x), 3) for x in fwd], "tilt_deg": round(tilt, 1)}}
    json.dump(clip, open(out, "w", encoding="utf-8"))
    print("CYCLE_OK", json.dumps({"name": name, "dur": clip["dur"], "stride": stride, "speed": [round(x / dur, 2) for x in stride]}))


if __name__ == "__main__":
    c = sys.argv[1]
    if c == "timeline":
        timeline(sys.argv[2], sys.argv[3])
    elif c == "cycle":
        a = sys.argv
        cycle(a[2], a[3], a[4], a[5], float(a[6]), float(a[7]))
