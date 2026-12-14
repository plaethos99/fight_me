"""
Generates a self-contained Google Colab (free T4) notebook for Hunyuan3D 2.1
with one fighter's T-pose image embedded so no extra upload or Drive mount is needed.
Usage:
    python kaggle/hunyuan/make_colab_nb.py bjj kaggle/hunyuan/hunyuan21_colab_t4.ipynb
"""
import base64
import json
import os
import sys

fighter = sys.argv[1] if len(sys.argv) > 1 else "bjj"
out_path = sys.argv[2] if len(sys.argv) > 2 else "kaggle/hunyuan/hunyuan21_colab_t4.ipynb"
img_path = os.path.join("refs", fighter, "tpose_front.png")
img_b64 = base64.b64encode(open(img_path, "rb").read()).decode("ascii")

cells = []


def md(src):
    cells.append({"cell_type": "markdown", "metadata": {}, "source": src})


def code(src):
    cells.append({"cell_type": "code", "metadata": {}, "execution_count": None, "outputs": [], "source": src})


md(f"""# Hunyuan3D 2.1 on Google Colab T4 (`{fighter}`)
Self-contained notebook: embeds `{fighter}/tpose_front.png`, installs Hunyuan3D 2.1 in a Python 3.11 venv, generates shape + PBR texture, and saves `/content/out/{fighter}.glb` and `/content/out_models.zip`.
Runtime: **T4 GPU**.""")

code(f"""# ---- settings & embedded reference image ({fighter}) ----
import base64, json, os

FIGHTERS = ["{fighter}"]
SEED = 1234
SHAPE_STEPS = 50
OCTREE = 256
MAX_FACES = 40000
VIEWS = 6
VIEW_RES = 512
OUT_DIR = "/content/out"
REF_DIR = "/content/refs"

os.makedirs(f"{{REF_DIR}}/{fighter}", exist_ok=True)
os.makedirs(OUT_DIR, exist_ok=True)
IMG_B64 = "{img_b64}"
with open(f"{{REF_DIR}}/{fighter}/tpose_front.png", "wb") as f:
    f.write(base64.b64decode(IMG_B64))

json.dump(dict(fighters=FIGHTERS, seed=SEED, steps=SHAPE_STEPS, octree=OCTREE, faces=MAX_FACES,
               views=VIEWS, view_res=VIEW_RES, out_dir=OUT_DIR, ref_dir=REF_DIR),
          open("/tmp/hy_settings.json", "w"))
os.environ["CUDA_VISIBLE_DEVICES"] = "0"
os.environ["MPLBACKEND"] = "Agg"
print("Prepared", f"{{REF_DIR}}/{fighter}/tpose_front.png", os.path.getsize(f"{{REF_DIR}}/{fighter}/tpose_front.png"), "bytes")""")

code("""%%bash
nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv
python --version; . /etc/os-release; echo "$PRETTY_NAME"
df -h /tmp /content | tail -n 2; free -g | head -n 2
which nvcc && nvcc --version | tail -n 2 || echo "no nvcc" """)

code("""%%bash
set -e
# Ensure a CUDA 12 nvcc is available (Colab usually already has CUDA 12.x in /usr/local/cuda)
if nvcc --version 2>/dev/null | grep -q "release 12\\."; then
  echo "Using preinstalled CUDA 12 nvcc: $(which nvcc)"
  nvcc --version | tail -n 2
else
  if [ ! -x /usr/local/cuda-12.8/bin/nvcc ]; then
    . /etc/os-release; REPO="ubuntu${VERSION_ID//./}"
    wget -q https://developer.download.nvidia.com/compute/cuda/repos/$REPO/x86_64/cuda-keyring_1.1-1_all.deb
    dpkg -i cuda-keyring_1.1-1_all.deb > /dev/null
    apt-get update -qq > /dev/null
    apt-get install -y -qq cuda-nvcc-12-8 cuda-cudart-dev-12-8 cuda-cccl-12-8 cuda-nvrtc-dev-12-8 \\
        libcublas-dev-12-8 libcusparse-dev-12-8 libcusolver-dev-12-8 libcurand-dev-12-8 > /dev/null
  fi
  /usr/local/cuda-12.8/bin/nvcc --version | tail -n 2
fi
apt-get install -y -qq libxrender1 libxxf86vm1 libxfixes3 libxi6 libxkbcommon0 libsm6 libgl1 libegl1 libglib2.0-0 > /dev/null || true""")

code("""%%bash
set -e
# Python 3.11 environment (bpy 4.2 needs 3.11; torch 2.5.1 + cu124 is Hunyuan's tested torch)
pip install -q uv
uv python install 3.11 > /dev/null
[ -x /tmp/hy/bin/python ] || uv venv -q /tmp/hy --python 3.11
export UV_PYTHON=/tmp/hy/bin/python
uv pip install -q torch==2.5.1 torchvision==0.20.1 --index-url https://download.pytorch.org/whl/cu124
uv pip install -q "setuptools<70" wheel pybind11==2.13.4 ninja==1.11.1.1 numpy==1.24.4
/tmp/hy/bin/python -c "import torch, sys; print(sys.version.split()[0], torch.__version__, torch.version.cuda, torch.cuda.is_available(), torch.cuda.get_device_name(0))" """)

code("""%%bash
set -e
export UV_PYTHON=/tmp/hy/bin/python MPLBACKEND=Agg
[ -d /tmp/Hunyuan3D-2.1 ] || git clone -q --depth 1 https://github.com/Tencent-Hunyuan/Hunyuan3D-2.1.git /tmp/Hunyuan3D-2.1
cd /tmp/Hunyuan3D-2.1 && git log -1 --format="Hunyuan3D-2.1 commit %h %cd"
grep -v -E '^(--extra-index-url|gradio|fastapi|uvicorn|deepspeed|cupy|open3d|pythreejs|tb_nightly|basicsr|realesrgan|bpy)' requirements.txt > /tmp/req.txt
uv pip install -q -r /tmp/req.txt
uv pip install -q bpy==4.2.23
uv pip install -q fast-simplification hf_xet "setuptools<70"
uv pip install -q --no-build-isolation basicsr==1.4.2
uv pip install -q --no-build-isolation realesrgan==0.3.0
/tmp/hy/bin/python -c "import pkg_resources, pytorch_lightning, diffusers, transformers, bpy, pymeshlab, xatlas, rembg; print('deps ok: diffusers', diffusers.__version__, 'transformers', transformers.__version__, 'bpy', bpy.app.version_string)" """)

code("""%%bash
set -e
export UV_PYTHON=/tmp/hy/bin/python MPLBACKEND=Agg
if [ -x /usr/local/cuda-12.8/bin/nvcc ]; then
  export CUDA_HOME=/usr/local/cuda-12.8
else
  export CUDA_HOME=/usr/local/cuda
fi
export PATH=$CUDA_HOME/bin:/tmp/hy/bin:$PATH TORCH_CUDA_ARCH_LIST=7.5 MAX_JOBS=4
cd /tmp/Hunyuan3D-2.1/hy3dpaint/custom_rasterizer
uv pip install -q --no-build-isolation .
cd ../DifferentiableRenderer
c++ -O3 -Wall -shared -std=c++11 -fPIC $(python -m pybind11 --includes) mesh_inpaint_processor.cpp \\
    -o mesh_inpaint_processor$(python -c "import sysconfig; print(sysconfig.get_config_var('EXT_SUFFIX'))")
mkdir -p ../ckpt
[ -f ../ckpt/RealESRGAN_x4plus.pth ] || wget -q https://github.com/xinntao/Real-ESRGAN/releases/download/v0.1.0/RealESRGAN_x4plus.pth -P ../ckpt
cd /tmp/Hunyuan3D-2.1
python -c "import torch, custom_rasterizer; import sys; sys.path.insert(0,'hy3dpaint'); from DifferentiableRenderer.mesh_inpaint_processor import meshVerticeInpaint; print('compiled extensions ok')"
python -c "import sys; sys.path[:0] = ['.', 'hy3dshape', 'hy3dpaint']; from torchvision_fix import apply_fix; apply_fix(); import hunyuanpaintpbr, textureGenPipeline, hy3dshape.pipelines; print('texture + shape code imports ok')" """)

code("""%%writefile /tmp/gen_hy.py
import gc, glob, json, os, shutil, sys, time, traceback

REPO = "/tmp/Hunyuan3D-2.1"
os.chdir(REPO)
sys.path.insert(0, REPO)
sys.path.insert(0, os.path.join(REPO, "hy3dshape"))
sys.path.insert(0, os.path.join(REPO, "hy3dpaint"))
from torchvision_fix import apply_fix

apply_fix()
import torch
from PIL import Image

S = json.load(open("/tmp/hy_settings.json"))
OUT = S["out_dir"]
REF = S["ref_dir"]
os.makedirs(OUT, exist_ok=True)


def mem(tag):
    print(f"[gpu] {tag}: peak {torch.cuda.max_memory_allocated() / 2**30:.1f} GB "
          f"(reserved {torch.cuda.memory_reserved() / 2**30:.1f} GB of "
          f"{torch.cuda.get_device_properties(0).total_memory / 2**30:.1f})", flush=True)


images = {os.path.basename(os.path.dirname(p)): p for p in glob.glob(f"{REF}/**/tpose_front.png", recursive=True)}
todo = [f for f in (S["fighters"] or sorted(images)) if f in images]
print("fighters:", todo, "| missing:", [f for f in S["fighters"] if f not in images], flush=True)
results = {}

# ---------- phase 1: shapes ----------
from hy3dshape.pipelines import Hunyuan3DDiTFlowMatchingPipeline
from hy3dshape.postprocessors import DegenerateFaceRemover, FaceReducer, FloaterRemover
from hy3dshape.rembg import BackgroundRemover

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
        mesh = shape_pipe(image=img, num_inference_steps=S["steps"], octree_resolution=S["octree"], num_chunks=8000,
                          generator=torch.manual_seed(S["seed"]))[0]
        mesh = FloaterRemover()(mesh)
        mesh = DegenerateFaceRemover()(mesh)
        mesh = FaceReducer()(mesh, max_facenum=S["faces"])
        mesh.export(os.path.join(OUT, f"{fid}_shape.glb"))
        results[fid] = {"shape_s": round(time.time() - t), "faces": int(len(mesh.faces))}
        print(f"SHAPE_OK {fid}: {len(mesh.faces)} faces in {time.time() - t:.0f}s", flush=True)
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
/tmp/hy/bin/python /tmp/gen_hy.py 2>&1 | grep -v -E "it/s\\]|s/it\\]|Diffusion Sampling|Volume Decoding" | tee /content/run.log
rc=${PIPESTATUS[0]}
ls -la /content/out || true
exit $rc""")

code("""import shutil, os
if os.path.isdir("/content/out"):
    shutil.make_archive("/content/out_models", "zip", "/content/out")
    print("out_models.zip", round(os.path.getsize("/content/out_models.zip") / 2**20, 2), "MB")
    print("COLAB_DONE")""")

nb = {
    "cells": cells,
    "metadata": {
        "accelerator": "GPU",
        "colab": {"gpuType": "T4", "provenance": []},
        "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
        "language_info": {"name": "python"},
    },
    "nbformat": 4,
    "nbformat_minor": 5,
}
with open(out_path, "w", encoding="utf-8") as f:
    json.dump(nb, f, indent=1)
print("wrote", out_path, len(cells), "cells,", os.path.getsize(out_path), "bytes")
