# FIGHT ME fighters: picture → 3D → rigged & animated

```
refs/<fighter>/tpose_front.png  --(Kaggle T4, TRELLIS.2)-->  <fighter>.glb
<fighter>.glb  --(portable Blender, glb_to_mixamo.py)-->  <fighter>.fbx
<fighter>.fbx  --(mixamo.com)-->  rigged character + animations
```

## 1. Reference pictures (already made)
`refs/make_refs.mjs` made two pictures per fighter with your Flow / Grok windows:
- `refs/<id>/tpose_front.png`: Google Flow, full body, T-pose, plain background. **This is the 3D input.**
- `refs/<id>/profile.png`: Grok Imagine, character-select portrait (has a small Grok watermark).

To redo one: `node refs/make_refs.mjs kalari --only tpose --force`.
The Flow and Grok windows must be open and signed in: `node C:/Users/Admin/Downloads/3d/engine/imagegen/imagegen.mjs open flow`.

## 2. Kaggle: picture → `.glb`
1. One time: accept the terms on https://huggingface.co/facebook/dinov3-vitl16-pretrain-lvd1689m, then make a Read token. (Background removal uses `ZhengPeng7/BiRefNet`, MIT licence, not gated.)
2. On kaggle.com: **Create → New Notebook → File → Import Notebook** and choose `trellis2_t4_image_to_glb.ipynb`.
3. Right panel: **Accelerator: GPU T4 x2**, **Internet: On**. **Add-ons → Secrets**: add `HF_TOKEN`.
4. **Add Input → Upload**: upload the `refs` folder as a dataset.
5. **Run All**. The first run compiles for 20–40 min. Each fighter then takes a few minutes at `RESOLUTION = "512"`.
6. Download `out_models.zip` from the **Output** tab. After the first run, **Save Version** and add the notebook's output as an input next time, so it skips compiling.

## 2a. Chosen: Hunyuan3D 2.1 on Hugging Face (needs Hugging Face PRO)
`hf/hunyuan_batch.py` sends each `refs/<id>/tpose_front.png` to https://huggingface.co/spaces/tencent/Hunyuan3D-2.1. The Space makes the shape and the PBR texture in one call, and the script saves `models/<id>.glb` plus `models/<id>_shape.glb` (the untextured shape).

The Space books 270 s of GPU per model, which free accounts can't use, so you need a PRO account's token.

```powershell
$env:HF_TOKEN = "hf_..."           # your PRO account's Read token, typed in your own terminal
python hf/hunyuan_batch.py         # all fighters without a .glb; or name them: ... mma kalari
```

Options: `--seed 1234`, `--octree 256|384|512` (shape detail), `--steps 30`, `--force`. Then convert with `--faces 40000` (section 3) to make the meshes lighter for the game.

## 2b. Or: Microsoft's TRELLIS.2 Space on Hugging Face (needs Hugging Face PRO)
`hf/trellis_space_batch.py` sends each `refs/<id>/tpose_front.png` to https://huggingface.co/spaces/microsoft/TRELLIS.2 and saves `models/<id>.glb`. It needs no Kaggle, no compiling and no fp16 workaround, and runs the full-quality model on the Space's GPU.

The Space books a 360-second GPU slot per model. Anonymous calls are refused ("larger than the maximum allowed"). PRO allows tasks up to 40 min and has 8× the daily quota.

```powershell
python -m pip install --user gradio_client
$env:HF_TOKEN = "hf_..."          # your PRO account's Read token, typed in your own terminal
python hf/trellis_space_batch.py  # all fighters without a .glb; or name them: ... mma kalari
```

Options: `--resolution 512|1024|1536` (default 1024), `--seed 42`, `--faces 100000` (minimum the Space allows), `--texture 2048`, `--force`.

If the daily quota runs out, it stops. Run the same command later: finished fighters are skipped. Each fighter's result goes to `models/space_log.jsonl`. The Space's GLBs use WebP textures; the Blender step below converts them to PNG.

## 3. Blender: `.glb` → Mixamo FBX (on your PC)
Unzip `out_models.zip` into `Fight_me\models`, then:

```powershell
& "C:\Users\Admin\Downloads\3d\tools\blender-4.2.23-windows-x64\blender.exe" -b -P "C:\Users\Admin\Downloads\Fight_me\kaggle\glb_to_mixamo.py" -- "C:\Users\Admin\Downloads\Fight_me\models"
```

Add `--faces 40000` at the end to reduce heavy meshes (Hunyuan's are over 100k faces); textures are kept. Files ending in `_shape.glb` are skipped. Each model is joined into one mesh, put on the floor, centred and scaled to 1.80 m. You get `<id>.fbx` (textures embedded) and `<id>_obj.zip` (fallback).

## 4. Mixamo: rig and animate (free, needs an Adobe account)
1. https://www.mixamo.com → **Upload Character** → `<id>.fbx`. If the textures don't show, upload `<id>_obj.zip` instead.
2. If the character is lying down or facing away, use the rotate buttons until it stands facing you.
3. Place the markers: chin, wrists, elbows, knees, groin. Skeleton LOD: **Standard (65)** if the fingers are separated, otherwise **No fingers**.
4. Pick animations (search: "boxing", "kick", "taunt", "idle"). **Download → FBX Binary, With Skin**. Use 30 fps.
5. Load into Blender or a game engine. For three.js (like `index.html`), export from Blender as `.glb`. Each Mixamo download is one clip on the same skeleton.

## Tips
- TRELLIS.2 uses only the front picture and invents the back. Check the back before rigging.
- Arms clear of the body and visible feet give the cleanest rig. If the auto-rigger fails, regenerate the picture with `--force` (or another seed in Kaggle).
- `refs/<id>/tpose_front.png` has Flow's sparkle mark in the bottom-right corner. Background removal normally drops it. Check `<id>_cutout.png` in the Kaggle output.
- Licences for a commercial game: TRELLIS.2 and BiRefNet are MIT. DINOv3 has its own licence (read it when you accept it). Check the Flow and Grok terms for the pictures.
