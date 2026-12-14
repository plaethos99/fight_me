"""
Writes the Kaggle notebook that makes a FIGHT ME city arena stage with HunyuanWorld 1.0 on Kaggle's free T4 x2.
    python kaggle/hunyuanworld/make_nb.py kaggle/hunyuanworld/upload/hunyuanworld_city_arena.ipynb

What it runs (HunyuanWorld 1.0 text -> world, adapted to two 16 GB T4s and 30 GB of RAM):
1. Panorama (1920x960): FLUX.1-dev + HunyuanWorld's PanoDiT-Text LoRA, with HunyuanWorld's own panorama pipeline.
   - T5 runs first in fp32, split over both GPUs, and is freed. The T4 has no fast bf16, so the 12B transformer is
     loaded in fp16 and split over both GPUs (diffusers device_map). The LoRA is merged straight into the weights
     with diffusers' own XLabs->diffusers key converter. (load_lora_weights would strip the device-map hooks.)
   - The transformer is freed before the VAE decodes the panorama in fp32.
2. World mesh: HunyuanWorld's WorldComposer. Real-ESRGAN x2 (3840x1920), sky mask (Grounding DINO + ZIM),
   MoGe panorama depth, then a background mesh layer and a sky layer (.ply, vertex colours).
   Not run: HunyuanWorld's object-layer step, which loads two more FLUX.1-Fill-dev pipelines (about 70 GB of RAM).
   So the world has a background layer and a sky layer, with no separate foreground-object layers.

Needs: FLUX.1-dev is gated. The Hugging Face account behind the HF_TOKEN Kaggle secret must have accepted its
licence, and the run must be started from the Kaggle editor (Save Version), because CLI-pushed runs get no secrets.
"""
import json
import sys

cells = []


def md(src):
    cells.append({"cell_type": "markdown", "metadata": {}, "source": src})


def code(src):
    cells.append({"cell_type": "code", "metadata": {}, "execution_count": None, "outputs": [], "source": src})


md("""# HunyuanWorld 1.0 on Kaggle T4 x2: city arena stage for FIGHT ME
Text -> 360° panorama (FLUX.1-dev + HunyuanWorld LoRA) -> layered 3D world mesh (background + sky).
Settings: **GPU T4 x2**, **Internet on**, secret **HF_TOKEN** attached (Add-ons -> Secrets), and the token's account must have
accepted the [FLUX.1-dev licence](https://huggingface.co/black-forest-labs/FLUX.1-dev). Start it with **Save Version -> Save & Run All**
(runs pushed from the Kaggle CLI get no secrets). About 40-60 min.""")

code("""# ---- settings ----
PROMPT = ("A 360 degree panorama of a downtown city street at dusk turned into a street fight arena. "
          "A wide empty asphalt plaza in the middle with faded road markings and puddles reflecting neon light. "
          "Around it, tall glass skyscrapers and old brick apartment blocks, glowing neon shop signs, "
          "graffiti walls, street lamps, a few parked cars along the curbs, steam rising from manholes. "
          "Dramatic orange and purple sky, cinematic lighting, photorealistic, highly detailed, no people.")
SEED = 42
STEPS = 50              # panorama denoising steps (HunyuanWorld default 50)
GUIDANCE = 30           # HunyuanWorld default for its panorama LoRA
HEIGHT, WIDTH = 960, 1920
CLASSES = "outdoor"     # outdoor: sky gets its own layer
MESH_RES = 2048         # background mesh grid width (sky uses half); HunyuanWorld default 3840 is ~7M vertices
OUT_DIR = "/kaggle/working/out"

import json, os
json.dump(dict(prompt=PROMPT, seed=SEED, steps=STEPS, guidance=GUIDANCE, height=HEIGHT, width=WIDTH,
               classes=CLASSES, mesh_res=MESH_RES, out_dir=OUT_DIR, flux_dir="/tmp/flux1dev",
               zim_dir="/tmp/zim_vit_l_2092"), open("/tmp/hw_settings.json", "w"), indent=1)
print(open("/tmp/hw_settings.json").read())

# ---- Hugging Face token (Kaggle secret) + FLUX.1-dev access check, before any install ----
token = None
try:
    from kaggle_secrets import UserSecretsClient
    token = UserSecretsClient().get_secret("HF_TOKEN")
except Exception as e:
    print("no HF_TOKEN Kaggle secret available:", type(e).__name__)
token = token or os.environ.get("HF_TOKEN")
if not token:
    raise RuntimeError("HF_TOKEN missing. Attach the HF_TOKEN secret (Add-ons -> Secrets) and start the run from the "
                       "editor with Save Version; runs pushed with the Kaggle CLI get no secrets.")
os.environ["HF_TOKEN"] = token   # bash cells and the generation script inherit it; it is never printed
from huggingface_hub import hf_hub_download
try:
    hf_hub_download("black-forest-labs/FLUX.1-dev", "model_index.json", token=token, cache_dir="/tmp/hf_check")
    print("FLUX.1-dev access ok")
except Exception as e:
    raise RuntimeError("This Hugging Face account cannot download FLUX.1-dev (" + type(e).__name__ + "). "
                       "Open https://huggingface.co/black-forest-labs/FLUX.1-dev while signed in and accept the licence.")
import subprocess
print(subprocess.run("nvidia-smi --query-gpu=index,name,memory.total --format=csv", shell=True,
                     capture_output=True, text=True).stdout)""")

code("""%%bash
set -e
python --version; . /etc/os-release; echo "$PRETTY_NAME"
df -h /tmp /kaggle/working | tail -n 2; free -g | head -n 2
apt-get install -y -qq libgl1 libglib2.0-0 libgomp1 libegl1 > /dev/null 2>&1 || true
# Python 3.10 environment (HunyuanWorld's tested setup: Python 3.10, torch 2.5.0 + cu124)
pip install -q uv
uv python install 3.10 > /dev/null
[ -x /tmp/hw/bin/python ] || uv venv -q /tmp/hw --python 3.10
export UV_PYTHON=/tmp/hw/bin/python
uv pip install -q torch==2.5.0 torchvision==0.20.0 --index-url https://download.pytorch.org/whl/cu124
/tmp/hw/bin/python -c "import torch, sys; print(sys.version.split()[0], torch.__version__, torch.cuda.device_count(), 'GPUs:', [torch.cuda.get_device_name(i) for i in range(torch.cuda.device_count())])\"""")

code("""%%bash
set -e
export UV_PYTHON=/tmp/hw/bin/python
[ -d /tmp/HunyuanWorld-1.0 ] || git clone -q --depth 1 https://github.com/Tencent-Hunyuan/HunyuanWorld-1.0.git /tmp/HunyuanWorld-1.0
cd /tmp/HunyuanWorld-1.0 && git log -1 --format="HunyuanWorld-1.0 commit %h %cd"
# HunyuanWorld's pins (docker/HunyuanWorld.yaml) for what this notebook uses; pytorch3d/xformers/draco are not needed
uv pip install -q "setuptools<70" wheel diffusers==0.34.0 transformers==4.51.0 accelerate==1.6.0 peft==0.15.0 \\
    sentencepiece==0.2.0 protobuf==5.29.3 "huggingface_hub[hf_xet]>=0.30,<1.0" safetensors numpy==1.26.4 scipy \\
    opencv-python-headless==4.11.0.86 scikit-image==0.24.0 "open3d>=0.18" "trimesh>=4.6.1" onnx==1.17.0 \\
    onnxruntime-gpu==1.21.1 kornia==0.8.0 timm==1.0.13 einops easydict py360convert==1.0.3 matplotlib tqdm pillow click
# Real-ESRGAN (basicsr-fixed works with torchvision 0.20; it builds from source and needs torch at build time)
uv pip install -q --no-build-isolation basicsr-fixed==1.4.2
uv pip install -q --no-deps realesrgan==0.3.0
# ZIM (sky segmentation) and MoGe (panorama depth) at the July 2025 commit HunyuanWorld was written for
uv pip install -q --no-deps "zim_anything @ git+https://github.com/naver-ai/ZIM.git"
uv pip install -q --no-deps "moge @ git+https://github.com/microsoft/MoGe.git@72fdee98935d93b69f7ce0a1369cfd6e2573fc2f"
uv pip install -q "utils3d @ git+https://github.com/EasternJournalist/utils3d.git@c5daf6f6c244d251f252102d09e9b7bcef791a38" numpy==1.26.4
/tmp/hw/bin/python -c "import sys; sys.path.insert(0, '.'); import hy3dworld, diffusers, transformers, open3d, onnxruntime; print('imports ok: diffusers', diffusers.__version__, 'transformers', transformers.__version__, 'open3d', open3d.__version__, 'onnxruntime', onnxruntime.__version__, onnxruntime.get_available_providers())\"""")

code("""%%bash
set -e
export HF_HOME=/tmp/hf
# FLUX.1-dev components only (skips the 24 GB single-file checkpoint at the repo root), ZIM checkpoints, LoRAs
/tmp/hw/bin/python - <<'EOF'
import os, time
from huggingface_hub import snapshot_download, hf_hub_download
t = time.time()
snapshot_download("black-forest-labs/FLUX.1-dev", local_dir="/tmp/flux1dev", max_workers=8,
                  allow_patterns=["model_index.json", "scheduler/*", "text_encoder/*", "text_encoder_2/*",
                                  "tokenizer/*", "tokenizer_2/*", "transformer/*", "vae/*"])
print(f"FLUX.1-dev downloaded in {time.time() - t:.0f}s")
for f in ["encoder.onnx", "decoder.onnx"]:
    hf_hub_download("naver-iv/zim-anything-vitl", f"zim_vit_l_2092/{f}", local_dir="/tmp")
snapshot_download("tencent/HunyuanWorld-1", allow_patterns=["HunyuanWorld-PanoDiT-Text/*"])
EOF
du -sh /tmp/flux1dev /tmp/zim_vit_l_2092""")

code('''%%writefile /tmp/gen_world.py
import gc, json, os, shutil, sys, time

S = json.load(open("/tmp/hw_settings.json"))
REPO = "/tmp/HunyuanWorld-1.0"
os.chdir(REPO)
sys.path.insert(0, REPO)
import numpy as np
import torch

OUT = S["out_dir"]
os.makedirs(OUT, exist_ok=True)
FLUX = S["flux_dir"]
H, W = S["height"], S["width"]
cuda0 = torch.device("cuda:0")
T0 = time.time()
results = {"settings": S}


def mem(tag):
    parts = [f"gpu{i} peak {torch.cuda.max_memory_allocated(i) / 2**30:.1f} GB" for i in range(torch.cuda.device_count())]
    print(f"[gpu] {tag}: " + ", ".join(parts) + f" | {time.time() - T0:.0f}s since start", flush=True)


def free():
    gc.collect()
    torch.cuda.empty_cache()


# ================= phase 1: panorama =================
pano_path = os.path.join(OUT, "panorama.png")
from diffusers import AutoencoderKL, FlowMatchEulerDiscreteScheduler, FluxPipeline, FluxTransformer2DModel
from transformers import T5EncoderModel
from hy3dworld.models import Text2PanoramaPipelines

# 1a. prompt embeddings: T5 in fp32 split over both GPUs (fp16 T5 clips activations), CLIP on GPU 0
t = time.time()
t5 = T5EncoderModel.from_pretrained(FLUX, subfolder="text_encoder_2", torch_dtype=torch.float32,
                                    device_map="auto", max_memory={0: "13GiB", 1: "13GiB"})
te = FluxPipeline.from_pretrained(FLUX, transformer=None, vae=None, text_encoder_2=t5, torch_dtype=torch.float32)
te.text_encoder.to(cuda0)
with torch.no_grad():
    prompt_embeds, pooled_embeds, _ = te.encode_prompt(prompt=S["prompt"], prompt_2=None, device=cuda0,
                                                       max_sequence_length=512)
prompt_embeds = prompt_embeds.to(cuda0, torch.float16)
pooled_embeds = pooled_embeds.to(cuda0, torch.float16)
print(f"prompt encoded in {time.time() - t:.0f}s: {tuple(prompt_embeds.shape)}", flush=True)
del te, t5
free()
mem("text encoders freed")

# 1b. transformer in fp16, split over both T4s
t = time.time()
transformer = FluxTransformer2DModel.from_pretrained(FLUX, subfolder="transformer", torch_dtype=torch.float16,
                                                     device_map="balanced", max_memory={0: "11.5GiB", 1: "12.5GiB"})
placement = {}
for p in transformer.parameters():
    placement[str(p.device)] = placement.get(str(p.device), 0) + p.numel() * p.element_size() / 2**30
print(f"transformer loaded in {time.time() - t:.0f}s: " + ", ".join(f"{d} {g:.1f} GB" for d, g in sorted(placement.items())), flush=True)
assert all(d.startswith("cuda") for d in placement), f"transformer spilled off the GPUs: {placement}"
mem("transformer loaded")

# 1c. merge HunyuanWorld's PanoDiT-Text LoRA into the weights (XLabs format, no alpha -> scale 1)
lora = Text2PanoramaPipelines.lora_state_dict("tencent/HunyuanWorld-1", subfolder="HunyuanWorld-PanoDiT-Text",
                                              weight_name="lora.safetensors")
if isinstance(lora, tuple):
    lora = lora[0]
modules = dict(transformer.named_modules())
merged = 0
with torch.no_grad():
    for key in sorted(k for k in lora if k.endswith(".lora_A.weight")):
        base = key[: -len(".lora_A.weight")]
        name = base[len("transformer."):] if base.startswith("transformer.") else base
        layer = modules[name]
        A, B = lora[key], lora[base + ".lora_B.weight"]
        alpha = lora.get(base + ".alpha")
        scale = float(alpha) / A.shape[0] if alpha is not None else 1.0
        dev = layer.weight.device
        delta = (B.to(dev, torch.float32) @ A.to(dev, torch.float32)) * scale
        assert delta.shape == layer.weight.shape, (name, delta.shape, layer.weight.shape)
        layer.weight.add_(delta.to(layer.weight.dtype))
        merged += 1
print(f"LoRA merged into {merged} layers", flush=True)
assert merged == 304, merged
del lora
free()

# 1d. HunyuanWorld panorama pipeline (circular blending), latents only
vae = AutoencoderKL.from_pretrained(FLUX, subfolder="vae", torch_dtype=torch.float32).to(cuda0)
scheduler = FlowMatchEulerDiscreteScheduler.from_pretrained(FLUX, subfolder="scheduler")
pipe = Text2PanoramaPipelines(scheduler=scheduler, vae=vae, text_encoder=None, tokenizer=None,
                              text_encoder_2=None, tokenizer_2=None, transformer=transformer)
pipe.get_batch_size = lambda prompt: 1  # upstream helper needs a text prompt; we pass embeddings
pipe.set_progress_bar_config(mininterval=60)
t = time.time()
latents = pipe(prompt=None, prompt_embeds=prompt_embeds, pooled_prompt_embeds=pooled_embeds, height=H, width=W,
               generator=torch.Generator("cpu").manual_seed(S["seed"]), num_inference_steps=S["steps"],
               guidance_scale=S["guidance"], blend_extend=6, true_cfg_scale=0.0, output_type="latent").images
results["panorama_s"] = round(time.time() - t)
print(f"PANORAMA_DENOISED in {time.time() - t:.0f}s ({(time.time() - t) / S['steps']:.1f} s/step)", flush=True)
mem("denoised")

# 1e. free the transformer, then decode in fp32 with the pipeline's wrap-around tiled decoder
latents = latents.to(cuda0)
pipe.transformer = None
del transformer
free()
with torch.no_grad():
    z = pipe._unpack_latents(latents, H, W, pipe.vae_scale_factor).float()
    z = z / vae.config.scaling_factor + vae.config.shift_factor
    image = vae.decode(z, return_dict=False)[0]
    image = pipe.image_processor.postprocess(image, output_type="pil")[0]
image.save(pano_path)
print(f"PANORAMA_OK {image.size} -> {pano_path}", flush=True)
del pipe, vae, latents, z, prompt_embeds, pooled_embeds
free()
mem("panorama saved")

# ================= phase 2: world mesh =================
import open3d as o3d
from hy3dworld import WorldComposer
from hy3dworld.utils import seg_utils, sr_utils

WD = os.path.join(OUT, "world")
os.makedirs(WD, exist_ok=True)
full = os.path.join(WD, "full_image.png")
shutil.copyfile(pano_path, full)

t = time.time()
sr = sr_utils.build_sr_model(scale=2, gpu_id=0)
sr_utils.sr_inference(full, WD, sr, scale=2, ext="auto", suffix="sr")
del sr
free()
full_sr = os.path.join(WD, "full_image_sr.png")
print(f"super-resolution done in {time.time() - t:.0f}s: {os.path.exists(full_sr)}", flush=True)

if S["classes"] == "outdoor":
    t = time.time()
    zim = seg_utils.build_zim_model("vit_l", S["zim_dir"], device="cuda:0")
    gd_proc, gd_model = seg_utils.build_gd_model("IDEA-Research/grounding-dino-tiny", device="cuda:0")
    seg_utils.get_sky(WD, full, full_sr, zim, gd_proc, gd_model, "sky.")
    del zim, gd_proc, gd_model
    free()
    has_sky = os.path.exists(os.path.join(WD, "sky_mask.png"))
    print(f"sky mask in {time.time() - t:.0f}s: {'found' if has_sky else 'no sky detected'}", flush=True)
    if has_sky:
        # HunyuanWorld would inpaint the sky behind buildings with FLUX.1-Fill-dev; here the sky layer reuses the
        # panorama (the building pixels on it sit behind the background layer, so the arena camera never sees them)
        shutil.copyfile(full, os.path.join(WD, "sky_image.png"))
        shutil.copyfile(full_sr, os.path.join(WD, "sky_image_sr.png"))

t = time.time()
composer = WorldComposer(device=cuda0, resolution=(3840, 1920), seed=S["seed"], filter_mask=True, kernel_scale=2,
                         max_bg_mesh_res=S["mesh_res"], max_sky_mesh_res=S["mesh_res"] // 2)
separate_pano, fg_bboxes = composer._load_separate_pano_from_dir(WD, sr=True)
layers = composer.generate_world(separate_pano=separate_pano, fg_bboxes=fg_bboxes, world_type="mesh")
results["layers"] = []
for i, layer in enumerate(layers):
    path = os.path.join(OUT, f"world_layer{i}_{layer['type']}.ply")
    o3d.io.write_triangle_mesh(path, layer["mesh"])
    info = {"type": layer["type"], "file": os.path.basename(path), "vertices": len(layer["mesh"].vertices),
            "triangles": len(layer["mesh"].triangles)}
    results["layers"].append(info)
    print("WORLD_LAYER_OK", info, flush=True)
results["world_s"] = round(time.time() - t)
mem("world done")
results["total_s"] = round(time.time() - T0)
json.dump(results, open(os.path.join(OUT, "results.json"), "w"), indent=1)
print("RESULTS", json.dumps({k: v for k, v in results.items() if k != "settings"}), flush=True)
''')

code("""%%bash
set -o pipefail
cd /tmp/HunyuanWorld-1.0
export HF_HOME=/tmp/hf PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True TOKENIZERS_PARALLELISM=false
/tmp/hw/bin/python /tmp/gen_world.py 2>&1 | tee /kaggle/working/run.log
ls -la /kaggle/working/out""")

code("""import shutil, os
if os.path.isdir("/kaggle/working/out"):
    shutil.make_archive("/kaggle/working/city_arena", "zip", "/kaggle/working/out")
    print("city_arena.zip", os.path.getsize("/kaggle/working/city_arena.zip") // 2**20, "MB")""")

nb = {
    "cells": cells,
    "metadata": {
        "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
        "language_info": {"name": "python"},
        "kaggle": {"accelerator": "nvidiaTeslaT4", "isInternetEnabled": True, "isGpuEnabled": True},
    },
    "nbformat": 4,
    "nbformat_minor": 4,
}
out = sys.argv[1] if len(sys.argv) > 1 else "hunyuanworld_city_arena.ipynb"
with open(out, "w", encoding="utf-8") as f:
    json.dump(nb, f, indent=1)
print("wrote", out, len(cells), "cells")
