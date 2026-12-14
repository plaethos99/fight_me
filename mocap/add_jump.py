"""Add a jump to a cut clip. The converter captures joint angles only (the tracker's points are centred on
the hips), and the game puts the lowest body point on the floor, so a jumping move would otherwise stay
on the ground. Between takeoff and landing (seconds into the clip, read off the video frames) the body
follows a ballistic arc: height = g/2 * t * (T - t), peak g T^2 / 8.

Usage: python -I add_jump.py <clip.json> <out.json> <name> <takeoff_s> <landing_s>
"""
import json
import sys

G = 9.81
src, out, name, t0, t1 = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), float(sys.argv[5])
clip = json.load(open(src, encoding="utf-8"))
T = t1 - t0
RAMP = 0.06          # seconds to ease the game's "airborne" weight (channel s) in after takeoff / out before landing
for k in clip["keys"]:
    t = k["t"] - t0
    k["p"]["y"] = round(G / 2 * t * (T - t), 4) if 0 < t < T else 0.0
    w = min(1.0, max(0.0, min(t, T - t) / RAMP)) if 0 < t < T else 0.0
    k["p"]["s"] = round(w * w * (3 - 2 * w), 3)
clip["name"] = name
clip["jump"] = {"takeoff_t": t0, "landing_t": t1, "peak_m": round(G * T * T / 8, 3)}
json.dump(clip, open(out, "w", encoding="utf-8"))
print("JUMP_OK", name, clip["jump"])
