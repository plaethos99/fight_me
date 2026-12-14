"""Builds colab/FightMe_TRELLIS2_UniRig_Colab.ipynb:
Full TRELLIS-Studio-style pipeline on Google Colab:
  Stage 1: Microsoft TRELLIS.2 (image -> textured .glb)
  Stage 2: VAST-AI UniRig (textured .glb -> AI skeleton + neural skinning weights -> rigged .glb)

TRELLIS.2 and UniRig run in isolated environments (TRELLIS.2 on system Python with torch 2.8 cu128;
UniRig in a uv Python 3.11 venv with torch 2.4.1 cu124 + prebuilt spconv/torch_scatter/bpy)
so their dependencies never conflict.

Run with any Python 3:
  python colab/make_trellis2_unirig_nb.py colab/FightMe_TRELLIS2_UniRig_Colab.ipynb
"""
import json
import sys

cells = []


def md(s):
    cells.append({
        "cell_type": "markdown",
        "metadata": {},
        "source": s.strip("\n").splitlines(True),
    })


def code(s):
    cells.append({
        "cell_type": "code",
        "metadata": {},
        "execution_count": None,
        "outputs": [],
        "source": s.strip("\n").splitlines(True),
    })


md(r"""
# FIGHT ME: TRELLIS.2 + UniRig on Google Colab (TRELLIS Studio Pipeline)

Generates textured 3D fighters from your T-pose reference pictures with **Microsoft TRELLIS.2** (MIT),
then automatically predicts a humanoid skeleton and neural skinning weights with **VAST-AI UniRig** (MIT)
— the same two-model pipeline used inside TRELLIS Studio, running cleanly on Google Colab Linux GPUs.

### One-time setup
1. **Runtime:** *Runtime -> Change runtime type ->* **A100 GPU** (best), or **L4** / **H100**.
2. **Hugging Face** (free account):
   - Accept the gated DINOv3 terms: https://huggingface.co/facebook/dinov3-vitl16-pretrain-lvd1689m
   - Create a **Read** token at https://huggingface.co/settings/tokens
3. **Colab secret:** click the key icon (**Secrets**) in the left sidebar -> **Add new secret** -> name `HF_TOKEN`, paste your token, and turn on **Notebook access**.
4. **Pictures:** in Google Drive create **`MyDrive/FightMe`** and upload **`FightMe_refs.zip`** (from `Fight_me/colab/`).
   *(If you already have `.glb` meshes you just want to re-rig with UniRig, put them in `MyDrive/FightMe/trellis2_out/` and set `RUN_TRELLIS2 = False` below.)*

Then click **Runtime -> Run all** and allow Google Drive access.

### Outputs on Google Drive
- `MyDrive/FightMe/trellis2_out/<fighter>_seed<N>.glb` — textured unrigged meshes from TRELLIS.2
- `MyDrive/FightMe/unirig_out/<fighter>_seed<N>_rigged.glb` — **rigged & AI-skinned GLBs** (plus `_skeleton.fbx` and `_skin.fbx`)
- `MyDrive/FightMe/trellis2_unirig_out.zip` — single zip to download into `Fight_me/colab/` on your PC
""")

code(r"""
# ===================== SETTINGS =====================
DRIVE_DIR     = "/content/drive/MyDrive/FightMe"   # FightMe_refs.zip or refs/ goes here
ONLY          = []            # e.g. ["mma"] for a fast 1-fighter test; [] = all 10 fighters
SEEDS         = [42]          # TRELLIS.2 seeds, e.g. [42] or [42, 7]
RUN_TRELLIS2  = True          # Stage 1: image -> textured .glb (set False to only run UniRig on existing GLBs)
RUN_UNIRIG    = True          # Stage 2: textured .glb -> AI skeleton + neural skinning -> rigged .glb
RESOLUTION    = "auto"        # "auto" (1536 on 80GB, 1024 on 24-40GB, 512 on T4), or "512" / "1024_cascade" / "1536_cascade"
FACE_LIMIT    = 50000         # 40k-50k triangles: crisp detail + fast, clean UniRig skinning + smooth Godot FPS
TEXTURE_SIZE  = 2048          # 2048 (balanced) or 4096 (sharper, larger files)
REMBG_MODEL   = "ZhengPeng7/BiRefNet"  # MIT background remover (official RMBG-2.0 is gated + non-commercial)
UNIRIG_SEED   = 42            # random seed for UniRig skeleton generation
SKIP_EXISTING = True          # resume safely if Colab disconnects
# ====================================================

import os, subprocess
cc = subprocess.run(
    ["nvidia-smi", "--query-gpu=compute_cap", "--format=csv,noheader"],
    capture_output=True, text=True,
).stdout.strip().splitlines()
assert cc, "No GPU detected: go to Runtime -> Change runtime type -> A100 (or L4 / H100)."
CC = cc[0].strip()
BF16 = float(CC) >= 8.0
os.environ["ATTN_BACKEND"] = "xformers"
os.environ["SPARSE_ATTN_BACKEND"] = "xformers"
os.environ["SPARSE_CONV_BACKEND"] = "flex_gemm"
os.environ["PYTORCH_CUDA_ALLOC_CONF"] = "expandable_segments:True"
os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
os.environ["CUDA_HOME"] = "/usr/local/cuda-12.8"
os.environ["PATH"] = "/usr/local/cuda-12.8/bin:" + os.environ["PATH"]
os.environ["TORCH_CUDA_ARCH_LIST"] = CC
ram_gb = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES") / 1e9
os.environ["MAX_JOBS"] = "8" if ram_gb > 40 else "2"
WHEELS = f"{DRIVE_DIR}/trellis2_wheels/torch2.8_cu128_sm{CC.replace('.', '')}"
print(f"GPU compute capability: {CC} | bfloat16: {BF16} | RAM: {ram_gb:.0f} GB")
print(f"Stages -> TRELLIS.2: {RUN_TRELLIS2} | UniRig: {RUN_UNIRIG}")
""")

code(r"""
# Mount Google Drive, check GPU, and load HF_TOKEN from Colab Secrets
from google.colab import drive
drive.mount("/content/drive")
os.makedirs(DRIVE_DIR, exist_ok=True)
print(subprocess.run(
    ["nvidia-smi", "--query-gpu=name,memory.total,driver_version", "--format=csv"],
    capture_output=True, text=True,
).stdout)
try:
    from google.colab import userdata
    os.environ["HF_TOKEN"] = userdata.get("HF_TOKEN") or ""
except Exception as e:
    os.environ["HF_TOKEN"] = ""
    print("No HF_TOKEN secret found:", type(e).__name__)
print("HF_TOKEN loaded:", bool(os.environ["HF_TOKEN"]))
""")

md(r"""
---
## Stage 1: Microsoft TRELLIS.2 (Image -> Textured 3D `.glb`)
*(Skipped automatically if `RUN_TRELLIS2 = False`.)*
""")

code(r"""
# Install CUDA 12.8 compiler + PyTorch 2.8 (cu128) + xformers for TRELLIS.2
if not RUN_TRELLIS2:
    print("RUN_TRELLIS2 is False -> skipping TRELLIS.2 install.")
else:
    r = subprocess.run(r'''
set -e
if [ ! -x /usr/local/cuda-12.8/bin/nvcc ]; then
  . /etc/os-release
  REPO="ubuntu${VERSION_ID//./}"
  echo "Installing CUDA 12.8 compiler from NVIDIA $REPO..."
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
pip uninstall -y -q torchaudio || true
pip install -q imageio imageio-ffmpeg tqdm easydict opencv-python-headless ninja trimesh \
               "transformers>=4.56" kornia timm zstandard safetensors huggingface_hub
pip install -q git+https://github.com/EasternJournalist/utils3d.git@9a4eb15e4021b67b12c460c7057d642626897ec8
python -c "import torch, xformers, xformers.ops; print('TRELLIS.2 env OK:', torch.__version__, 'cuda', torch.version.cuda, 'xformers', xformers.__version__)"
''', shell=True, executable="/bin/bash", capture_output=True, text=True)
    print(r.stdout[-3000:])
    if r.returncode != 0:
        print(r.stderr[-4000:])
        raise SystemExit("TRELLIS.2 base install failed.")
""")

code(r"""
# Clone TRELLIS.2 and build/restore compiled CUDA extensions (cached on Google Drive per GPU type)
import glob
if not RUN_TRELLIS2:
    print("RUN_TRELLIS2 is False -> skipping TRELLIS.2 extensions.")
else:
    os.environ["WHEELS"] = WHEELS
    r = subprocess.run(r'''
set -e
[ -d /content/TRELLIS.2 ] || git clone -q -b main --recursive https://github.com/microsoft/TRELLIS.2.git /content/TRELLIS.2
mkdir -p "$WHEELS"
N=$(ls "$WHEELS"/*.whl 2>/dev/null | wc -l)
if [ "$N" -ge 4 ]; then
  echo "Installing $N cached wheels from Google Drive ($WHEELS)"
  pip install -q --no-deps "$WHEELS"/*.whl
else
  echo "Compiling TRELLIS.2 extensions (first session on this GPU: ~10-20 min; cached to Drive afterwards)..."
  mkdir -p /content/ext && cd /content/ext
  [ -d nvdiffrast ] || git clone -q -b v0.4.0 https://github.com/NVlabs/nvdiffrast.git
  [ -d CuMesh ]     || git clone -q --recursive https://github.com/JeffreyXiang/CuMesh.git
  [ -d FlexGEMM ]   || git clone -q --recursive https://github.com/JeffreyXiang/FlexGEMM.git
  [ -d o-voxel ]    || cp -r /content/TRELLIS.2/o-voxel ./o-voxel
  for p in nvdiffrast CuMesh FlexGEMM o-voxel; do
    echo "=== compiling $p ($(date +%H:%M:%S)) ==="
    pip wheel -q --no-build-isolation --no-deps -w /content/wheels ./$p
  done
  pip install -q --no-deps /content/wheels/*.whl
  cp /content/wheels/*.whl "$WHEELS"/
  echo "Cached wheels to $WHEELS"
fi
pip install -q plyfile trimesh tqdm zstandard easydict filelock "triton>=3.2"
python -c "import nvdiffrast.torch, cumesh, flex_gemm, o_voxel; print('TRELLIS.2 extensions OK')"
''', shell=True, executable="/bin/bash", capture_output=True, text=True)
    print(r.stdout[-4000:])
    if r.returncode != 0:
        print(r.stderr[-6000:])
        raise SystemExit("TRELLIS.2 extension compile failed.")
""")

code(r"""
# Run TRELLIS.2 on all selected fighter reference pictures -> MyDrive/FightMe/trellis2_out/
import sys, gc, time, json, zipfile
from PIL import Image
from IPython.display import display

OUT_DIR = f"{DRIVE_DIR}/trellis2_out"
os.makedirs(OUT_DIR, exist_ok=True)

if not RUN_TRELLIS2:
    print("RUN_TRELLIS2 is False -> using existing GLBs in", OUT_DIR)
else:
    if not os.environ.get("HF_TOKEN"):
        raise SystemExit("STOP: Add your Hugging Face token as a Colab Secret named HF_TOKEN (and accept DINOv3 terms), then rerun.")

    # Locate reference images (unzips FightMe_refs.zip automatically)
    refs = f"{DRIVE_DIR}/refs"
    z = f"{DRIVE_DIR}/FightMe_refs.zip"
    if not os.path.isdir(refs) and not os.path.exists(z):
        from google.colab import files
        print("Upload FightMe_refs.zip (from Fight_me/colab/ on your PC):")
        up = files.upload()
        for fn, data in up.items():
            open(z if fn.lower().endswith(".zip") else f"{DRIVE_DIR}/{fn}", "wb").write(data)
    if not os.path.isdir(refs) and os.path.exists(z):
        zipfile.ZipFile(z).extractall(DRIVE_DIR)
        print("Unzipped", z)

    def name_for(path):
        stem = os.path.splitext(os.path.basename(path))[0]
        return os.path.basename(os.path.dirname(path)) if stem == "tpose_front" else stem

    images = sorted(glob.glob(f"{refs}/**/tpose_front.png", recursive=True))
    if not images:
        exts = (".png", ".jpg", ".jpeg", ".webp")
        images = sorted(p for p in glob.glob(f"{refs}/**/*", recursive=True) if p.lower().endswith(exts))
    if ONLY:
        images = [p for p in images if name_for(p) in ONLY]
    assert images, f"No reference images found in {refs}"
    print(f"Found {len(images)} fighter image(s):", [name_for(p) for p in images])

    # Load TRELLIS.2
    sys.path.insert(0, "/content/TRELLIS.2")
    import torch
    import o_voxel
    from huggingface_hub import login, snapshot_download
    login(token=os.environ["HF_TOKEN"])
    gpu_gb = torch.cuda.get_device_properties(0).total_memory / 1e9

    if not BF16:
        try:
            import flex_gemm.kernels.triton.spconv.config as fg_config
            fg_config.allow_tf32 = False
        except Exception as e:
            print("note: TF32 toggle skipped:", e)

    from trellis2.pipelines import Trellis2ImageTo3DPipeline
    MODEL_DIR = snapshot_download("microsoft/TRELLIS.2-4B", local_dir="/content/TRELLIS.2-4B")
    cfg_path = os.path.join(MODEL_DIR, "pipeline.json")
    cfg = json.load(open(cfg_path))
    cfg["args"]["rembg_model"]["args"]["model_name"] = REMBG_MODEL
    json.dump(cfg, open(cfg_path, "w"), indent=4)

    pipeline = Trellis2ImageTo3DPipeline.from_pretrained(MODEL_DIR)
    if not BF16:
        for _, model in pipeline.models.items():
            if getattr(model, "dtype", None) == torch.bfloat16 and hasattr(model, "convert_to"):
                model.convert_to(torch.float16)
    pipeline.low_vram = gpu_gb < 30
    pipeline.cuda()

    res = RESOLUTION
    if res == "auto":
        res = "1536_cascade" if gpu_gb > 70 else ("1024_cascade" if gpu_gb > 20 else "512")
    print(f"TRELLIS.2 ready | GPU {gpu_gb:.0f} GB | low_vram={pipeline.low_vram} | resolution={res}")

    t2_results = []
    for path in images:
        name = name_for(path)
        cutout = None
        for seed in SEEDS:
            out = os.path.join(OUT_DIR, f"{name}_seed{seed}.glb")
            if SKIP_EXISTING and os.path.exists(out):
                print(f"[skip] {name} seed {seed}: already exists")
                t2_results.append((name, seed, "exists"))
                continue
            print(f"\n=== TRELLIS.2: {name} (seed {seed}, {res}) ===")
            t0 = time.time()
            try:
                if cutout is None:
                    cutout = pipeline.preprocess_image(Image.open(path))
                    cutout.save(os.path.join(OUT_DIR, f"{name}_cutout.png"))
                    display(cutout.resize((224, 224)))
                mesh = pipeline.run(cutout, seed=seed, pipeline_type=res, preprocess_image=False)[0]
                mesh.simplify(16777216)
                glb = o_voxel.postprocess.to_glb(
                    vertices=mesh.vertices, faces=mesh.faces, attr_volume=mesh.attrs,
                    coords=mesh.coords, attr_layout=mesh.layout, voxel_size=mesh.voxel_size,
                    aabb=[[-0.5, -0.5, -0.5], [0.5, 0.5, 0.5]],
                    decimation_target=FACE_LIMIT, texture_size=TEXTURE_SIZE,
                    remesh=True, remesh_band=1, remesh_project=0, verbose=False,
                )
                glb.export(out)
                print(f"Saved {os.path.basename(out)} ({os.path.getsize(out) / 1e6:.1f} MB) in {time.time() - t0:.0f}s")
                t2_results.append((name, seed, "ok"))
            except torch.cuda.OutOfMemoryError:
                print(f"{name}: OOM at {res}. Lower RESOLUTION to '1024_cascade' or '512' and rerun.")
                t2_results.append((name, seed, "OOM"))
            except Exception as e:
                print(f"{name}: FAILED: {type(e).__name__}: {e}")
                t2_results.append((name, seed, "failed"))
            finally:
                for v in ("mesh", "glb"):
                    locals().pop(v, None)
                gc.collect()
                torch.cuda.empty_cache()

    # Release TRELLIS.2 VRAM completely before Stage 2 (UniRig)
    del pipeline
    gc.collect()
    torch.cuda.empty_cache()
    print("\nTRELLIS.2 summary:", t2_results)
""")

md(r"""
---
## Stage 2: VAST-AI UniRig (AI Skeleton Prediction + Neural Skinning Weights)

UniRig runs in its own isolated **Python 3.11 virtual environment** (`/content/unirig_env` via `uv`)
with `torch 2.4.1+cu124`, `spconv-cu120`, `torch_scatter`, `torch_cluster`, and `bpy 4.2.0`
so it installs from prebuilt wheels in ~2-3 minutes without touching TRELLIS.2's environment.
""")

code(r"""
# Install UniRig in an isolated Python 3.11 uv venv (zero conflict with TRELLIS.2)
if not RUN_UNIRIG:
    print("RUN_UNIRIG is False -> skipping UniRig install.")
else:
    r = subprocess.run(r'''
set -e
pip install -q uv
[ -d /content/UniRig ] || git clone -q https://github.com/VAST-AI-Research/UniRig.git /content/UniRig

if [ ! -x /content/unirig_env/bin/python ]; then
  echo "Creating Python 3.11 venv for UniRig..."
  uv venv /content/unirig_env --python 3.11
fi
PY=/content/unirig_env/bin/python

echo "Installing PyTorch 2.4.1 (cu124) + prebuilt CUDA wheels for UniRig..."
uv pip install --python "$PY" -q torch==2.4.1 torchvision==0.19.1 --index-url https://download.pytorch.org/whl/cu124
uv pip install --python "$PY" -q "numpy==1.26.4" packaging wheel setuptools ninja psutil
uv pip install --python "$PY" -q torch_scatter torch_cluster -f https://data.pyg.org/whl/torch-2.4.1+cu124.html
uv pip install --python "$PY" -q spconv-cu120
uv pip install --python "$PY" -q bpy==4.2.0

# Prebuilt flash-attn wheel for cp311 + torch2.4 + cu12 (no slow compile)
uv pip install --python "$PY" -q \
  "https://github.com/Dao-AILab/flash-attention/releases/download/v2.7.4.post1/flash_attn-2.7.4.post1+cu12torch2.4cxx11abiFALSE-cp311-cp311-linux_x86_64.whl" \
  || echo "note: prebuilt flash_attn wheel skipped (UniRig will fall back to PyTorch SDPA if supported)"

# Install remaining UniRig requirements without overwriting our pinned CUDA/torch/bpy packages
grep -viE '^(torch|torchvision|torchaudio|flash[-_]attn|bpy|numpy|spconv|torch[-_]scatter|torch[-_]cluster|xformers)' \
  /content/UniRig/requirements.txt > /tmp/unirig_reqs_clean.txt || true
uv pip install --python "$PY" -q -r /tmp/unirig_reqs_clean.txt
uv pip install --python "$PY" -q "numpy==1.26.4"

# Install UniRig's modified VRM addon into bpy if present
if [ -f /content/UniRig/blender/add-on-vrm-v2.20.77_modified.zip ]; then
  "$PY" -c "import bpy, os; bpy.ops.preferences.addon_install(filepath='/content/UniRig/blender/add-on-vrm-v2.20.77_modified.zip')" || true
fi

"$PY" -c "import torch, spconv, torch_scatter, bpy, numpy; print('UniRig env OK | torch', torch.__version__, '| cuda:', torch.cuda.is_available(), '| bpy:', bpy.app.version_string, '| numpy:', numpy.__version__)"
''', shell=True, executable="/bin/bash", capture_output=True, text=True)
    print(r.stdout[-4000:])
    if r.returncode != 0:
        print(r.stderr[-6000:])
        raise SystemExit("UniRig install failed — check the error lines above.")
""")

code(r"""
# Run UniRig (Stage A: skeleton, Stage B: neural skinning weights, Stage C: merge onto textured GLB)
import time, glob

UNIRIG_OUT = f"{DRIVE_DIR}/unirig_out"
os.makedirs(UNIRIG_OUT, exist_ok=True)

if not RUN_UNIRIG:
    print("RUN_UNIRIG is False -> skipping UniRig.")
else:
    glbs = sorted(glob.glob(f"{OUT_DIR}/*.glb"))
    if ONLY:
        glbs = [p for p in glbs if any(os.path.basename(p).startswith(k + "_") or os.path.splitext(os.path.basename(p))[0] == k for k in ONLY)]
    assert glbs, f"No .glb files found in {OUT_DIR}"
    print(f"Found {len(glbs)} mesh(es) to rig with UniRig:")
    for p in glbs:
        print(" ", os.path.basename(p))

    env = os.environ.copy()
    env["PATH"] = "/content/unirig_env/bin:" + env["PATH"]
    env["VIRTUAL_ENV"] = "/content/unirig_env"
    env.pop("PYTHONHOME", None)

    ur_results = []
    for glb_path in glbs:
        stem = os.path.splitext(os.path.basename(glb_path))[0]
        skel_fbx   = os.path.join(UNIRIG_OUT, f"{stem}_skeleton.fbx")
        skin_fbx   = os.path.join(UNIRIG_OUT, f"{stem}_skin.fbx")
        rigged_glb = os.path.join(UNIRIG_OUT, f"{stem}_rigged.glb")

        if SKIP_EXISTING and os.path.exists(rigged_glb):
            print(f"[skip] {stem}: already rigged")
            ur_results.append((stem, "exists"))
            continue

        print(f"\n=== UniRig: {stem} ===")
        t0 = time.time()
        try:
            # 1) Predict skeleton
            print("  [1/3] Predicting skeleton...")
            r1 = subprocess.run(
                ["bash", "launch/inference/generate_skeleton.sh",
                 "--input", glb_path, "--output", skel_fbx, "--seed", str(UNIRIG_SEED)],
                cwd="/content/UniRig", env=env, capture_output=True, text=True,
            )
            if r1.returncode != 0 or not os.path.exists(skel_fbx):
                print(r1.stdout[-2000:], r1.stderr[-2500:])
                raise RuntimeError("generate_skeleton.sh failed")

            # 2) Predict neural skinning weights
            print("  [2/3] Predicting neural skinning weights...")
            r2 = subprocess.run(
                ["bash", "launch/inference/generate_skin.sh",
                 "--input", skel_fbx, "--output", skin_fbx],
                cwd="/content/UniRig", env=env, capture_output=True, text=True,
            )
            if r2.returncode != 0 or not os.path.exists(skin_fbx):
                print(r2.stdout[-2000:], r2.stderr[-2500:])
                raise RuntimeError("generate_skin.sh failed")

            # 3) Merge skeleton + neural skinning back onto the textured TRELLIS.2 GLB
            print("  [3/3] Merging rig + skinning onto textured GLB...")
            r3 = subprocess.run(
                ["bash", "launch/inference/merge.sh",
                 "--source", skin_fbx, "--target", glb_path, "--output", rigged_glb],
                cwd="/content/UniRig", env=env, capture_output=True, text=True,
            )
            if r3.returncode != 0 or not os.path.exists(rigged_glb):
                print(r3.stdout[-2000:], r3.stderr[-2500:])
                raise RuntimeError("merge.sh failed")

            dt = time.time() - t0
            print(f"  Saved {os.path.basename(rigged_glb)} ({os.path.getsize(rigged_glb)/1e6:.1f} MB) in {dt:.0f}s")
            ur_results.append((stem, "ok"))
        except Exception as e:
            print(f"  FAILED {stem}: {e}")
            ur_results.append((stem, "failed"))

    print("\nUniRig summary:", ur_results)
""")

code(r"""
# Quick bone & weight sanity inspection on the rigged GLBs + zip everything for one download
import shutil

check_code = r'''
import bpy, glob, os, sys
out_dir = sys.argv[1]
for p in sorted(glob.glob(os.path.join(out_dir, "*_rigged.glb"))):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=p)
    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    nbones = len(arms[0].data.bones) if arms else 0
    bnames = [b.name for b in arms[0].data.bones[:8]] if arms else []
    nverts = sum(len(m.data.vertices) for m in meshes)
    unweighted = sum(1 for m in meshes for v in m.data.vertices if not v.groups)
    print(f"  {os.path.basename(p)}: bones={nbones}, verts={nverts}, unweighted={unweighted}, sample={bnames}")
'''
if RUN_UNIRIG and os.path.exists("/content/unirig_env/bin/python"):
    chk = subprocess.run(["/content/unirig_env/bin/python", "-c", check_code, UNIRIG_OUT], capture_output=True, text=True)
    print("Rigged GLB inspection:\n" + chk.stdout)
    if chk.returncode != 0:
        print(chk.stderr[-1500:])

# Bundle both rigged GLBs (unirig_out) and raw TRELLIS.2 GLBs (trellis2_out) into one zip
stage_dir = "/content/fightme_bundle"
if os.path.exists(stage_dir):
    shutil.rmtree(stage_dir)
os.makedirs(stage_dir, exist_ok=True)
if os.path.isdir(UNIRIG_OUT):
    shutil.copytree(UNIRIG_OUT, os.path.join(stage_dir, "unirig_out"), dirs_exist_ok=True)
if os.path.isdir(OUT_DIR):
    shutil.copytree(OUT_DIR, os.path.join(stage_dir, "trellis2_out"), dirs_exist_ok=True)

zip_path = shutil.make_archive(f"{DRIVE_DIR}/trellis2_unirig_out", "zip", stage_dir)
print(f"READY TO DOWNLOAD: {zip_path} ({os.path.getsize(zip_path) / 1e6:.1f} MB)")
""")

md(r"""
### Next, on your PC
1. Download `MyDrive/FightMe/trellis2_unirig_out.zip` into `Fight_me/colab/`.
2. Unzip it into `Fight_me/models/trellis2_unirig/`.
3. Run the converter to normalize scale/facing, map UniRig's humanoid bones (keeping 100% of UniRig's neural skinning weights!), and export to Godot:
```powershell
& "C:\Users\Admin\Downloads\3d\tools\blender-4.2.23-windows-x64\blender.exe" -b -P "C:\Users\Admin\Downloads\Fight_me\blender_scripts\unirig_to_game.py" -- "C:\Users\Admin\Downloads\Fight_me\models\trellis2_unirig\unirig_out" "C:\Users\Admin\Downloads\Fight_me\godot\models"
```
4. Test in Godot with `--test-bones` or launch the game (`F5`)!
""")

nb = {
    "cells": cells,
    "metadata": {
        "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
        "language_info": {"name": "python"},
        "accelerator": "GPU",
        "colab": {"provenance": [], "gpuType": "A100", "machine_shape": "hm"},
    },
    "nbformat": 4,
    "nbformat_minor": 5,
}
for i, c in enumerate(nb["cells"]):
    c["id"] = f"cell-{i:02d}"

out_path = sys.argv[1] if len(sys.argv) > 1 else "colab/FightMe_TRELLIS2_UniRig_Colab.ipynb"
with open(out_path, "w", encoding="utf-8") as f:
    json.dump(nb, f, indent=1, ensure_ascii=False)
print("wrote", out_path, len(cells), "cells")
