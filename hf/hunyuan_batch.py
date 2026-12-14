"""
Fighter T-poses -> textured .glb with Tencent's Hunyuan3D 2.1 Space on Hugging Face
(https://huggingface.co/spaces/tencent/Hunyuan3D-2.1, ZeroGPU: shape + PBR texture in one call).

Needs Hugging Face PRO: the Space books 270 s of GPU per model, which anonymous and free accounts may not use.

One time:   python -m pip install --user gradio_client
Your token: $env:HF_TOKEN = "hf_..."   (a Read token of your PRO account, typed in your own terminal)

    python hf/hunyuan_batch.py                 # every fighter in refs/ that has no models/<id>.glb yet
    python hf/hunyuan_batch.py mma kalari      # only these
    python hf/hunyuan_batch.py --force mma     # redo even if models/mma.glb exists
    python hf/hunyuan_batch.py --seed 7 boxing # another try with a different seed

Writes models/<id>.glb (textured) and models/<id>_shape.glb (untextured shape), and appends one line per
fighter to models/space_log.jsonl. Then:  blender -b -P kaggle/glb_to_mixamo.py -- models --faces 40000
"""
import argparse
import json
import os
import shutil
import sys
import time

from gradio_client import Client, handle_file

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REFS = os.path.join(ROOT, "refs")
MODELS = os.path.join(ROOT, "models")
SPACE = "tencent/Hunyuan3D-2.1"


def path_of(x):
    """gradio returns files as a path, {'path': ...} or {'value': ...}."""
    if isinstance(x, dict):
        x = x.get("value", x)
        if isinstance(x, dict):
            x = x.get("path")
    return x if isinstance(x, str) and os.path.isfile(x) else None


def log(entry):
    entry["time"] = time.strftime("%Y-%m-%d %H:%M:%S")
    with open(os.path.join(MODELS, "space_log.jsonl"), "a", encoding="utf-8") as f:
        f.write(json.dumps(entry) + "\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("fighters", nargs="*", help="fighter ids (folders in refs/); default: all")
    ap.add_argument("--seed", type=int, default=1234)
    ap.add_argument("--steps", type=int, default=30, help="shape sampling steps (Space default 30)")
    ap.add_argument("--octree", type=int, default=256, choices=[256, 384, 512], help="shape resolution (Space default 256)")
    ap.add_argument("--force", action="store_true", help="redo fighters that already have a .glb")
    a = ap.parse_args()

    ids = a.fighters or sorted(d for d in os.listdir(REFS) if os.path.isfile(os.path.join(REFS, d, "tpose_front.png")))
    missing = [i for i in ids if not os.path.isfile(os.path.join(REFS, i, "tpose_front.png"))]
    if missing:
        sys.exit(f"no refs/<id>/tpose_front.png for: {', '.join(missing)}")
    os.makedirs(MODELS, exist_ok=True)
    todo = [i for i in ids if a.force or not os.path.isfile(os.path.join(MODELS, f"{i}.glb"))]
    if not todo:
        print("Nothing to do: every fighter already has models/<id>.glb (use --force to redo).")
        return

    token = os.environ.get("HF_TOKEN") or None
    print(f"Hunyuan3D 2.1: {len(todo)} fighter(s): {', '.join(todo)}")
    print("Signed in with HF_TOKEN." if token else "No HF_TOKEN set: the Space will refuse (it needs a PRO account's token).")
    client = Client(SPACE, token=token, verbose=False, httpx_kwargs={"timeout": 120})

    done = []
    for n, fid in enumerate(todo, 1):
        t0 = time.time()
        print(f"[{n}/{len(todo)}] {fid}: shape + texture on the Space (about 2-4 min)...", flush=True)
        try:
            r = client.predict(
                handle_file(os.path.join(REFS, fid, "tpose_front.png")), None, None, None, None,
                a.steps, 5.0, a.seed, a.octree, True, 8000, False,
                api_name="/generation_all",
            )
            shape, textured = path_of(r[0]), path_of(r[1])
            if not textured:
                raise RuntimeError(f"the Space returned no textured file: {str(r)[:300]}")
            out = os.path.join(MODELS, f"{fid}{os.path.splitext(textured)[1] or '.glb'}")
            shutil.copyfile(textured, out)
            if shape:
                shutil.copyfile(shape, os.path.join(MODELS, f"{fid}_shape{os.path.splitext(shape)[1]}"))
            secs = round(time.time() - t0)
            print(f"[{n}/{len(todo)}] {fid}: saved {out} ({os.path.getsize(out) / 1e6:.1f} MB, {secs}s)", flush=True)
            log({"fighter": fid, "ok": True, "model": "hunyuan3d-2.1", "glb": out, "seconds": secs, "seed": a.seed})
            done.append(fid)
        except Exception as e:
            msg = f"{type(e).__name__}: {e}"
            print(f"[{n}/{len(todo)}] {fid}: FAILED {msg}", flush=True)
            log({"fighter": fid, "ok": False, "model": "hunyuan3d-2.1", "error": msg})
            low = msg.lower()
            if "maximum allowed" in low:
                print("This account may not book that much GPU per task. Set $env:HF_TOKEN to a PRO account's token.")
                break
            if any(w in low for w in ("quota", "exceeded", "rate limit", "too many requests")):
                print("GPU quota used up for now. Run the same command later; finished fighters are skipped.")
                break

    left = [i for i in todo if i not in done]
    print(f"\nDone: {len(done)}  Failed/left: {len(left)}{'  (' + ', '.join(left) + ')' if left else ''}")
    if done:
        print('Next: & "C:\\Users\\Admin\\Downloads\\3d\\tools\\blender-4.2.23-windows-x64\\blender.exe" -b -P '
              f'"{os.path.join(ROOT, "kaggle", "glb_to_mixamo.py")}" -- "{MODELS}" --faces 40000')
    sys.exit(1 if left else 0)


if __name__ == "__main__":
    main()
