"""Ether's sound engine: a long-lived process around the MLX runtime.

The app starts this once and talks to it in JSON lines. Models stay in memory
between sounds, so only the first one pays for loading.

  stdin   {"cmd": "generate", "id": 1, "model": "medium", "prompt": "...", ...}
          {"cmd": "cancel"}
          {"cmd": "warm", "model": "medium"}      load it now, so the next sound starts at once
  stdout  {"event": "ready" | "stage" | "step" | "done" | "cancelled" | "error" | "resting", ...}

Generation itself is optimized/mlx/scripts/sa3_gradio.py:run_generation, reused
unmodified. Two of the functions it calls are replaced: the sampler (_watched_sampler),
to report progress, stream the forming sound to the app and allow cancelling between
steps, and the model cache (get_dit), to keep one copy of each model for every length.
"""

from __future__ import annotations

import gc
import json
import os
import queue
import re
import sys
import threading
import time
import traceback
from pathlib import Path

# The protocol owns the real stdout. Everything the runtime prints goes to stderr.
_wire = os.fdopen(os.dup(1), "w", buffering=1, encoding="utf-8")
os.dup2(2, 1)

ROOT = Path(__file__).resolve().parent.parent
if len(sys.argv) > 1:
    ROOT = Path(sys.argv[1]).resolve()
MLX = ROOT / "optimized" / "mlx"
OUT = Path(sys.argv[2] if len(sys.argv) > 2 else "~/Music/Ether").expanduser()
sys.path.insert(0, str(MLX / "scripts"))

FIELD_BINS = 64  # resolution of the forming-sound shape sent to the app
PEAK_BINS = 600  # waveform overview
BAND_RATE = 30  # loudness frames per second, for the figure's movement
REST_AFTER = 300  # seconds without work before the models' memory is given back
SPARE_MEMORY = 2 * 10**9  # bytes MLX may keep for reuse between sounds; left alone it keeps 5 to 10 GB

_send_lock = threading.Lock()


def send(event: str, **data) -> None:
    with _send_lock:
        _wire.write(json.dumps({"event": event, **data}) + "\n")
        _wire.flush()


class Cancelled(Exception):
    pass


cancel = threading.Event()
jobs: queue.Queue = queue.Queue()


def read_commands() -> None:
    for line in sys.stdin:
        try:
            msg = json.loads(line)
        except ValueError:
            continue
        if msg.get("cmd") == "cancel":
            cancel.set()
        elif msg.get("cmd") in ("generate", "warm"):
            jobs.put(msg)
    os._exit(0)  # the app closed the pipe or died: never linger holding gigabytes


def main() -> None:
    threading.Thread(target=read_commands, daemon=True).start()
    send("stage", name="waking")

    import mlx.core as mx
    import numpy as np
    import sa3_gradio as rt
    from weights import is_present

    mx.set_cache_limit(SPARE_MEMORY)
    original_sampler = rt.sample_flow_pingpong
    loaded = {}  # model name -> DiT

    def get_dit(name, T_lat, dtype, lora_specs=None, num_steps=8):
        # The runtime loads the model again whenever the length changes. The model doesn't
        # depend on it: the audio is identical to the bit with one copy for every length.
        started = time.time()
        if name not in loaded:
            loaded[name] = rt.load_dit(name, T_lat=T_lat, dtype=dtype)[0]
        return loaded[name], (time.time() - started) * 1000

    rt.get_dit = get_dit

    def field_of(x) -> list[float]:
        """Energy of a latent along time, as FIELD_BINS values in 0..1."""
        e = np.array(mx.sqrt(mx.mean(x.astype(mx.float32) ** 2, axis=1))[0])
        at = np.linspace(0, len(e) - 1, FIELD_BINS)
        e = np.interp(at, np.arange(len(e)), e)
        lo, hi = float(e.min()), float(e.max())
        return [round(float(v), 3) for v in (e - lo) / max(hi - lo, 1e-6)]

    def _watched_sampler(model_fn, x, sigmas, **kw):
        if warming:
            return original_sampler(model_fn, x, sigmas, **kw)
        total = sigmas.shape[0] - 1
        send("step", i=0, n=total, field=field_of(x))
        step = 0

        def watched(x_in, t):
            nonlocal step
            if cancel.is_set():
                raise Cancelled
            v = model_fn(x_in, t)
            clean = x_in - t.reshape(-1, 1, 1).astype(x_in.dtype) * v
            mx.eval(v, clean)
            step += 1
            send("step", i=step, n=total, field=field_of(clean))
            return v

        out = original_sampler(watched, x, sigmas, **kw)
        send("stage", name="decoding")
        return out

    rt.sample_flow_pingpong = _watched_sampler

    models = [
        name for name in ("medium", "sm-music", "sm-sfx")
        if is_present(rt.DIT_CHOICES[name]["ckpt"])
    ]
    encoders = [n for n, spec in rt.ENCODER_CHOICES.items() if is_present(spec[2])]

    def codec_for(model: str, needs_encoder: bool) -> str:
        """The model's own codec, or the other one if its encoder isn't installed.
        SAME-S and SAME-L share a latent space, so either works with any model."""
        own = rt.DEFAULT_DECODERS[model]
        if needs_encoder and own not in encoders and encoders:
            return encoders[0]
        return own

    def describe(audio: np.ndarray) -> dict:
        """Waveform overview plus low/mid/high loudness over time."""
        mono = audio.mean(axis=0)
        edges = np.linspace(0, len(mono), PEAK_BINS + 1).astype(int)
        peaks = np.maximum.reduceat(np.abs(mono), edges[:-1])
        size, hop = 2048, rt.SAMPLE_RATE // BAND_RATE
        frames = np.lib.stride_tricks.sliding_window_view(np.pad(mono, (0, size)), size)[:len(mono):hop]
        window = np.hanning(size)
        freqs = np.fft.rfftfreq(size, 1 / rt.SAMPLE_RATE)
        masks = [freqs < 220, (freqs >= 220) & (freqs < 2500), freqs >= 2500]
        rows = []
        for i in range(0, len(frames), 128):
            power = np.abs(np.fft.rfft(frames[i:i + 128] * window)) ** 2
            rows.append(np.stack([power[:, m].sum(axis=1) for m in masks], axis=1))
        bands = np.sqrt(np.concatenate(rows))
        bands = bands / np.maximum(np.percentile(bands, 98, axis=0), 1e-3)
        bands = np.clip(bands, 0, 1) ** 0.7
        return {
            "peaks": np.round(peaks / max(peaks.max(), 1e-6), 3).astype(float).tolist(),
            "bands": np.round(bands, 3).astype(float).tolist(),
        }

    warming = False

    def warm(model: str) -> None:
        """Load all that a sound needs and run it once, unheard."""
        nonlocal warming
        if model not in models or model in loaded or not jobs.empty():
            return
        warming = True
        try:
            rt.run_generation(model, codec_for(model, False), "hush", "", 1.0, 1, 0, 1.0, 1.0, 1.0)
        finally:
            warming = False

    def rest() -> None:
        """Give the memory back. The next sound, or the app coming forward, loads it again."""
        rt._t5 = None
        for cache in (loaded, rt._cond_cache, rt._dec_cache, rt._enc_cache):
            cache.clear()
        gc.collect()
        mx.clear_cache()
        send("resting")

    def generate(job: dict) -> None:
        started = time.time()
        model = job["model"]
        seconds = float(min(max(job["seconds"], 1), rt.MAX_SECONDS[model]))
        guide, region = job.get("guide"), job.get("region")
        for path in filter(None, (guide, region and region["path"])):
            if not Path(path).is_file():
                raise FileNotFoundError(f"This sound file is no longer there: {path}")
        send("stage", name="loading")
        audio, _ = rt.run_generation(
            model, codec_for(model, bool(guide or region)),
            job["prompt"], job.get("negative", ""), seconds,
            int(job["steps"]), int(job["seed"]), float(job["guidance"]), 1.0,
            max(rt.MIN_SIGMA, float(job.get("change", 1.0))) if guide else 1.0,
            a2a_audio_path=guide,
            inpaint_audio_path=region["path"] if region else None,
            inpaint_range_sec=(region["start"], region["end"]) if region else None,
        )
        if cancel.is_set():
            raise Cancelled
        if not np.isfinite(audio).all():
            raise RuntimeError("The model returned unusable audio. Try another seed.")
        audio = np.clip(audio, -1, 1)

        OUT.mkdir(parents=True, exist_ok=True)
        (OUT / ".ether").mkdir(exist_ok=True)
        words = re.sub(r"[^\w\s-]", "", job.get("title") or job["prompt"])
        stem = " ".join(words.split())[:60].strip() or "untitled"
        stem = f"{stem} {time.strftime('%Y-%m-%d %H.%M.%S')}"
        path = OUT / f"{stem}.wav"
        rt._save_wav((audio.T * 32767).astype(np.int16), path)
        settings = {k: v for k, v in job.items() if k not in ("cmd", "id")}
        record = {**settings, "path": str(path), "seconds": audio.shape[1] / rt.SAMPLE_RATE,
                  "created": time.time(), "took": round(time.time() - started, 2),
                  **describe(audio)}
        (OUT / ".ether" / f"{stem}.json").write_text(json.dumps(record))
        send("done", id=job.get("id"), record=str(OUT / ".ether" / f"{stem}.json"))

    send("ready", models=models, can_reshape=bool(encoders),
         max_seconds={m: rt.MAX_SECONDS[m] for m in models})

    while True:
        try:
            job = jobs.get(timeout=REST_AFTER if loaded else None)
        except queue.Empty:
            rest()
            continue
        try:
            if job["cmd"] == "warm":
                warm(job["model"])
                continue
            cancel.clear()
            generate(job)
        except Cancelled:
            send("cancelled", id=job.get("id"))
        except Exception as e:
            traceback.print_exc()
            send("error", id=job.get("id"), message=str(e) or type(e).__name__)


if __name__ == "__main__":
    main()
