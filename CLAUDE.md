# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Stable Audio 3 (SA3): inference and LoRA fine-tuning for Stability AI's latent-diffusion audio models. The PyTorch package is `stable_audio_3/`; `optimized/` holds three separate runtimes (MLX, TFLite, TensorRT) that reimplement the same models.

## Commands

```bash
uv sync --extra ui --extra lora    # everything; the dev group (pytest, ruff) is included by default
uv sync --inexact                  # keep packages that aren't in the lockfile, i.e. a manually installed flash-attn
```

A plain `uv sync` removes both unlisted extras and `flash-attn` (deliberately not in `pyproject.toml`; needed for `medium`, see the [original README](https://github.com/Stability-AI/stable-audio-3#flash-attention); the one here is only about Ether).

```bash
uv run ruff check . && uv run ruff format --check .     # what CI's lint job runs

uv run python -m pytest tests/test_cli.py                          # one file
uv run python -m pytest tests/test_cli.py -k inpaint               # by name
uv run python -m pytest "tests/test_inference.py::test_text_to_audio[small-music]"
uv run python -m pytest --save-audio                               # also write wavs to test_audio_outputs/
```

Tests by what they need:
- **No weights, fast**: `test_cli.py` (model mocked), `test_trt_lora_rank.py`, `test_mlx_latent_dataset.py`, `test_gradio_interface.py` (needs the `ui` extra; without it, collection of the whole suite errors out).
- **Download multi-GB weights from HF**: `test_inference.py`, `test_autoencoder.py`, `test_lora.py`. `medium*` and `same-l` cases skip without CUDA. The full suite therefore isn't a quick check.
- **Skipped unless `mlx` is importable**: the other `test_mlx_*.py`. `test_mlx_lora.py` needs torch and mlx in the same environment, since it checks parity between the two implementations.

CI doesn't run `tests/` at all: only ruff, plus path-filtered jobs for `optimized/mlx` and `optimized/tflite`. Those runtimes' own weight-free tests:

```bash
pytest optimized/mlx/scripts/test_lora_merge.py -q          # in an env with optimized/mlx/requirements.txt + pytest
python optimized/tflite/scripts/test_windows_compat.py      # unittest, in an env with optimized/tflite/requirements.txt
python optimized/tflite/scripts/test_lora_patch.py          # unittest; model-dependent cases skip without local .tflite files
```

Running things:

```bash
uv run stable-audio --model small-music -p "lo-fi beat, 90 BPM" --duration 30 -o beat.wav
uv run python run_gradio.py --model medium [--lora-ckpt-path a.safetensors b.safetensors]   # launches with share=True (public link)
uv run python scripts/pre_encode_dataset.py --model same-s --data_dir ./my_data --output_path ./latents_out
uv run python scripts/train_lora.py --model medium-base --data_dir ./my_data --save_dir ./lora_out   # or --encoded_dir ./latents_out
```

`SAT_VERBOSE=1` turns on `vprint` output; `ENABLE_TORCH_COMPILE=1` opts into `torch.compile`.

## Lint scope

Ruff is pinned to an exact version because CI resolves it from `pyproject.toml` and formatter output changes between releases. To bump it, reformat and commit both together. Ruff excludes `optimized/` and most of the package (`models`, `inference`, `interface`, `data`, `training`), so only the top-level modules, `scripts/`, `tests/` and `run_gradio.py` are formatted. Don't reformat the excluded directories.

## PyTorch package architecture

**Model registry and loading.** `model_configs.py` maps names to HF repos: post-trained (`small-music`, `small-sfx`, `medium`), `*-base`, and autoencoders (`same-s`, `same-l`). Architecture isn't in this repo: each HF repo's `model_config.json` drives construction through `factory.py`, and `loading_utils.copy_state_dict` loads the weights. That function only prints a message and skips keys that are missing or have the wrong shape, so a renamed module attribute produces a silently broken model rather than an error.

**Object nesting** (three things are called `model`):
- `StableAudioModel` (`model.py`) is the public API: `generate()`, `load_lora()`, `set_lora_strength()`.
- `.model` is `ConditionedDiffusionModelWrapper`, which holds `.conditioner` (T5Gemma for `prompt`, a number embedder for `seconds_total`), `.pretransform` (the SAME autoencoder, also exposed as `StableAudioModel.same`) and `.model`.
- `.model.model` is `DiTWrapper` (also exposed as `StableAudioModel.dit`), and `.model.model.model` is the `DiffusionTransformer`.

Samplers and LoRA operate on the `DiTWrapper` level. T5Gemma is stored through `__dict__` when frozen, so it is absent from `state_dict()`, `parameters()` and LoRA targeting.

**Generation flow** in `generate()`: build conditioning dicts → pick a latent length from `seconds_total` plus padding, aligned to the autoencoder's chunking (variable-length; `sample_size` is only a cap) → encode `init_audio`/`inpaint_audio` to latents → `sample_diffusion` (`inference/sampling.py`) → decode and truncate. Audio is 44.1 kHz stereo; latents are 256-dim at 4096x downsampling. Things that must stay consistent:
- Inpaint masks use 1 = keep, 0 = regenerate, and are zeroed past the real duration to match training. Mask and masked latents are always passed as conditioning, as zeros for plain text-to-audio.
- `diffusion_objective` comes from the config and selects the default sampler: `rf_denoiser` (post-trained) uses `pingpong` with about 8 steps and CFG 1; `rectified_flow` (base) uses `euler` and wants about 50 steps and CFG around 7.
- The training timestep shift (`dist_shift`) and the sampling one (`sampling_dist_shift`) are separate configs.

**Attention backends.** `Attention.apply_attn` in `models/transformer.py` uses flash-attn if installed, otherwise falls back for sliding-window attention through flex_attention, chunked-halo SDPA, then fully masked SDPA. Fallback failures are only logged at debug level. SAME-L relies on sliding windows; SAME-S uses chunked attention so it can run on CPU. Static/glitch output from `medium` usually means a flash-attn problem.

**Precision.** `from_pretrained` uses fp16 only on CUDA. APG guidance needs float64, which MPS lacks, so base models with CFG are tested on CUDA or CPU only.

## LoRA

Train on a `*-base` checkpoint (`train_lora.py` rejects others) and apply to the matching post-trained model.

- Adapters (`models/lora/`) are `nn.utils.parametrize` parametrizations on every `Linear`/`Conv1d` in both the DiT wrapper and the conditioner, filtered by `include`/`exclude` substrings with `[i-j]` range expansion. Multiple LoRAs stack as consecutive parametrizations, addressed by `lora_index`.
- Per-LoRA sigma intervals and layer filters are applied inside `DiffusionTransformer.forward` at each step, not in the sampler.
- `lora_strength` must also interpolate DoRA/BoRA magnitudes toward the base norm (`_blend_magnitude`), so strength is continuous at 0.
- Checkpoint keys look like `<layer>.parametrizations.weight.<index>.{lora_A,lora_B,magnitude,M_xs,...}` with a JSON `lora_config` in the safetensors metadata. **All the optimized runtimes parse this format**, so changing it means changing them too. Tensors are saved as fp16 except `baked_vnorm_row` (DoRA row norms, computed at save time, fp32 on purpose).
- `train_lora.py` checkpoints through Lightning's `ModelCheckpoint`, which writes LoRA-only `.ckpt` files. The safetensors path with baked norms is `DiffusionCondTrainingWrapper.export_lora_safetensors`, which nothing calls currently; `convert_lora_ckpt_to_safetensors` converts without baking, and `models/lora/bake_dora.sh` adds norms afterwards. The PyTorch loader accepts both formats, but the MLX and TFLite runtimes refuse pickle files, so a `.ckpt` has to be converted first.

## Optimized runtimes

`optimized/{mlx,tflite,tensorRT}` are self-contained: each has its own `install.sh`, requirements, `.venv` and `./sa3` wrapper, and they don't import `stable_audio_3` at inference time (some build, quantize and parity scripts do, or import `stable_audio_tools`). Weights download on first use from `stabilityai/stable-audio-3-optimized`. Because each reimplements the DiT, SAME, sampler and LoRA math, a behavioural fix in one (schedule, masking, LoRA strength) usually has to be ported to the others by hand.

- **mlx** (Apple Silicon): model code in `models/defs/`, with separate small and medium DiTs. The only runtime that also trains LoRAs. It follows the conventions of the external [underfit](https://github.com/dada-bots/underfit) trainer, listed in `TRAINING_CONVENTIONS.md`; keep its defaults and checkpoint format aligned with that. DiT runs in fp16, but the SAME decoder must stay fp32.
- **tflite** (CPU; macOS/Linux/Windows): graphs contain a ladder of fixed-length "rungs", and the runtime picks the smallest that fits (`docs/RUNGS.md`). LoRAs are patched into the weights, which needs the fp32 DiT. Has to keep working on Windows (no symlink privilege, native code pages, `.bat`/`.ps1` twins of the shell scripts).
- **tensorRT** (Linux + NVIDIA): engines are compiled per GPU architecture (`models/sm_<cc>/`). Weights are baked into the plan, so LoRAs enter as network inputs through a low-rank branch (`scripts/lora/README.md`). `scripts/lora/grep_gate.sh` is the pre-publish check for things that must not appear in this public repo, such as unreleased model names, private paths and private adapters.

## Ether (`ether/`)

A native Mac app (SwiftUI + AppKit) over the MLX runtime. Build with `./ether/build.sh`; it needs only the Xcode command line tools, which is why views use `@Local` instead of `@State` (a macro in the macOS 27 SDK that needs full Xcode).

- `engine.py` speaks JSON lines with `Sources/Engine.swift` (the protocol is in its docstring), `pipeline.py` makes one sound, and `downloads.py` is the only thing that downloads: the engine sets `HF_HUB_OFFLINE`, because the runtime would fetch missing models unasked.
- `pipeline.py` builds on names inside `optimized/mlx/scripts/sa3_gradio.py`, including private ones (`rt.*`), so renaming those breaks the app. For the settings both have, its samples are identical to `run_generation`'s, except when a sound starts from another one (see `falling`) or goes over 1 (see `fitted`); keep it that way.
- Nothing is cut off at ±1: a sound that is louder is turned down as a whole, and its record in `.ether` says by how much (`gain`). The model works at its own level, so whatever reads a sound to make another one divides by `gain_of` first. Files are 32-bit float, and `read` must not send those through the runtime, which rounds them to 16 bits and clips.
- Don't call anything in `ether/` `models.py`: it would hide the runtime's `models` package.
- The prompt goes to the model exactly as typed. Controls that add descriptors may only edit the visible text (`Tags` in `Recipe.swift`), and nothing starts out filled in.
- Redoing a part must leave the rest of the file identical, except for 20 ms at each join (`splice`). Only if the new part is too loud for the file, everything is turned down together.
- `Recipe.from` says what a sound is made from: the prompt alone, Sources or Blend. The list keeps its sounds in all three, so use `Recipe.used`, not `sources`, to know what counts. Nothing may fall back to the prompt alone in silence (`Studio.lack`).
- A sound that starts from another one has its own noise levels (`falling`) and its own ping-pong (`_pingpong_from`). The runtime, like the PyTorch package, sets only the first level: the next one goes up again, from 0.45 to 0.77 with 8 steps and to 0.83 with 30, and wipes the source out. Test whatever follows a source at 8 steps and Guidance 1, and at 30 steps and Guidance 3 too.
- Harmony is a pull, not a grid: `harmony.py` moves the model's clean estimate at each step, and nothing is retuned, snapped or quantised afterwards. The material is meant to keep a will of its own. Without a harmony a sound must stay identical to the bit.
- `Harmony.swift` turns chords and scales into tones, and the engine only gets those. A chord that can't be read stops Generate with a warning; it is never skipped in silence. `tuner.npz` works for every model, because SAME-S and SAME-L share their latents.
- A blend is made in the SAME latents (`blend`), not in the audio. A source is followed up to a level of about 0.8, and at 0.9 only a trace is left, whichever model it is: that is why Melt ends at `MELTED`. The numbers in the help tags come from the same measurements.
- Anything that is dragged uses `MouseArea` or another AppKit view, not SwiftUI's `DragGesture`: it can't move the window by accident, and it can be tested by sending events to the window.
- Whatever takes a dropped sound goes through `Dragged` (`Controls.swift`), which also takes files that another program only promises. macOS hands those over only during a real drag, so that step can't be tested with events.
- What the window says about the prompt has to stay true. `Studio.heedsPrompt` switches the box off only while the prompt has no effect, and `Recipe.usesModel` mirrors the place in `make` that leaves the model out at a noise level of 0.01.
- No SwiftUI animation or frequent `TimelineView` that never ends: each frame lays out the whole window. The playhead and the meters are Core Animation layers.
- The main window holds what makes a sound, and all of it belongs to `Preset` (`Presets.swift`), which is used both for preset files and for what is remembered between launches. What belongs to the app goes into `Options` (`Options.swift`) and its window. A new field in `Source`, `Recipe`, `Preset` or `Options` also needs its line in that type's `init(from:)`, which falls back to the default, so older files keep working.
- How it looks is up to a `Theme` (`Theme.swift`), a value handed on through the environment: colours, typefaces, and closures that draw every surface and control. The code that lays things out never asks which theme it is. A theme changes no size, place or word: a new one is one more value in `Theme.all`, where the first is the default. Compare the frames of every window with Aqua's after touching one.
- Favorites are file names in `.ether/favorites.json` (`Favorites.swift`), not a field of the records, which the engine writes. What the list is narrowed down to isn't remembered, and a sound made since then is always shown.
- Whatever replaces the prompt and the settings goes through `Studio.apply` and first keeps what was there in `previous`, so that it can be brought back.
- The CPU meter reads each core (`host_processor_info`): macOS renews the total from `host_statistics` only a few times a second, which is too slow for the faster rates.
- `Resources/Hints.md` holds the help tags. Every `HintButton("key")` needs an entry there with ten ideas.
- `attic/` keeps earlier designs on purpose. They aren't built.
