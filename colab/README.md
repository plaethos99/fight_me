# FIGHT ME on Google Colab: TRELLIS.2 + UniRig (TRELLIS Studio Pipeline)

- **`FightMe_TRELLIS2_UniRig_Colab.ipynb` (Recommended):** Full TRELLIS-Studio-style pipeline on Colab — **TRELLIS.2** (image -> textured `.glb`) + **UniRig** (AI skeleton prediction + neural skinning weights -> rigged `.glb`), using isolated Python environments so dependencies never conflict.
  Rebuild after editing the generator:
  `python colab/make_trellis2_unirig_nb.py colab/FightMe_TRELLIS2_UniRig_Colab.ipynb`
- **`FightMe_TRELLIS2_Colab.ipynb`:** TRELLIS.2-only notebook (unrigged `.glb`s).
  Rebuild: `python colab/make_colab_nb.py colab/FightMe_TRELLIS2_Colab.ipynb`

## Steps (about 5 minutes of your time; the first run then compiles for 15-25 minutes)
1. **Google Drive:** create the folder `MyDrive/FightMe` and upload `FightMe_refs.zip` (this folder) into it.
2. **Hugging Face:** accept the terms at https://huggingface.co/facebook/dinov3-vitl16-pretrain-lvd1689m and
   create a Read token at https://huggingface.co/settings/tokens.
3. **Colab:** go to https://colab.research.google.com, *File -> Upload notebook*, and choose `FightMe_TRELLIS2_UniRig_Colab.ipynb`.
4. *Runtime -> Change runtime type -> **A100 GPU***. (L4 and H100 work too. On a T4 it falls back to low detail.)
5. Click the key icon (**Secrets**) on the left, add `HF_TOKEN` with your token, and switch on *Notebook access*.
6. *Runtime -> Run all*, and allow the Google Drive prompt.
7. When it finishes, download `MyDrive/FightMe/trellis2_unirig_out.zip` into this `colab` folder, unzip it, and run `blender_scripts/unirig_to_game.py` to normalize & map the UniRig rigs into `godot/models/` (preserving 100% of UniRig's neural skinning weights).

## Settings (first code cell)
| Setting | Default | Use |
|---|---|---|
| `ONLY` | all fighters | e.g. `["mma", "muaythai"]` for a quick first test |
| `SEEDS` | `[42]` | several seeds give variants to pick from |
| `RESOLUTION` | `auto` | A100 40 GB: `1024_cascade`; 80 GB: `1536_cascade`; L4: `1024_cascade`; T4: `512` |
| `TEXTURE_SIZE` | 2048 | 4096 for sharper textures |

## Where things go
- **Results:** `MyDrive/FightMe/trellis2_out/<fighter>_seed<N>.glb` and `<fighter>_cutout.png`, plus `trellis2_out.zip`.
- **Compiled parts cache:** `MyDrive/FightMe/trellis2_wheels/` (one folder per GPU type). Delete it to force a fresh compile.
- **Re-running:** finished fighters are skipped, so a disconnected session can simply be run again.
