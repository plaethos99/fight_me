"""Builds colab/FightMe_TRELLIS2_Colab.ipynb: TRELLIS.2 picture -> textured .glb on Google Colab.

Run with any Python 3:  python colab/make_colab_nb.py colab/FightMe_TRELLIS2_Colab.ipynb
Based on kaggle/make_nb.py (the T4 version); on Colab's A100 / L4 / H100 it runs the models as designed
(bfloat16), at higher detail, and caches the compiled extensions on Google Drive.
"""
import json
import sys

cells = []


def md(s):
    cells.append({"cell_type": "markdown", "metadata": {}, "source": s.strip("\n").splitlines(True)})


def code(s):
    cells.append({"cell_type": "code", "metadata": {}, "execution_count": None, "outputs": [], "source": s.strip("\n").splitlines(True)})


md(r"""
# FIGHT ME: TRELLIS.2 on Google Colab (picture to textured 3D model)

Turns each fighter's full-body T-pose picture into a textured `.glb` with Microsoft **TRELLIS.2** (MIT licence).
The models come back to the FIGHT ME pipeline on your PC (weld, rig with fists, into the game).

### One-time setup
1. **Runtime:** *Runtime → Change runtime type →* **A100 GPU** (best), or **L4**/**H100**. A T4 also works but slowly and at lower detail.
2. **Hugging Face** (free account): accept the terms on the gated DINOv3 page
   https://huggingface.co/facebook/dinov3-vitl16-pretrain-lvd1689m, then create a **Read** token at
   https://huggingface.co/settings/tokens.
3. **Colab secret:** click the 🔑 **Secrets** icon in the left bar, **Add new secret**, name `HF_TOKEN`, paste the token, and switch on *Notebook access*.
4. **Pictures:** in Google Drive make a folder **`MyDrive/FightMe`** and upload **`FightMe_refs.zip`** into it (the notebook unzips it). Or upload any folder of pictures as `MyDrive/FightMe/refs`.

Then **Runtime → Run all**. Allow the Google Drive access prompt when it appears.

* **First session:** installing and compiling takes about 15–25 minutes. The compiled parts are saved to `MyDrive/FightMe/trellis2_wheels`, so later sessions skip it.
* **Generating:** about 1–3 minutes per fighter on an A100 at the default detail.
* **Results:** `MyDrive/FightMe/trellis2_out/` (one `.glb` per fighter and seed, plus the cut-out picture), and `trellis2_out.zip` for one download.
""")

code(r"""
# ===================== SETTINGS =====================
DRIVE_DIR    = "/content/drive/MyDrive/FightMe"   # pictures in DRIVE_DIR/refs (or DRIVE_DIR/FightMe_refs.zip)
ONLY         = []           # e.g. ["mma", "muaythai"] to do just these fighters; empty = all
SEEDS        = [42]         # more seeds = more variants per fighter to choose from, e.g. [42, 7, 123]
RESOLUTION   = "auto"       # "auto" picks by GPU. Or "512" (fast) / "1024_cascade" (detailed) / "1536_cascade" (most detail, 80 GB GPUs)
FACE_LIMIT   = 150000       # triangles in the exported model (the PC pipeline reduces it again for the game)
TEXTURE_SIZE = 2048         # texture map size in pixels (4096 = sharper, bigger files)
REMBG_MODEL  = "ZhengPeng7/BiRefNet"   # background remover (MIT). The official default briaai/RMBG-2.0 is gated + non-commercial
SKIP_EXISTING = True        # don't redo a fighter+seed whose .glb is already in the output folder
# ====================================================

import os, subprocess
cc = subprocess.run(["nvidia-smi", "--query-gpu=compute_cap", "--format=csv,noheader"], capture_output=True, text=True).stdout.strip().splitlines()
assert cc, "No GPU: Runtime -> Change runtime type -> A100 GPU (or L4 / T4)"
CC = cc[0].strip()                       # e.g. "8.0" A100, "8.9" L4, "9.0" H100, "7.5" T4
BF16 = float(CC) >= 8.0                  # Ampere and newer run TRELLIS.2's bfloat16 weights natively
os.environ["ATTN_BACKEND"] = "xformers"          # prebuilt for this PyTorch; no hour-long flash-attention compile
os.environ["SPARSE_ATTN_BACKEND"] = "xformers"
os.environ["SPARSE_CONV_BACKEND"] = "flex_gemm"
os.environ["PYTORCH_CUDA_ALLOC_CONF"] = "expandable_segments:True"
os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
os.environ["CUDA_HOME"] = "/usr/local/cuda-12.8"  # the extensions are compiled with CUDA 12.8 to match PyTorch 2.8 (cu128)
os.environ["PATH"] = "/usr/local/cuda-12.8/bin:" + os.environ["PATH"]
os.environ["TORCH_CUDA_ARCH_LIST"] = CC           # compile only for this GPU
ram_gb = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES") / 1e9
os.environ["MAX_JOBS"] = "8" if ram_gb > 40 else "2"   # 12 GB sessions run out of RAM compiling with 8 jobs
WHEELS = f"{DRIVE_DIR}/trellis2_wheels/torch2.8_cu128_sm{CC.replace('.', '')}"
print("GPU compute capability", CC, "| bfloat16:", BF16, "| wheel cache:", WHEELS)
""")

code(r"""
# Google Drive, GPU details and the Hugging Face token
from google.colab import drive
drive.mount("/content/drive")
os.makedirs(DRIVE_DIR, exist_ok=True)
print(subprocess.run(["nvidia-smi", "--query-gpu=name,memory.total,driver_version", "--format=csv"], capture_output=True, text=True).stdout)
print(subprocess.run("python --version; ls -d /usr/local/cuda*", shell=True, capture_output=True, text=True).stdout)
try:
    from google.colab import userdata
    os.environ["HF_TOKEN"] = userdata.get("HF_TOKEN") or ""
except Exception as e:
    os.environ["HF_TOKEN"] = ""
    print("No HF_TOKEN secret yet:", type(e).__name__)
print("HF token loaded:", bool(os.environ["HF_TOKEN"]), "(installing and compiling still runs without it)")
""")

code(r"""
%%bash
# CUDA 12.8 compiler + PyTorch 2.8 (CUDA 12.8) with the xformers built for it, and TRELLIS.2's Python requirements.
# PyTorch's extension build needs the same CUDA version as PyTorch, whatever the Colab image ships.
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
pip install -q --force-reinstall --no-deps xformers==0.0.32.post2 --index-url https://download.pytorch.org/whl/cu128
# Colab's preinstalled torchaudio is built for its own PyTorch and breaks `import transformers` after the switch
pip uninstall -y -q torchaudio || true
pip install -q imageio imageio-ffmpeg tqdm easydict opencv-python-headless ninja trimesh \
               "transformers>=4.56" kornia timm zstandard safetensors huggingface_hub
pip install -q git+https://github.com/EasternJournalist/utils3d.git@9a4eb15e4021b67b12c460c7057d642626897ec8
python -c "import torch, xformers, xformers.ops; print('torch', torch.__version__, 'cuda', torch.version.cuda, '| xformers', xformers.__version__, '| gpu ok', torch.cuda.is_available())"
""")

code(r"""
# TRELLIS.2 code and its compiled extensions (nvdiffrast, CuMesh, FlexGEMM, O-Voxel).
# Compiled once per GPU type and cached on Google Drive; later sessions install the cached wheels.
import glob
os.environ["WHEELS"] = WHEELS
r = subprocess.run(r'''
set -e
[ -d /content/TRELLIS.2 ] || git clone -q -b main --recursive https://github.com/microsoft/TRELLIS.2.git /content/TRELLIS.2
mkdir -p "$WHEELS"
N=$(ls "$WHEELS"/*.whl 2>/dev/null | wc -l)
if [ "$N" -ge 4 ]; then
  echo "Installing $N cached wheels from Drive"
  pip install -q --no-deps "$WHEELS"/*.whl
else
  echo "Compiling (first session on this GPU type: about 10-20 minutes)"
  mkdir -p /content/ext && cd /content/ext
  [ -d nvdiffrast ] || git clone -q -b v0.4.0 https://github.com/NVlabs/nvdiffrast.git
  [ -d CuMesh ]     || git clone -q --recursive https://github.com/JeffreyXiang/CuMesh.git
  [ -d FlexGEMM ]   || git clone -q --recursive https://github.com/JeffreyXiang/FlexGEMM.git
  [ -d o-voxel ]    || cp -r /content/TRELLIS.2/o-voxel ./o-voxel
  for p in nvdiffrast CuMesh FlexGEMM o-voxel; do
    echo "=== compiling $p ($(date +%H:%M:%S))"
    pip wheel -q --no-build-isolation --no-deps -w /content/wheels ./$p
  done
  pip install -q --no-deps /content/wheels/*.whl
  cp /content/wheels/*.whl "$WHEELS"/
  echo "wheels cached to $WHEELS"
fi
# --no-deps above: o-voxel asks for cumesh / flex_gemm "from GitHub", which clashes with the copies compiled here
pip install -q plyfile trimesh tqdm zstandard easydict filelock "triton>=3.2"
python -c "import nvdiffrast.torch, cumesh, flex_gemm, o_voxel; print('extensions OK')"
''', shell=True, executable="/bin/bash", capture_output=True, text=True)
print(r.stdout[-4000:])
if r.returncode != 0:
    print(r.stderr[-6000:])
    raise SystemExit("A compile step failed: the first 'error:' line above says why.")
""")

code(r"""
# Load TRELLIS.2
import sys, gc, time, json
sys.path.insert(0, "/content/TRELLIS.2")
import torch
from huggingface_hub import login, snapshot_download
if not os.environ.get("HF_TOKEN"):
    raise SystemExit("STOP: everything is installed (and cached on Drive), but there is no HF_TOKEN secret. "
                     "Add it (key icon in the left bar), accept the DINOv3 terms on Hugging Face, then run this cell again.")
login(token=os.environ["HF_TOKEN"])
assert torch.cuda.is_available()
gpu_gb = torch.cuda.get_device_properties(0).total_memory / 1e9
print(torch.cuda.get_device_name(0), f"{gpu_gb:.0f} GB, compute {CC}")

if not BF16:   # T4: FlexGEMM would ask Triton for TF32, which Turing lacks
    try:
        import flex_gemm.kernels.triton.spconv.config as fg_config
        fg_config.allow_tf32 = False
    except Exception as e:
        print("note: could not switch off TF32 in FlexGEMM:", e)

from trellis2.pipelines import Trellis2ImageTo3DPipeline
# Local copy of the model with background removal switched to BiRefNet (MIT, not gated)
MODEL_DIR = snapshot_download("microsoft/TRELLIS.2-4B", local_dir="/content/TRELLIS.2-4B")
cfg_path = os.path.join(MODEL_DIR, "pipeline.json")
cfg = json.load(open(cfg_path))
cfg["args"]["rembg_model"]["args"]["model_name"] = REMBG_MODEL
json.dump(cfg, open(cfg_path, "w"), indent=4)
pipeline = Trellis2ImageTo3DPipeline.from_pretrained(MODEL_DIR)

if not BF16:   # T4 only: the weights are bfloat16, which it cannot run
    for name, model in pipeline.models.items():
        if getattr(model, "dtype", None) == torch.bfloat16 and hasattr(model, "convert_to"):
            model.convert_to(torch.float16)
    print("converted to float16 for the T4")

pipeline.low_vram = gpu_gb < 30          # A100/H100 keep every model on the GPU (faster)
pipeline.cuda()
if RESOLUTION == "auto":
    RESOLUTION = "1536_cascade" if gpu_gb > 70 else ("1024_cascade" if gpu_gb > 20 else "512")
print("pipeline ready | low_vram:", pipeline.low_vram, "| resolution:", RESOLUTION)
""")

code(r"""
# Find the pictures (unzips FightMe_refs.zip from Drive the first time)
import zipfile
from PIL import Image
from IPython.display import display

refs = f"{DRIVE_DIR}/refs"
z = f"{DRIVE_DIR}/FightMe_refs.zip"
if not os.path.isdir(refs) and not os.path.exists(z):
    from google.colab import files
    print("No pictures on Drive yet: click 'Choose Files' below and pick FightMe_refs.zip (Fight_me/colab on the PC)")
    up = files.upload()
    for fn, data in up.items():
        open(z if fn.lower().endswith(".zip") else f"{DRIVE_DIR}/{fn}", "wb").write(data)
    print("saved to Drive:", list(up))
if not os.path.isdir(refs) and os.path.exists(z):
    zipfile.ZipFile(z).extractall(DRIVE_DIR)
    print("unzipped", z)

def name_for(path):
    stem = os.path.splitext(os.path.basename(path))[0]
    return os.path.basename(os.path.dirname(path)) if stem == "tpose_front" else stem

images = sorted(glob.glob(f"{refs}/**/tpose_front.png", recursive=True))
if not images:
    exts = (".png", ".jpg", ".jpeg", ".webp")
    images = sorted(p for p in glob.glob(f"{refs}/**/*", recursive=True) if p.lower().endswith(exts))
if ONLY:
    images = [p for p in images if name_for(p) in ONLY]
if not images:
    images = ["/content/TRELLIS.2/assets/example_image/T.png"]
    print("No pictures found in", refs, "- using TRELLIS.2's sample so the notebook can still be tested")
print(len(images), "picture(s):")
for p in images:
    print(" ", name_for(p), "<-", p)
""")

code(r"""
# Picture -> textured .glb, one fighter (and seed) at a time, saved straight to Google Drive
import o_voxel
OUT_DIR = f"{DRIVE_DIR}/trellis2_out"
os.makedirs(OUT_DIR, exist_ok=True)
results = []
for path in images:
    name = name_for(path)
    cutout = None
    for seed in SEEDS:
        out = os.path.join(OUT_DIR, f"{name}_seed{seed}.glb")
        if SKIP_EXISTING and os.path.exists(out):
            print(f"skip {name} seed {seed}: already done"); results.append((name, seed, "exists")); continue
        print(f"\n=== {name}  seed {seed}  ({RESOLUTION}) ===")
        t0 = time.time()
        try:
            if cutout is None:
                cutout = pipeline.preprocess_image(Image.open(path))     # background removed and cropped
                cutout.save(os.path.join(OUT_DIR, f"{name}_cutout.png"))
                display(cutout.resize((256, 256)))
            mesh = pipeline.run(cutout, seed=seed, pipeline_type=RESOLUTION, preprocess_image=False)[0]
            mesh.simplify(16777216)   # nvdiffrast limit
            glb = o_voxel.postprocess.to_glb(
                vertices=mesh.vertices, faces=mesh.faces, attr_volume=mesh.attrs, coords=mesh.coords,
                attr_layout=mesh.layout, voxel_size=mesh.voxel_size, aabb=[[-0.5, -0.5, -0.5], [0.5, 0.5, 0.5]],
                decimation_target=FACE_LIMIT, texture_size=TEXTURE_SIZE,
                remesh=True, remesh_band=1, remesh_project=0, verbose=False)
            glb.export(out)           # PNG textures (no WebP), so Blender reads them directly
            print(f"saved {out} ({os.path.getsize(out) / 1e6:.1f} MB) in {time.time() - t0:.0f}s")
            results.append((name, seed, "ok"))
        except torch.cuda.OutOfMemoryError:
            print(f"{name}: out of GPU memory at {RESOLUTION}. Set RESOLUTION = '1024_cascade' or '512', restart and rerun.")
            results.append((name, seed, "out of memory"))
        except Exception as e:
            print(f"{name}: failed: {type(e).__name__}: {e}")
            results.append((name, seed, "failed"))
        finally:
            for v in ("mesh", "glb"):
                globals().pop(v, None)
            gc.collect(); torch.cuda.empty_cache()
print("\nSummary:")
for r in results:
    print(" ", *r)
""")

code(r"""
# One zip of everything, in Drive (MyDrive/FightMe/trellis2_out.zip): download it and put it in Fight_me/colab/ on the PC
import shutil
zip_path = shutil.make_archive(f"{DRIVE_DIR}/trellis2_out", "zip", OUT_DIR)
print("ready:", zip_path, f"({os.path.getsize(zip_path) / 1e6:.0f} MB)")
""")

md(r"""
### Next, on the PC
Download `MyDrive/FightMe/trellis2_out.zip` into `Fight_me/colab/` and tell Claude it's there. The models then get welded,
rigged (with fists) and put into the game, with renders to compare against the current ones.

### If something goes wrong
| Problem | What to try |
|---|---|
| `401` / `gated repo` while loading | Accept the terms on the DINOv3 page above, and check the `HF_TOKEN` secret has *Notebook access* switched on. |
| Out of GPU memory | Set `RESOLUTION = "1024_cascade"` (or `"512"`), then *Runtime → Restart session* and *Run all*. |
| A compile step fails | The cell prints the error; usually the CUDA compiler. Delete `MyDrive/FightMe/trellis2_wheels` if a half-finished cache is there, then rerun. |
| Session disconnects mid-batch | Just *Run all* again: finished fighters are skipped (`SKIP_EXISTING`) and the compiled parts come from Drive. |
| Model has a floor slab, logo or sparkle from the picture | Check `<name>_cutout.png`; try another seed (add it to `SEEDS`). |
""")

nb = {"cells": cells,
      "metadata": {"kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
                   "language_info": {"name": "python"},
                   "accelerator": "GPU",
                   "colab": {"provenance": [], "gpuType": "A100", "machine_shape": "hm"}},
      "nbformat": 4, "nbformat_minor": 5}
for i, c in enumerate(nb["cells"]):
    c["id"] = f"cell-{i:02d}"
with open(sys.argv[1], "w", encoding="utf-8") as f:
    json.dump(nb, f, indent=1, ensure_ascii=False)
print("wrote", sys.argv[1], len(cells), "cells")
