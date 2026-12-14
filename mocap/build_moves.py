"""Merge cut mocap moves into godot/data/mocap_moves.json and assign them to styles.

Usage: python -I build_moves.py <moves.json spec> <fightme_data.json> <out mocap_moves.json>
Spec: {"moves": [{"name": "mc_jab", "clip": "moves/mc_jab.json", "replaces": "jab", "limb": "lh"}, ...],
       "assign": {"mma": {"light": "mc_jab"}}}
Each move keeps the damage, knockback, stun and reaction of the hand-made move it replaces; its hit
starts just before the tracked peak (full extension) of the striking limb.
"""
import json
import os
import sys

spec_path, data_path, out_path = sys.argv[1:4]
base = os.path.dirname(os.path.abspath(spec_path))
spec = json.load(open(spec_path, encoding="utf-8"))
data = json.load(open(data_path, encoding="utf-8"))
moves = {}
for m in spec["moves"]:
    clip = json.load(open(os.path.join(base, m["clip"]), encoding="utf-8"))
    old = data["M"][m["replaces"]]
    hit = dict(old["hits"][m.get("hit", 0)])        # which of the replaced move's hits to keep
    peak = clip["peak_t"]
    hit["t"] = round(max(0.03, peak - hit.get("d", 0.1) * 0.6), 3)
    hit["limb"] = m["limb"]
    # the strike's recovery is real recovery time now: allow combos once the limb is coming back
    cancel = round(min(clip["dur"], peak + 0.12), 3)
    moves[m["name"]] = {"dur": clip["dur"], "keys": clip["keys"], "hits": [hit], "cancel": cancel, "base": "",
                        "source": clip["source"], "replaces": m["replaces"]}
    print("MOVE", m["name"], "dur", clip["dur"], "peak", peak, "hit", hit["t"], "->", round(hit["t"] + hit["d"], 3), "replaces", m["replaces"])
# idle loops: {"name", "clip", "style"} -> the style idles with the loop, and its base stance becomes the
# loop's average pose (hand-made moves take any joint they don't animate from the stance)
idles, stances = {}, {}
for it in spec.get("idles", []):
    clip = json.load(open(os.path.join(base, it["clip"]), encoding="utf-8"))
    moves[it["name"]] = {"dur": clip["dur"], "keys": clip["keys"], "hits": [], "cancel": clip["dur"], "base": "",
                         "loop": True, "source": clip["source"]}
    idles[it["style"]] = it["name"]
    if it.get("stance", True):
        stances[it["style"]] = clip["stance"]
    print("IDLE", it["name"], "dur", clip["dur"], "style", it["style"], "loop error", clip["source"].get("loop_error_deg"))
# step cycles: {"name", "clip", "style", "dir": fwd|back|left|right} -> footwork while moving
steps = {}
for it in spec.get("steps", []):
    clip = json.load(open(os.path.join(base, it["clip"]), encoding="utf-8"))
    moves[it["name"]] = {"dur": clip["dur"], "keys": clip["keys"], "hits": [], "cancel": clip["dur"], "base": "",
                         "loop": True, "stride": clip["stride"], "source": clip["source"]}
    steps.setdefault(it["style"], {})[it["dir"]] = it["name"]
    print("STEP", it["name"], it["dir"], "dur", clip["dur"], "stride", clip["stride"])
# per-style stat overrides, e.g. {"mma": {"walk": 0.58}} so walking speed matches the captured steps
for st, o in spec.get("styles", {}).items():
    print("STYLE", st, o)
json.dump({"moves": moves, "assign": spec.get("assign", {}), "idles": idles, "stances": stances, "steps": steps,
           "styles": spec.get("styles", {})},
          open(out_path, "w", encoding="utf-8"))
print("BUILD_OK", out_path)
