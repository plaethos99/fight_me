"""Side-by-side sheet: source video frames (top) above the game renders of the converted move (bottom).

Usage (pose-env python, -I): side_by_side.py <move clip.json> <video.mp4> <shots dir> <move name> <n> <out.png>
The clip's "source" block gives the video start time; render i is at t = dur * i / (n-1).
"""
import json
import sys

import cv2
import numpy as np

clip_path, video, shots, name, n, out = sys.argv[1:7]
n = int(n)
clip = json.load(open(clip_path, encoding="utf-8"))
src = clip["source"]
cap = cv2.VideoCapture(video)
fps = cap.get(cv2.CAP_PROP_FPS)
tops, bots = [], []
W = 360
for i in range(n):
    t = clip["dur"] * i / max(1, n - 1)
    cap.set(cv2.CAP_PROP_POS_FRAMES, int(round((src["start_s"] + t) * fps)))
    ok, fr = cap.read()
    if not ok:
        fr = np.zeros((1080, 1920, 3), np.uint8)
    if src.get("mirrored"):
        fr = cv2.flip(fr, 1)
    h, w = fr.shape[:2]
    fr = fr[int(h * .12):int(h * .98), int(w * .2):int(w * .8)]       # the fighter's part of the frame
    fr = cv2.resize(fr, (W, int(W * fr.shape[0] / fr.shape[1])))
    g = cv2.imread(f"{shots}/{name}_{i}.png")
    gh, gw = g.shape[:2]
    g = g[int(gh * .05):int(gh * .98), int(gw * .22):int(gw * .78)]
    g = cv2.resize(g, (W, int(W * g.shape[0] / g.shape[1])))
    for img, lab in ((fr, f"video {src['start_s'] + t:.2f}s"), (g, f"game t={t:.2f}s")):
        cv2.putText(img, lab, (8, 22), cv2.FONT_HERSHEY_SIMPLEX, .55, (0, 0, 0), 3)
        cv2.putText(img, lab, (8, 22), cv2.FONT_HERSHEY_SIMPLEX, .55, (255, 255, 255), 1)
    tops.append(fr)
    bots.append(g)
hmax = max(x.shape[0] for x in tops)
tops = [cv2.copyMakeBorder(x, 0, hmax - x.shape[0], 0, 0, cv2.BORDER_CONSTANT) for x in tops]
hmax2 = max(x.shape[0] for x in bots)
bots = [cv2.copyMakeBorder(x, 0, hmax2 - x.shape[0], 0, 0, cv2.BORDER_CONSTANT) for x in bots]
sheet = np.vstack([np.hstack(tops), np.hstack(bots)])
cv2.imwrite(out, sheet)
print("SHEET_OK", out, sheet.shape)
