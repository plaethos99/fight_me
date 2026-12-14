"""
Generates a Google Colab (free T4) notebook that launches a Gradio web app
for Hunyuan3D 2.1: upload a photo -> generate shape + PBR texture on T4 ->
view the interactive 3D model immediately in Gradio + download .glb.

Usage:
    python kaggle/hunyuan/make_colab_gradio_nb.py kaggle/hunyuan/hunyuan21_colab_gradio.ipynb
"""
import json
import sys

out_path = sys.argv[1] if len(sys.argv) > 1 else "kaggle/hunyuan/hunyuan21_colab_gradio.ipynb"
cells = []


def md(src):
    cells.append({"cell_type": "markdown", "metadata": {}, "source": src})


def code(src):
    cells.append({"cell_type": "code", "metadata": {}, "execution_count": None, "outputs": [], "source": src})


md("""# Hunyuan3D 2.1 Interactive 3D Generator (Gradio on Colab T4)
Upload any photo -> generates a textured PBR `.glb` on a free T4 GPU -> preview interactively in 3D right in the UI and download `.glb`.
Runtime: **T4 GPU**. First run installs & compiles (~8–10 min), then launches a live Gradio URL (`*.gradio.live`).""")

code("""import os
os.environ["CUDA_VISIBLE_DEVICES"] = "0"
os.environ["MPLBACKEND"] = "Agg"
os.makedirs("/content/gradio_out", exist_ok=True)
!nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv""")

code("""%%bash
set -e
# CUDA 12.8 nvcc (if preinstalled nvcc is not CUDA 12.x) + libs needed by bpy/pymeshlab
if nvcc --version 2>/dev/null | grep -q "release 12\\."; then
  echo "Using preinstalled CUDA 12 nvcc: $(which nvcc)"
else
  if [ ! -x /usr/local/cuda-12.8/bin/nvcc ]; then
    . /etc/os-release; REPO="ubuntu${VERSION_ID//./}"
    wget -q https://developer.download.nvidia.com/compute/cuda/repos/$REPO/x86_64/cuda-keyring_1.1-1_all.deb
    dpkg -i cuda-keyring_1.1-1_all.deb > /dev/null
    apt-get update -qq > /dev/null
    apt-get install -y -qq cuda-nvcc-12-8 cuda-cudart-dev-12-8 cuda-cccl-12-8 cuda-nvrtc-dev-12-8 \\
        libcublas-dev-12-8 libcusparse-dev-12-8 libcusolver-dev-12-8 libcurand-dev-12-8 > /dev/null
  fi
fi
apt-get install -y -qq libxrender1 libxxf86vm1 libxfixes3 libxi6 libxkbcommon0 libsm6 libgl1 libegl1 libglib2.0-0 > /dev/null || true""")

code("""%%bash
set -e
# Python 3.11 venv (bpy 4.2 needs 3.11; torch 2.5.1 + cu124 is Hunyuan's tested torch)
pip install -q uv
uv python install 3.11 > /dev/null
[ -x /tmp/hy/bin/python ] || uv venv -q /tmp/hy --python 3.11
export UV_PYTHON=/tmp/hy/bin/python MPLBACKEND=Agg
uv pip install -q torch==2.5.1 torchvision==0.20.1 --index-url https://download.pytorch.org/whl/cu124
uv pip install -q "setuptools<70" wheel pybind11==2.13.4 ninja==1.11.1.1 numpy==1.24.4 gradio
[ -d /tmp/Hunyuan3D-2.1 ] || git clone -q --depth 1 https://github.com/Tencent-Hunyuan/Hunyuan3D-2.1.git /tmp/Hunyuan3D-2.1
cd /tmp/Hunyuan3D-2.1
grep -v -E '^(--extra-index-url|gradio|fastapi|uvicorn|deepspeed|cupy|open3d|pythreejs|tb_nightly|basicsr|realesrgan|bpy)' requirements.txt > /tmp/req.txt
uv pip install -q -r /tmp/req.txt
uv pip install -q bpy==4.2.23 fast-simplification hf_xet "setuptools<70"
uv pip install -q --no-build-isolation basicsr==1.4.2
uv pip install -q --no-build-isolation realesrgan==0.3.0
echo "Python + deps ready" """)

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
echo "Compiled extensions ready" """)

code("""%%writefile /tmp/hy_gradio_app.py
import gc, os, shutil, sys, time, traceback, uuid

REPO = "/tmp/Hunyuan3D-2.1"
os.chdir(REPO)
sys.path.insert(0, REPO)
sys.path.insert(0, os.path.join(REPO, "hy3dshape"))
sys.path.insert(0, os.path.join(REPO, "hy3dpaint"))

from torchvision_fix import apply_fix
apply_fix()

import gradio as gr
import torch
from PIL import Image

OUT_ROOT = "/content/gradio_out"
os.makedirs(OUT_ROOT, exist_ok=True)


def clear_gpu():
    gc.collect()
    if torch.cuda.is_available():
        torch.cuda.empty_cache()
        torch.cuda.reset_peak_memory_stats()


def is_oom(e):
    return isinstance(e, torch.OutOfMemoryError) or "out of memory" in str(e).lower()


def generate_3d(image, do_texture, steps, octree, max_faces, seed, progress=gr.Progress()):
    if image is None:
        return None, None, None, "Please upload an image first."

    run_id = time.strftime("%H%M%S") + "_" + uuid.uuid4().hex[:6]
    work = os.path.join("/tmp/work", run_id)
    os.makedirs(work, exist_ok=True)
    log_lines = []

    def log(msg):
        print(msg, flush=True)
        log_lines.append(msg)

    try:
        # -------- Phase 1: Shape --------
        progress(0.05, desc="Loading shape model...")
        clear_gpu()
        from hy3dshape.pipelines import Hunyuan3DDiTFlowMatchingPipeline
        from hy3dshape.postprocessors import DegenerateFaceRemover, FaceReducer, FloaterRemover
        from hy3dshape.rembg import BackgroundRemover

        t0 = time.time()
        shape_pipe = Hunyuan3DDiTFlowMatchingPipeline.from_pretrained("tencent/Hunyuan3D-2.1")
        rembg = BackgroundRemover()
        log(f"Shape model loaded in {time.time() - t0:.1f}s")

        progress(0.15, desc="Removing background...")
        img = image.convert("RGBA") if isinstance(image, Image.Image) else Image.open(image)
        if img.mode != "RGBA" or img.getextrema()[3][0] == 255:
            img = rembg(img.convert("RGB"))
        cutout_path = os.path.join(OUT_ROOT, f"{run_id}_cutout.png")
        img.save(cutout_path)

        progress(0.25, desc="Generating 3D shape (~3 min)...")
        t = time.time()
        mesh = shape_pipe(
            image=img,
            num_inference_steps=int(steps),
            octree_resolution=int(octree),
            num_chunks=8000,
            generator=torch.manual_seed(int(seed)),
        )[0]
        mesh = FloaterRemover()(mesh)
        mesh = DegenerateFaceRemover()(mesh)
        mesh = FaceReducer()(mesh, max_facenum=int(max_faces))
        shape_glb = os.path.join(OUT_ROOT, f"{run_id}_shape.glb")
        mesh.export(shape_glb)
        peak_shape = torch.cuda.max_memory_allocated() / 2**30
        log(f"SHAPE_OK: {len(mesh.faces)} faces in {time.time() - t:.1f}s (peak {peak_shape:.1f} GB VRAM)")

        # Free shape model completely before loading texture model on 15 GB T4
        del shape_pipe, rembg, mesh
        clear_gpu()

        if not do_texture:
            progress(1.0, desc="Done (shape only)")
            return shape_glb, cutout_path, shape_glb, "\\n".join(log_lines)

        # -------- Phase 2: PBR Texture --------
        progress(0.55, desc="Loading PBR texture model...")
        from textureGenPipeline import Hunyuan3DPaintConfig, Hunyuan3DPaintPipeline

        conf = Hunyuan3DPaintConfig(6, 512)
        conf.realesrgan_ckpt_path = "hy3dpaint/ckpt/RealESRGAN_x4plus.pth"
        conf.multiview_cfg_path = "hy3dpaint/cfgs/hunyuan-paint-pbr.yaml"
        conf.custom_pipeline = "hy3dpaint/hunyuanpaintpbr"
        t0 = time.time()
        paint = Hunyuan3DPaintPipeline(conf)
        log(f"Texture models loaded in {time.time() - t0:.1f}s")

        shutil.copyfile(shape_glb, f"{work}/white.glb")
        final_glb = os.path.join(OUT_ROOT, f"{run_id}_textured.glb")
        offloaded = False

        progress(0.70, desc="Generating PBR texture (~3 min)...")
        for attempt in (1, 2):
            try:
                t = time.time()
                torch.cuda.reset_peak_memory_stats()
                paint(
                    mesh_path=f"{work}/white.glb",
                    image_path=cutout_path,
                    output_mesh_path=f"{work}/textured.obj",
                )
                shutil.copyfile(f"{work}/textured.glb", final_glb)
                peak_tex = torch.cuda.max_memory_allocated() / 2**30
                log(f"TEXTURE_OK in {time.time() - t:.1f}s (peak {peak_tex:.1f} GB VRAM, offload={offloaded})")
                break
            except Exception as e:
                if attempt == 1 and is_oom(e) and not offloaded:
                    log("OOM during texture — enabling CPU offload and retrying...")
                    mv = paint.models["multiview_model"]
                    mv.pipeline.to("cpu")
                    clear_gpu()
                    mv.pipeline.enable_model_cpu_offload()
                    offloaded = True
                    continue
                raise

        del paint
        clear_gpu()
        progress(1.0, desc="Done!")
        return final_glb, cutout_path, final_glb, "\\n".join(log_lines)

    except Exception as e:
        clear_gpu()
        err = f"ERROR: {type(e).__name__}: {e}\\n{traceback.format_exc()}"
        log(err)
        return None, None, None, "\\n".join(log_lines)


with gr.Blocks(title="Hunyuan3D 2.1 on Colab T4") as demo:
    gr.Markdown("## Hunyuan3D 2.1 — Photo to Interactive 3D Model (Colab T4)")
    with gr.Row():
        with gr.Column(scale=1):
            inp_img = gr.Image(type="pil", label="Upload Fighter / Character Photo")
            do_tex = gr.Checkbox(value=True, label="Generate PBR Texture (disable for fast shape-only)")
            with gr.Accordion("Settings", open=False):
                steps = gr.Slider(20, 50, value=50, step=5, label="Shape Steps")
                octree = gr.Radio([256, 384], value=256, label="Octree Resolution")
                faces = gr.Slider(10000, 50000, value=40000, step=5000, label="Max Faces")
                seed = gr.Number(value=1234, precision=0, label="Seed")
            btn = gr.Button("Generate 3D Model", variant="primary")
            cutout_out = gr.Image(label="Background Cutout", height=220)
        with gr.Column(scale=2):
            model_out = gr.Model3D(label="Interactive 3D Preview", height=520, clear_color=[0.85, 0.85, 0.85, 1.0])
            file_out = gr.File(label="Download .glb")
            log_out = gr.Textbox(label="Status / Log", lines=6)

    btn.click(
        fn=generate_3d,
        inputs=[inp_img, do_tex, steps, octree, faces, seed],
        outputs=[model_out, cutout_out, file_out, log_out],
    )

demo.queue(max_size=4).launch(share=True, debug=True, allowed_paths=[OUT_ROOT])
""")

code("""%%bash
export HF_HOME=/tmp/hf PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True CUDA_VISIBLE_DEVICES=0 MPLBACKEND=Agg PYTHONPATH=/tmp/Hunyuan3D-2.1
/tmp/hy/bin/python /tmp/hy_gradio_app.py""")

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
print("wrote", out_path, len(cells), "cells")
