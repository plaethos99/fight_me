"""Builds kaggle/trellis2_t4_image_to_glb.ipynb (run with any Python 3)."""
import json, sys

cells = []
def md(s): cells.append({"cell_type": "markdown", "metadata": {}, "source": s.strip("\n").splitlines(True)})
def code(s): cells.append({"cell_type": "code", "metadata": {}, "execution_count": None, "outputs": [], "source": s.strip("\n").splitlines(True)})

md(r"""
# TRELLIS.2 on a Kaggle T4: picture to textured `.glb`

Turns a full-body character picture (T-pose, plain background) into a textured 3D model you can rig in **Mixamo**.

Kaggle's T4 is an older GPU (Turing), so this notebook changes three things from the official setup:
* attention runs on **xformers** instead of flash-attention (flash-attention needs a newer GPU);
* the transformer weights are converted from **bfloat16 to float16** after loading (the T4 has no bfloat16);
* only **one** of the two T4s is used (16 GB). TRELLIS.2's built-in low-VRAM mode moves each model onto the GPU only while it runs.

### Before you run it (one time)
1. **Kaggle:** verify your phone number (needed for internet). In the notebook's right panel, set **Accelerator → GPU T4 x2** and **Internet → On**.
2. **Hugging Face:** sign in at huggingface.co and accept the terms on the DINOv3 page (it is gated):
   https://huggingface.co/facebook/dinov3-vitl16-pretrain-lvd1689m.
   Then create a **Read** token at https://huggingface.co/settings/tokens.
   (Background removal uses `ZhengPeng7/BiRefNet`, MIT licence, no sign-up needed.)
3. **Kaggle secret:** in the notebook, **Add-ons → Secrets → Add secret**, label `HF_TOKEN`, paste the token, and tick it for this notebook.
4. **Your pictures:** **Add Input → Upload → New dataset** and upload your images (for example the whole `refs` folder). Every `tpose_front.png` is used, or every image if there are none.

The first run installs and compiles everything (about 20–40 minutes). At the end it saves the compiled parts in `/kaggle/working/wheels`. To skip compiling next time, click **Save Version**, then add this notebook's output as an input to the next session.
""")

code(r"""
# ===================== SETTINGS =====================
IMAGES      = []              # leave empty = every tpose_front.png in /kaggle/input (or every image if none)
RESOLUTION  = "512"           # "512" = fastest, safest on a T4.  "1024_cascade" = more detail, slower, may run out of memory
SEED        = 42
FACE_LIMIT  = 60000           # triangles in the exported model (keeps Mixamo uploads small)
TEXTURE_SIZE = 2048           # texture map size in pixels
OUT_DIR     = "/kaggle/working/out"
REMBG_MODEL = "ZhengPeng7/BiRefNet"   # background remover (MIT). The official default is briaai/RMBG-2.0 (gated, non-commercial)
# ====================================================

import os
# These must be set before torch is imported.
os.environ["CUDA_VISIBLE_DEVICES"] = "0"          # one T4: TRELLIS.2 does not split a model across GPUs
os.environ["ATTN_BACKEND"] = "xformers"           # no flash-attention on Turing
os.environ["SPARSE_ATTN_BACKEND"] = "xformers"
os.environ["SPARSE_CONV_BACKEND"] = "flex_gemm"
os.environ["PYTORCH_CUDA_ALLOC_CONF"] = "expandable_segments:True"
os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
# Kaggle's image ships CUDA 13; the extensions are compiled with CUDA 12.8 to match PyTorch 2.8 (cu128), installed below
os.environ["CUDA_HOME"] = "/usr/local/cuda-12.8"
os.environ["PATH"] = "/usr/local/cuda-12.8/bin:" + os.environ["PATH"]
os.environ["TORCH_CUDA_ARCH_LIST"] = "7.5"        # compile only for the T4
os.environ["MAX_JOBS"] = "4"
""")

code(r"""
# Check the GPU, the CUDA compiler and the Hugging Face token
import subprocess, shutil
print(subprocess.run(["nvidia-smi", "--query-gpu=name,memory.total,driver_version", "--format=csv"], capture_output=True, text=True).stdout)
print(subprocess.run("python --version; cat /etc/os-release | head -n 2; ls -d /usr/local/cuda*; "
                     "python -c 'import torch; print(\"preinstalled torch\", torch.__version__, torch.version.cuda)'",
                     shell=True, capture_output=True, text=True).stdout)

try:
    from kaggle_secrets import UserSecretsClient
    os.environ["HF_TOKEN"] = UserSecretsClient().get_secret("HF_TOKEN") or ""
except Exception as e:
    os.environ["HF_TOKEN"] = ""
    print("No HF_TOKEN secret yet:", type(e).__name__)
print("HF token loaded:", bool(os.environ["HF_TOKEN"]), "(installing and compiling still runs without it)")
""")

code(r"""
%%bash
# CUDA 12.8 compiler + PyTorch 2.8 (CUDA 12.8) with the xformers built for it, and TRELLIS.2's own requirements.
# Kaggle's image has CUDA 13 and Python 3.13: PyTorch's extension build needs the same CUDA major version as PyTorch.
set -e
if [ ! -x /usr/local/cuda-12.8/bin/nvcc ]; then
  . /etc/os-release
  REPO="ubuntu${VERSION_ID//./}"
  echo "installing the CUDA 12.8 compiler from NVIDIA's $REPO repository"
  wget -q "https://developer.download.nvidia.com/compute/cuda/repos/$REPO/x86_64/cuda-keyring_1.1-1_all.deb" -O /tmp/cuda-keyring.deb
  dpkg -i /tmp/cuda-keyring.deb > /dev/null
  apt-get update -qq > /dev/null
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
      cuda-nvcc-12-8 cuda-cudart-dev-12-8 cuda-cccl-12-8 cuda-nvrtc-dev-12-8 cuda-profiler-api-12-8 \
      libcublas-dev-12-8 libcusparse-dev-12-8 libcusolver-dev-12-8 libcurand-dev-12-8 > /dev/null
fi
/usr/local/cuda-12.8/bin/nvcc --version | tail -n 1
pip install -q torch==2.8.0 torchvision==0.23.0 --index-url https://download.pytorch.org/whl/cu128
# Kaggle preinstalls an xformers built for another PyTorch: replace it with the build for torch 2.8 (abi3, any Python 3)
pip install -q --force-reinstall --no-deps xformers==0.0.32.post2 --index-url https://download.pytorch.org/whl/cu128
pip install -q imageio imageio-ffmpeg tqdm easydict opencv-python-headless ninja trimesh \
               "transformers>=4.56" kornia timm zstandard safetensors huggingface_hub
pip install -q git+https://github.com/EasternJournalist/utils3d.git@9a4eb15e4021b67b12c460c7057d642626897ec8
python -c "import torch, xformers, xformers.ops; print('torch', torch.__version__, 'cuda', torch.version.cuda, '| xformers', xformers.__version__, '| gpu ok', torch.cuda.is_available())"
""")

code(r"""
%%bash
# TRELLIS.2 code and its compiled extensions (nvdiffrast, CuMesh, FlexGEMM, O-Voxel).
# If an earlier run's wheels are attached as an input, they are installed instead of compiling again.
set -e
[ -d /tmp/TRELLIS.2 ] || git clone -q -b main --recursive https://github.com/microsoft/TRELLIS.2.git /tmp/TRELLIS.2

SAVED=$(ls /kaggle/input/*/wheels/*.whl /kaggle/input/*/*/wheels/*.whl 2>/dev/null | head -n 20 || true)
if [ -n "$SAVED" ]; then
  echo "Installing saved wheels:"; echo "$SAVED"
  pip install -q --no-deps $SAVED
  mkdir -p /kaggle/working/wheels && cp $SAVED /kaggle/working/wheels/   # pass them on to the next version
else
  mkdir -p /tmp/extensions /kaggle/working/wheels
  cd /tmp/extensions
  [ -d nvdiffrast ] || git clone -q -b v0.4.0 https://github.com/NVlabs/nvdiffrast.git
  [ -d CuMesh ]     || git clone -q --recursive https://github.com/JeffreyXiang/CuMesh.git
  [ -d FlexGEMM ]   || git clone -q --recursive https://github.com/JeffreyXiang/FlexGEMM.git
  [ -d o-voxel ]    || cp -r /tmp/TRELLIS.2/o-voxel ./o-voxel
  for p in nvdiffrast CuMesh FlexGEMM o-voxel; do
    echo "=== compiling $p ($(date +%H:%M:%S))"
    pip wheel -q --no-build-isolation --no-deps -w /kaggle/working/wheels ./$p
  done
  pip install -q --no-deps /kaggle/working/wheels/*.whl
fi
# --no-deps: o-voxel asks for cumesh / flex_gemm "from GitHub", which clashes with the copies compiled above.
# Its ordinary dependencies:
pip install -q plyfile trimesh tqdm zstandard easydict filelock "triton>=3.2"
python -c "import nvdiffrast.torch, cumesh, flex_gemm, o_voxel; print('extensions OK')"
""")

code(r"""
# Load TRELLIS.2 and convert it for the T4
import sys, gc, glob, time
sys.path.insert(0, "/tmp/TRELLIS.2")
import torch
from huggingface_hub import login
if not os.environ.get("HF_TOKEN"):
    raise SystemExit("STOP: compiling is done (wheels saved), but there is no HF_TOKEN secret. "
                     "Add it under Add-ons -> Secrets, accept the DINOv3 terms on Hugging Face, and run again.")
login(token=os.environ["HF_TOKEN"])

assert torch.cuda.is_available(), "No GPU: set Accelerator to GPU T4 x2"
print(torch.cuda.get_device_name(0), "compute", torch.cuda.get_device_capability(0))

# FlexGEMM asks Triton for TF32 matmuls, which the T4 does not have
try:
    import flex_gemm.kernels.triton.spconv.config as fg_config
    fg_config.allow_tf32 = False
except Exception as e:
    print("note: could not switch off TF32 in FlexGEMM:", e)

from trellis2.pipelines import Trellis2ImageTo3DPipeline
from huggingface_hub import snapshot_download
import json

# Local copy of the model, with background removal switched from briaai/RMBG-2.0 (gated, non-commercial)
# to ZhengPeng7/BiRefNet (the same BiRefNet architecture, MIT licence, not gated).
MODEL_DIR = snapshot_download("microsoft/TRELLIS.2-4B", local_dir="/tmp/TRELLIS.2-4B")
cfg_path = os.path.join(MODEL_DIR, "pipeline.json")
cfg = json.load(open(cfg_path))
cfg["args"]["rembg_model"]["args"]["model_name"] = REMBG_MODEL
json.dump(cfg, open(cfg_path, "w"), indent=4)
pipeline = Trellis2ImageTo3DPipeline.from_pretrained(MODEL_DIR)

# The flow transformers are stored as bfloat16; the T4 cannot run that, so convert them to float16
converted = []
for name, model in pipeline.models.items():
    if getattr(model, "dtype", None) == torch.bfloat16 and hasattr(model, "convert_to"):
        model.convert_to(torch.float16)
        converted.append(name)
print("bfloat16 -> float16:", converted)

pipeline.low_vram = True   # each model goes onto the GPU only while it runs
pipeline.cuda()
print("pipeline ready")
""")

code(r"""
# Find the pictures
from PIL import Image
from IPython.display import display

def find_images():
    if IMAGES:
        return IMAGES
    tposes = sorted(glob.glob("/kaggle/input/**/tpose_front.png", recursive=True))
    if tposes:
        return tposes
    exts = (".png", ".jpg", ".jpeg", ".webp")
    return sorted(p for p in glob.glob("/kaggle/input/**/*", recursive=True) if p.lower().endswith(exts))

def name_for(path):
    stem = os.path.splitext(os.path.basename(path))[0]
    return os.path.basename(os.path.dirname(path)) if stem == "tpose_front" else stem

images = find_images()
if not images:  # nothing uploaded: use TRELLIS.2's sample so the notebook can still be tested
    images = ["/tmp/TRELLIS.2/assets/example_image/T.png"]
print(len(images), "picture(s):")
for p in images:
    print(" ", name_for(p), "<-", p)
""")

code(r"""
# Picture -> textured .glb, one at a time
import o_voxel
os.makedirs(OUT_DIR, exist_ok=True)
results = []

for path in images:
    name = name_for(path)
    out = os.path.join(OUT_DIR, f"{name}.glb")
    if os.path.exists(out):
        print(f"skip {name}: {out} exists"); continue
    print(f"\n=== {name} ===")
    t0 = time.time()
    try:
        cutout = pipeline.preprocess_image(Image.open(path))   # background removed and cropped
        cutout.save(os.path.join(OUT_DIR, f"{name}_cutout.png"))
        display(cutout.resize((256, 256)))
        mesh = pipeline.run(cutout, seed=SEED, pipeline_type=RESOLUTION, preprocess_image=False)[0]
        mesh.simplify(16777216)   # nvdiffrast limit
        glb = o_voxel.postprocess.to_glb(
            vertices=mesh.vertices, faces=mesh.faces, attr_volume=mesh.attrs, coords=mesh.coords,
            attr_layout=mesh.layout, voxel_size=mesh.voxel_size, aabb=[[-0.5, -0.5, -0.5], [0.5, 0.5, 0.5]],
            decimation_target=FACE_LIMIT, texture_size=TEXTURE_SIZE,
            remesh=True, remesh_band=1, remesh_project=0, verbose=True)
        glb.export(out)           # PNG textures (no WebP), so Blender and Mixamo can read them
        mb = os.path.getsize(out) / 1e6
        print(f"saved {out} ({mb:.1f} MB) in {time.time() - t0:.0f}s")
        results.append((name, "ok", out))
    except torch.cuda.OutOfMemoryError:
        print(f"{name}: out of GPU memory. Use RESOLUTION = '512' (or restart the kernel and retry).")
        results.append((name, "out of memory", None))
    except Exception as e:
        print(f"{name}: failed: {type(e).__name__}: {e}")
        results.append((name, "failed", None))
    finally:
        for v in ("mesh", "glb", "cutout"):
            globals().pop(v, None)
        gc.collect(); torch.cuda.empty_cache()

print("\nSummary:")
for r in results:
    print(" ", *r)
""")

code(r"""
# Pack the models for download (Output tab -> out_models.zip)
import shutil
zip_path = shutil.make_archive("/kaggle/working/out_models", "zip", OUT_DIR)
print("download:", zip_path)
""")

md(r"""
### Next: rig in Mixamo
Download `out_models.zip` and unzip it on your PC. Then convert each `.glb` to an FBX with Blender (the `glb_to_mixamo.py` script that came with this notebook), and upload the FBX at https://www.mixamo.com.

### If something goes wrong
| Problem | What to try |
|---|---|
| `401` / `gated repo` while loading | Accept the terms on the DINOv3 page above and check the `HF_TOKEN` secret is ticked for this notebook. |
| Out of GPU memory | Keep `RESOLUTION = "512"`, restart the kernel (Run → Restart) and run again. |
| A compile step fails | Read the first `error:` line in that cell's output. Usually the CUDA version: the notebook needs a CUDA 12 `nvcc`. |
| Triton or FlexGEMM error during generation | Try the other sparse-convolution backend: `pip install spconv-cu120`, set `os.environ["SPARSE_CONV_BACKEND"] = "spconv"` in the settings cell, then restart and rerun. |
| Model is black, empty or noisy | float16 can overflow on some pictures: try another `SEED`, or a cleaner picture (whole body, plain background, arms away from the body). |
| Model includes a logo or sparkle from the picture's corner | Crop it out of the picture, or check `<name>_cutout.png` before trusting the model. |
""")

nb = {"cells": cells, "metadata": {"kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
      "language_info": {"name": "python"}, "kaggle": {"accelerator": "nvidiaTeslaT4", "isInternetEnabled": True, "isGpuEnabled": True}},
      "nbformat": 4, "nbformat_minor": 5}
for i, c in enumerate(nb["cells"]):
    c["id"] = f"cell-{i:02d}"
with open(sys.argv[1], "w", encoding="utf-8") as f:
    json.dump(nb, f, indent=1, ensure_ascii=False)
print("wrote", sys.argv[1], len(cells), "cells")
