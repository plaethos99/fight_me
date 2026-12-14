"""
Writes the Kaggle notebook that runs Hunyuan3D 2.1 (shape + PBR texture) on one T4.
    python kaggle/hunyuan/make_nb.py kaggle/hunyuan/upload/hunyuan21_t4_image_to_glb.ipynb

Why it looks like this:
- Hunyuan's texture code imports bpy (Blender as a Python module). Its pinned bpy 4.0 is gone from PyPI; the oldest
  Linux build left is 4.2 (Python 3.11 only, and Hunyuan's code supports 4.2), so the notebook makes its own
  Python 3.11 environment with uv and runs everything in it.
- Tested combination from Hunyuan's README: torch 2.5.1 + cu124. Kaggle's own nvcc is CUDA 13, so CUDA 12.8 nvcc
  is installed from NVIDIA's apt repo to compile custom_rasterizer (same CUDA major version as torch).
- Memory: shape (about 10 GB) and texture run as two phases; the shape model is freed before the texture model
  loads. Texture uses Hunyuan's demo settings (6 views, 512 px) and, if the T4 runs out of memory,
  retries once with diffusers CPU offload. Peak GPU memory is printed after each step.
- No Hugging Face token is needed (tencent/Hunyuan3D-2.1 and facebook/dinov2-giant are not gated).
"""
import json
import os
import sys

cells = []


def md(src):
    cells.append({"cell_type": "markdown", "metadata": {}, "source": src})


def code(src):
    cells.append({"cell_type": "code", "metadata": {}, "execution_count": None, "outputs": [], "source": src})


md("""# Hunyuan3D 2.1 on a Kaggle T4: fighter picture -> textured .glb
Input: a dataset with `<fighter>/tpose_front.png`. Output: `/kaggle/working/out/<fighter>.glb` (+ `_shape.glb`, `_cutout.png`) and `out_models.zip`.
Settings: **GPU T4** (one is used), **Internet on**. No secrets needed. First run installs and compiles (about 20-30 min). Runs in its own Python 3.11 env (bpy 4.2).""")

code("""# ---- settings ----
FIGHTERS = ["bjj", "boxing", "capoeira", "kalari", "karate", "kungfu", "muaythai", "tkd", "wrestling"]  # remaining 9 (mma done)
SEED = 1234
SHAPE_STEPS = 50        # shape sampling steps
OCTREE = 256            # shape detail: 256 / 384 / 512 (more = more GPU memory)
MAX_FACES = 40000       # shape is reduced to this before texturing (Hunyuan's own texture step uses 40k)
SLAB_RETRIES = 2        # extra seeds to try when the shape comes with a flat floor/plate slab
VIEWS = 6               # texture views: 6..9 (more = more GPU memory)
VIEW_RES = 512          # 512 or 768 (768 needs much more memory)
OUT_DIR = "/kaggle/working/out"

import json, os
json.dump(dict(fighters=FIGHTERS, seed=SEED, steps=SHAPE_STEPS, octree=OCTREE, faces=MAX_FACES, slab_retries=SLAB_RETRIES,
               views=VIEWS, view_res=VIEW_RES, out_dir=OUT_DIR), open("/tmp/hy_settings.json", "w"))
os.environ["CUDA_VISIBLE_DEVICES"] = "0"
os.environ["MPLBACKEND"] = "Agg"
print(open("/tmp/hy_settings.json").read())""")

code("""%%bash
nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv
python --version; . /etc/os-release; echo "$PRETTY_NAME"
df -h /tmp /kaggle/working | tail -n 2; free -g | head -n 2
ls /kaggle/input""")

code("""%%bash
set -e
# CUDA 12.8 compiler (for custom_rasterizer; torch cu124 needs a CUDA 12 nvcc) + libraries bpy/pymeshlab need
if [ ! -x /usr/local/cuda-12.8/bin/nvcc ]; then
  . /etc/os-release; REPO="ubuntu${VERSION_ID//./}"
  wget -q https://developer.download.nvidia.com/compute/cuda/repos/$REPO/x86_64/cuda-keyring_1.1-1_all.deb
  dpkg -i cuda-keyring_1.1-1_all.deb > /dev/null
  apt-get update -qq > /dev/null
  apt-get install -y -qq cuda-nvcc-12-8 cuda-cudart-dev-12-8 cuda-cccl-12-8 cuda-nvrtc-dev-12-8 \\
      libcublas-dev-12-8 libcusparse-dev-12-8 libcusolver-dev-12-8 libcurand-dev-12-8 > /dev/null
fi
apt-get install -y -qq libxrender1 libxxf86vm1 libxfixes3 libxi6 libxkbcommon0 libsm6 libgl1 libegl1 libglib2.0-0 > /dev/null || true
/usr/local/cuda-12.8/bin/nvcc --version | tail -n 2""")

code("""%%bash
set -e
# Python 3.11 environment (bpy 4.2 needs 3.11; torch 2.5.1 + cu124 is Hunyuan's tested torch)
pip install -q uv
uv python install 3.11 > /dev/null
[ -x /tmp/hy/bin/python ] || uv venv -q /tmp/hy --python 3.11
export UV_PYTHON=/tmp/hy/bin/python
uv pip install -q torch==2.5.1 torchvision==0.20.1 --index-url https://download.pytorch.org/whl/cu124
# setuptools<70 still ships pkg_resources, which pytorch_lightning 1.9.5 (texture model) imports
uv pip install -q "setuptools<70" wheel pybind11==2.13.4 ninja==1.11.1.1 numpy==1.24.4
/tmp/hy/bin/python -c "import torch, sys; print(sys.version.split()[0], torch.__version__, torch.version.cuda, torch.cuda.is_available(), torch.cuda.get_device_name(0))\"""")

code("""%%bash
set -e
export UV_PYTHON=/tmp/hy/bin/python MPLBACKEND=Agg
[ -d /tmp/Hunyuan3D-2.1 ] || git clone -q --depth 1 https://github.com/Tencent-Hunyuan/Hunyuan3D-2.1.git /tmp/Hunyuan3D-2.1
cd /tmp/Hunyuan3D-2.1 && git log -1 --format="Hunyuan3D-2.1 commit %h %cd"
# the repo's requirements, minus the web demo, training-only and unused packages (and the Chinese mirrors)
grep -v -E '^(--extra-index-url|gradio|fastapi|uvicorn|deepspeed|cupy|open3d|pythreejs|tb_nightly|basicsr|realesrgan|bpy)' requirements.txt > /tmp/req.txt
uv pip install -q -r /tmp/req.txt
# requirements pin bpy==4.0, which PyPI no longer has; 4.2 LTS is the oldest Linux build
uv pip install -q bpy==4.2.23
uv pip install -q fast-simplification hf_xet "setuptools<70"
# basicsr builds from source and needs torch at build time
uv pip install -q --no-build-isolation basicsr==1.4.2
uv pip install -q --no-build-isolation realesrgan==0.3.0
/tmp/hy/bin/python -c "import pkg_resources, pytorch_lightning, diffusers, transformers, bpy, pymeshlab, xatlas, rembg; print('deps ok: diffusers', diffusers.__version__, 'transformers', transformers.__version__, 'bpy', bpy.app.version_string)\"""")

code("""%%bash
set -e
export UV_PYTHON=/tmp/hy/bin/python
export CUDA_HOME=/usr/local/cuda-12.8 PATH=/usr/local/cuda-12.8/bin:/tmp/hy/bin:$PATH TORCH_CUDA_ARCH_LIST=7.5 MAX_JOBS=4
cd /tmp/Hunyuan3D-2.1/hy3dpaint/custom_rasterizer
uv pip install -q --no-build-isolation .
cd ../DifferentiableRenderer
c++ -O3 -Wall -shared -std=c++11 -fPIC $(python -m pybind11 --includes) mesh_inpaint_processor.cpp \\
    -o mesh_inpaint_processor$(python -c "import sysconfig; print(sysconfig.get_config_var('EXT_SUFFIX'))")
mkdir -p ../ckpt
[ -f ../ckpt/RealESRGAN_x4plus.pth ] || wget -q https://github.com/xinntao/Real-ESRGAN/releases/download/v0.1.0/RealESRGAN_x4plus.pth -P ../ckpt
cd /tmp/Hunyuan3D-2.1
python -c "import torch, custom_rasterizer; import sys; sys.path.insert(0,'hy3dpaint'); from DifferentiableRenderer.mesh_inpaint_processor import meshVerticeInpaint; print('compiled extensions ok')\"
# import the whole texture stack now, so a missing package fails here and not after the shape stage
python -c "import sys; sys.path[:0] = ['.', 'hy3dshape', 'hy3dpaint']; from torchvision_fix import apply_fix; apply_fix(); import hunyuanpaintpbr, textureGenPipeline, hy3dshape.pipelines; print('texture + shape code imports ok')\"""")

code("%%writefile /tmp/floor_fix.py\n" + open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "floor_fix.py"), encoding="utf-8").read())

code("""%%writefile /tmp/gen_hy.py
import gc, glob, json, os, shutil, sys, time, traceback

REPO = "/tmp/Hunyuan3D-2.1"
os.chdir(REPO)
sys.path.insert(0, REPO)  # torchvision_fix.py lives at the repo root (the script itself runs from /tmp)
sys.path.insert(0, os.path.join(REPO, "hy3dshape"))
sys.path.insert(0, os.path.join(REPO, "hy3dpaint"))
from torchvision_fix import apply_fix  # basicsr / Real-ESRGAN need it with torchvision 0.20

apply_fix()
import torch
from PIL import Image

S = json.load(open("/tmp/hy_settings.json"))
OUT = S["out_dir"]
os.makedirs(OUT, exist_ok=True)


def mem(tag):
    print(f"[gpu] {tag}: peak {torch.cuda.max_memory_allocated() / 2**30:.1f} GB "
          f"(reserved {torch.cuda.memory_reserved() / 2**30:.1f} GB of "
          f"{torch.cuda.get_device_properties(0).total_memory / 2**30:.1f})", flush=True)


images = {os.path.basename(os.path.dirname(p)): p for p in glob.glob("/kaggle/input/**/tpose_front.png", recursive=True)}
todo = [f for f in (S["fighters"] or sorted(images)) if f in images]
print("fighters:", todo, "| missing:", [f for f in S["fighters"] if f not in images], flush=True)
results = {}

# ---------- phase 1: shapes ----------
from hy3dshape.pipelines import Hunyuan3DDiTFlowMatchingPipeline
from hy3dshape.postprocessors import DegenerateFaceRemover, FaceReducer, FloaterRemover
from hy3dshape.rembg import BackgroundRemover
from floor_fix import find_slab, remove_floor  # /tmp/floor_fix.py, next to this script

t0 = time.time()
shape_pipe = Hunyuan3DDiTFlowMatchingPipeline.from_pretrained("tencent/Hunyuan3D-2.1")
rembg = BackgroundRemover()
print(f"shape model loaded in {time.time() - t0:.0f}s", flush=True)
mem("shape model loaded")
for fid in todo:
    try:
        t = time.time()
        img = Image.open(images[fid])
        if img.mode != "RGBA" or img.getextrema()[3][0] == 255:
            img = rembg(img.convert("RGB"))
        cutout = os.path.join(OUT, f"{fid}_cutout.png")
        img.save(cutout)
        # Hunyuan sometimes adds a flat slab (a floor under the feet, or a plate at shin height). It also
        # shrinks the figure to half the frame, so try other seeds first; cut a floor slab off as a last resort.
        tries = []
        for attempt in range(S["slab_retries"] + 1):
            seed = S["seed"] + attempt
            mesh = shape_pipe(image=img, num_inference_steps=S["steps"], octree_resolution=S["octree"], num_chunks=8000,
                              generator=torch.manual_seed(seed))[0]
            mesh = FloaterRemover()(mesh)
            slab = find_slab(mesh)
            tries.append((slab, seed, mesh))
            if slab is None:
                break
            print(f"SLAB {fid} seed {seed}: {slab}", flush=True)
        # no clean try: prefer one whose slab is at the feet (lowest), since that one can be cut off
        slab, seed, mesh = tries[-1] if tries[-1][0] is None else min(tries, key=lambda x: x[0]["lo"])
        fix = None
        if slab is not None:
            mesh, fix = remove_floor(mesh)
            print(f"SLAB_CUT {fid} seed {seed}: {fix}" if fix else f"SLAB_KEPT {fid} seed {seed}: slab above the feet", flush=True)
        mesh = DegenerateFaceRemover()(mesh)
        mesh = FaceReducer()(mesh, max_facenum=S["faces"])
        mesh.export(os.path.join(OUT, f"{fid}_shape.glb"))
        results[fid] = {"shape_s": round(time.time() - t), "faces": int(len(mesh.faces)), "seed": seed,
                        "tries": len(tries), "slab": slab, "slab_cut": bool(fix)}
        print(f"SHAPE_OK {fid}: {len(mesh.faces)} faces, seed {seed}, {len(tries)} tries, {time.time() - t:.0f}s", flush=True)
        mem(f"shape {fid}")
    except Exception as e:
        results[fid] = {"error": f"shape: {type(e).__name__}: {e}"}
        print(f"SHAPE_FAIL {fid}: {type(e).__name__}: {e}", flush=True)
        traceback.print_exc()
        torch.cuda.empty_cache()

del shape_pipe, rembg
gc.collect()
torch.cuda.empty_cache()
torch.cuda.reset_peak_memory_stats()
mem("shape model freed")

# ---------- phase 2: textures ----------
from textureGenPipeline import Hunyuan3DPaintConfig, Hunyuan3DPaintPipeline

conf = Hunyuan3DPaintConfig(S["views"], S["view_res"])
conf.realesrgan_ckpt_path = "hy3dpaint/ckpt/RealESRGAN_x4plus.pth"
conf.multiview_cfg_path = "hy3dpaint/cfgs/hunyuan-paint-pbr.yaml"
conf.custom_pipeline = "hy3dpaint/hunyuanpaintpbr"
t0 = time.time()
paint = Hunyuan3DPaintPipeline(conf)
print(f"texture models loaded in {time.time() - t0:.0f}s", flush=True)
mem("texture models loaded")
offloaded = False


def is_oom(e):
    return isinstance(e, torch.OutOfMemoryError) or "out of memory" in str(e).lower()


for fid in todo:
    shape_glb = os.path.join(OUT, f"{fid}_shape.glb")
    if not os.path.isfile(shape_glb):
        continue
    work = f"/tmp/work/{fid}"
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    shutil.copyfile(shape_glb, f"{work}/white.glb")
    for attempt in (1, 2):
        try:
            t = time.time()
            torch.cuda.reset_peak_memory_stats()
            paint(mesh_path=f"{work}/white.glb", image_path=os.path.join(OUT, f"{fid}_cutout.png"),
                  output_mesh_path=f"{work}/textured.obj")
            # keep the textured OBJ + maps too, in case Hunyuan's Blender GLB export failed (it fails silently)
            keep = os.path.join(OUT, f"{fid}_textured_obj")
            shutil.copytree(work, keep, dirs_exist_ok=True, ignore=shutil.ignore_patterns("white.glb"))
            shutil.copyfile(f"{work}/textured.glb", os.path.join(OUT, f"{fid}.glb"))
            results[fid].update(texture_s=round(time.time() - t), offload=offloaded)
            print(f"TEXTURE_OK {fid} in {time.time() - t:.0f}s (cpu offload: {offloaded})", flush=True)
            mem(f"texture {fid}")
            break
        except Exception as e:
            print(f"TEXTURE_FAIL {fid} (attempt {attempt}): {type(e).__name__}: {str(e)[:400]}", flush=True)
            mem(f"texture {fid} failed")
            gc.collect()
            torch.cuda.empty_cache()
            if attempt == 1 and is_oom(e) and not offloaded:
                print("Out of GPU memory: switching the multiview model to CPU offload and retrying", flush=True)
                mv = paint.models["multiview_model"]
                mv.pipeline.to("cpu")
                torch.cuda.empty_cache()
                mv.pipeline.enable_model_cpu_offload()
                offloaded = True
                continue
            results[fid]["error"] = f"texture: {type(e).__name__}: {str(e)[:300]}"
            traceback.print_exc()
            break

json.dump(results, open(os.path.join(OUT, "results.json"), "w"), indent=1)
print("RESULTS", json.dumps(results), flush=True)
sys.stdout.flush()
sys.stderr.flush()
os._exit(0)""")

code("""%%bash
cd /tmp/Hunyuan3D-2.1
export HF_HOME=/tmp/hf PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True CUDA_VISIBLE_DEVICES=0 MPLBACKEND=Agg
/tmp/hy/bin/python /tmp/gen_hy.py 2>&1 | grep -v -E "it/s\\]|s/it\\]|Diffusion Sampling|Volume Decoding" | tee /kaggle/working/run.log
rc=${PIPESTATUS[0]}
ls -la /kaggle/working/out || true
exit $rc""")

code("""import shutil, os
if os.path.isdir("/kaggle/working/out"):
    shutil.make_archive("/kaggle/working/out_models", "zip", "/kaggle/working/out")
    print("out_models.zip", os.path.getsize("/kaggle/working/out_models.zip") // 2**20, "MB")""")

nb = {"cells": cells, "metadata": {"kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
                                   "language_info": {"name": "python"}}, "nbformat": 4, "nbformat_minor": 5}
out = sys.argv[1] if len(sys.argv) > 1 else "hunyuan21_t4_image_to_glb.ipynb"
with open(out, "w", encoding="utf-8") as f:
    json.dump(nb, f, indent=1)
print("wrote", out, len(cells), "cells")
