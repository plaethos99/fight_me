"""Rank candidate strikes by how visible the striking arm was to the tracker over the move.
Usage: rank_visibility.py <source_pose.json> <side l|r> <t1> <t2> ...  (peak times, seconds)"""
import json
import sys

import numpy as np

d = json.load(open(sys.argv[1], encoding="utf-8"))
side = sys.argv[2]
fps = d["fps"]
idx = (13, 15) if side == "l" else (14, 16)          # elbow, wrist
rows = []
for t in map(float, sys.argv[3:]):
    a, b = int((t - .3) * fps), int((t + .4) * fps)
    vis = []
    for f in d["frames"][max(0, a):b]:
        if f is None:
            vis.append(0)
            continue
        vis.append(min(f["image"][i][2] for i in idx))
    v = np.array(vis)
    rows.append((round(float(v.mean()), 3), round(float(v.min()), 3), t))
for r in sorted(rows, reverse=True):
    print("VIS mean %.3f min %.3f at %.2fs" % r)
