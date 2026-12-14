"""
Fighter T-poses -> textured .glb, using Microsoft's official TRELLIS.2 Space on Hugging Face
(https://huggingface.co/spaces/microsoft/TRELLIS.2, ZeroGPU).
The Space books a 360 s GPU slot per model. Anonymous calls are refused for that ("larger than the maximum
allowed"); Hugging Face PRO allows tasks up to 40 min and has 8x the daily GPU quota, so use a PRO token.

One time:   python -m pip install --user gradio_client
Your token: $env:HF_TOKEN = "hf_..."   (type it in your own terminal; without it you get the small anonymous quota)

    python hf/trellis_space_batch.py                 # every fighter in refs/ that has no .glb yet
    python hf/trellis_space_batch.py mma kalari      # only these
    python hf/trellis_space_batch.py --force mma     # redo even if models/mma.glb exists
    python hf/trellis_space_batch.py --resolution 1536 --seed 7 boxing

Writes models/<id>.glb and models/<id>_cutout.png (the background-removed picture the Space used),
and appends one line per fighter to models/space_log.jsonl.
Then:  blender -b -P kaggle/glb_to_mixamo.py -- models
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
SPACE = "microsoft/TRELLIS.2"

# Stage settings: the Space's own defaults
ADVANCED = dict(
    ss_guidance_strength=7.5, ss_guidance_rescale=0.7, ss_sampling_steps=12, ss_rescale_t=5.0,
    shape_slat_guidance_strength=7.5, shape_slat_guidance_rescale=0.5, shape_slat_sampling_steps=12, shape_slat_rescale_t=3.0,
    tex_slat_guidance_strength=1.0, tex_slat_guidance_rescale=0.0, tex_slat_sampling_steps=12, tex_slat_rescale_t=3.0,
)
QUOTA_WORDS = ("quota", "exceeded", "zerogpu", "rate limit", "too many requests")


def log(entry):
    entry["time"] = time.strftime("%Y-%m-%d %H:%M:%S")
    with open(os.path.join(MODELS, "space_log.jsonl"), "a", encoding="utf-8") as f:
        f.write(json.dumps(entry) + "\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("fighters", nargs="*", help="fighter ids (folders in refs/); default: all")
    ap.add_argument("--resolution", default="1024", choices=["512", "1024", "1536"])
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--faces", type=int, default=100000, help="decimation target, 100000-500000 (lower = lighter for games)")
    ap.add_argument("--texture", type=int, default=2048, choices=[1024, 2048, 3072, 4096])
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
    print(f"{len(todo)} fighter(s): {', '.join(todo)}")
    print("Signed in with HF_TOKEN (your account's ZeroGPU quota)." if token else
          "No HF_TOKEN set: using the small anonymous quota. Set $env:HF_TOKEN to use your account.")
    client = Client(SPACE, token=token, verbose=False)
    client.predict(api_name="/start_session")  # the Space keeps each session's files in its own folder

    done, failed = [], []
    for n, fid in enumerate(todo, 1):
        t0 = time.time()
        print(f"[{n}/{len(todo)}] {fid}: removing background...", flush=True)
        try:
            cut = client.predict(handle_file(os.path.join(REFS, fid, "tpose_front.png")), api_name="/preprocess_image")
            cut_path = cut["path"] if isinstance(cut, dict) else cut
            cutout = os.path.join(MODELS, f"{fid}_cutout.png")
            shutil.copyfile(cut_path, cutout)

            print(f"[{n}/{len(todo)}] {fid}: generating 3D at {a.resolution} (1-3 min on the Space's GPU)...", flush=True)
            glb_tmp = client.predict(
                handle_file(cutout), a.seed, a.resolution, *ADVANCED.values(), a.faces, a.texture,
                api_name="/generate_glb",
            )
            glb_tmp = glb_tmp["path"] if isinstance(glb_tmp, dict) else glb_tmp
            out = os.path.join(MODELS, f"{fid}.glb")
            shutil.copyfile(glb_tmp, out)
            secs = round(time.time() - t0)
            mb = os.path.getsize(out) / 1e6
            print(f"[{n}/{len(todo)}] {fid}: saved {out} ({mb:.1f} MB, {secs}s)", flush=True)
            log({"fighter": fid, "ok": True, "glb": out, "seconds": secs, "resolution": a.resolution, "seed": a.seed})
            done.append(fid)
        except Exception as e:
            msg = f"{type(e).__name__}: {e}"
            print(f"[{n}/{len(todo)}] {fid}: FAILED {msg}", flush=True)
            log({"fighter": fid, "ok": False, "error": msg})
            failed.append(fid)
            if "maximum allowed" in msg.lower():
                print("The Space asks for a longer GPU slot than this account may use per task "
                      "(anonymous and free accounts are capped; Hugging Face PRO allows up to 40 min). "
                      "Set $env:HF_TOKEN to a PRO account's token and run the same command again.")
                break
            if any(w in msg.lower() for w in QUOTA_WORDS):
                print("Looks like the GPU quota is used up for now. Stopping; run the same command later to continue "
                      "(fighters that already have a .glb are skipped).")
                break

    left = [i for i in todo if i not in done]
    print(f"\nDone: {len(done)}  Failed/left: {len(left)}{'  (' + ', '.join(left) + ')' if left else ''}")
    if done:
        print('Next: & "C:\\Users\\Admin\\Downloads\\3d\\tools\\blender-4.2.23-windows-x64\\blender.exe" -b -P '
              f'"{os.path.join(ROOT, "kaggle", "glb_to_mixamo.py")}" -- "{MODELS}"')
    sys.exit(1 if left else 0)


if __name__ == "__main__":
    main()
