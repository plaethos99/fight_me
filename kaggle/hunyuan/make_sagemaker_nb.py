"""
Generates a clean, non-root (no apt-get/sudo) Amazon SageMaker Studio Lab (T4 GPU)
notebook for Hunyuan3D 2.1.
Usage:
    python kaggle/hunyuan/make_sagemaker_nb.py kaggle/hunyuan/hunyuan21_sagemaker_t4.ipynb
"""
import json
import sys

out_path = sys.argv[1] if len(sys.argv) > 1 else "kaggle/hunyuan/hunyuan21_sagemaker_t4.ipynb"
cells = []


def md(src):
    cells.append({"cell_type": "markdown", "metadata": {}, "source": src})


def code(src):
    cells.append({"cell_type": "code", "metadata": {}, "execution_count": None, "outputs": [], "source": src})


md("""# Hunyuan3D 2.1 on Amazon SageMaker Studio Lab (T4 GPU)
Upload `refs_tpose.zip` into the same folder as this notebook, select **GPU** runtime (T4, 4h session), and **Run All Cells**.
- Uses `/tmp` for venv, repo, and HF cache so your 15 GB persistent storage stays clean.
- Saves finished `.glb` models to `./out/<fighter>.glb` (persistent!) and skips fighters that already have `<fighter>.glb`.""")

code("""# ---- settings ----
# Default: remaining 9 fighters (skipping mma which is already done).
# Already-finished fighters in ./out/<id>.glb are automatically skipped on resume.
FIGHTERS = ["bjj", "boxing", "capoeira", "kalari", "karate", "kungfu", "muaythai", "tkd", "wrestling"]
SEED = 1234
SHAPE_STEPS = 50
OCTREE = 256
MAX_FACES = 40000
VIEWS = 6
VIEW_RES = 512
REF_ZIP = "refs_tpose.zip"
REF_DIR = "/tmp/refs"
OUT_DIR = os.path.abspath("out") if "os" in dir() else None

import json, os, zipfile
OUT_DIR = os.path.abspath("out")
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(REF_DIR, exist_ok=True)
if os.path.isfile(REF_ZIP):
    with zipfile.ZipFile(REF_ZIP) as zf:
        zf.extractall(REF_DIR)
    print("Extracted", REF_ZIP, "->", REF_DIR)
else:
    print("WARNING: refs_tpose.zip not found in", os.getcwd())

json.dump(dict(fighters=FIGHTERS, seed=SEED, steps=SHAPE_STEPS, octree=OCTREE, faces=MAX_FACES,
               views=VIEWS, view_res=VIEW_RES, out_dir=OUT_DIR, ref_dir=REF_DIR),
          open("/tmp/hy_settings.json", "w"))
os.environ["CUDA_VISIBLE_DEVICES"] = "0"
os.environ["MPLBACKEND"] = "Agg"
print(open("/tmp/hy_settings.json").read())""")

code("""%%bash
nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv
python --version; uname -a
df -h /tmp "$HOME" | tail -n 2; free -g | head -n 2
which nvcc && nvcc --version | tail -n 2 || echo "no system nvcc"
which conda mamba || true""")

code("""%%bash
set -e
# Non-root CUDA 12 nvcc check: use system CUDA 12 nvcc if present, else install cuda-nvcc 12.4 via conda into /tmp/cuda12
if nvcc --version 2>/dev/null | grep -q "release 12\\."; then
  echo "Using system CUDA 12 nvcc: $(which nvcc)"
elif [ -x /tmp/cuda12/bin/nvcc ]; then
  echo "Using existing /tmp/cuda12/bin/nvcc"
else
  echo "Installing CUDA 12.4 toolkit via conda into /tmp/cuda12 (no root needed)..."
  conda create -y -q -p /tmp/cuda12 -c nvidia/label/cuda-12.4.1 cuda-nvcc cuda-cudart-dev cuda-cccl cuda-nvrtc-dev libcublas-dev libcusparse-dev libcusolver-dev libcurand-dev
fi
if [ -x /tmp/cuda12/bin/nvcc ]; then
  /tmp/cuda12/bin/nvcc --version | tail -n 2
else
  nvcc --version | tail -n 2
fi""")

code("""%%bash
set -e
# Python 3.11 environment in /tmp/hy (keeps persistent home dir clean)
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
if [ -x /tmp/cuda12/bin/nvcc ]; then
  export CUDA_HOME=/tmp/cuda12
else
  export CUDA_HOME=$(dirname $(dirname $(which nvcc)))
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
requested = [f for f in (S["fighters"] or sorted(images)) if f in images]
todo = [f for f in requested if not os.path.isfile(os.path.join(OUT, f"{f}.glb"))]
print("fighters:", todo, "| already done:", [f for f in requested if f not in todo], flush=True)
results = {}

# ---------- phase 1: shapes ----------
from hy3dshape.pipelines import Hunyuan3DDiTFlowMatchingPipeline
from hy3dshape.postprocessors import DegenerateFaceRemover, FaceReducer, FloaterRemover
from hy3dshape.rembg import BackgroundRemover

need_shapes = [f for f in todo if not os.path.isfile(os.path.join(OUT, f"{f}_shape.glb"))]
if need_shapes:
    t0 = time.time()
    shape_pipe = Hunyuan3DDiTFlowMatchingPipeline.from_pretrained("tencent/Hunyuan3D-2.1")
    rembg = BackgroundRemover()
    print(f"shape model loaded in {time.time() - t0:.0f}s", flush=True)
    mem("shape model loaded")
    for fid in need_shapes:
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
if todo:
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
        results.setdefault(fid, {})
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
ORIG="$PWD"
cd /tmp/Hunyuan3D-2.1
export HF_HOME=/tmp/hf PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True CUDA_VISIBLE_DEVICES=0 MPLBACKEND=Agg
/tmp/hy/bin/python /tmp/gen_hy.py 2>&1 | grep -v -E "it/s\\]|s/it\\]|Diffusion Sampling|Volume Decoding" | tee "$ORIG/run.log"
rc=${PIPESTATUS[0]}
ls -la "$ORIG/out" || true
exit $rc""")

code("""import shutil, os
if os.path.isdir("out"):
    shutil.make_archive("out_models", "zip", "out")
    print("out_models.zip", round(os.path.getsize("out_models.zip") / 2**20, 2), "MB")
    print("SAGEMAKER_DONE")""")

nb = {
    "cells": cells,
    "metadata": {
        "kernelspec": {"display_name": "Python 3 (ipykernel)", "language": "python", "name": "python3"},
        "language_info": {"name": "python"},
    },
    "nbformat": 4,
    "nbformat_minor": 5,
}
with open(out_path, "w", encoding="utf-8") as f:
    json.dump(nb, f, indent=1)
print("wrote", out_path, len(cells), "cells")
