"""Ether's sound engine: a long-lived process that keeps the models loaded.

The app starts it once and talks to it in JSON lines.

  stdin   {"cmd": "generate", "recipe": {...}, "seeds": [7, 8], "region": {...}, "title": "...", "folder": "..."}
          {"cmd": "cancel"}
          {"cmd": "warm", "model": "medium"}          load it now, so the next sound starts at once
          {"cmd": "rest", "after": 300}               give the models' memory back after that many seconds
                                                      without work; 0 for at once, below 0 for never
          {"cmd": "count", "text": "...", "key": 1}   how much of a prompt the model will read
  stdout  ready, step, decoding, done (once per seed), finished, cancelled, error, tokens, resting

A recipe holds the settings of a sound, named as in `Recipe` in Sources/Recipe.swift. The prompt is
passed to the model exactly as it arrives. The work itself is in pipeline.py.
"""

from __future__ import annotations

import json
import os
import queue
import re
import sys
import threading
import time
import traceback
import wave
from pathlib import Path

# The protocol owns the real stdout. Everything the runtime prints goes to stderr.
_wire = os.fdopen(os.dup(1), "w", buffering=1, encoding="utf-8")
os.dup2(2, 1)

os.environ["HF_HUB_OFFLINE"] = "1"  # the runtime would fetch missing models unasked; that is up to downloads.py

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent).resolve()
sys.path[:0] = [str(ROOT / "optimized" / "mlx" / "scripts"), str(Path(__file__).resolve().parent)]

PEAKS = 1200  # points in the waveform overview
SPARE_MEMORY = 2 * 10**9  # bytes MLX may keep for reuse; left alone it keeps 5 to 10 GB

_send_lock = threading.Lock()


def send(event: str, **data) -> None:
    with _send_lock:
        _wire.write(json.dumps({"event": event, **data}) + "\n")
        _wire.flush()


cancel = threading.Event()
jobs: queue.Queue = queue.Queue()
tokenizer = None  # the text encoder's own, loaded apart from its weights


def count(text: str, key) -> None:
    """Tokens in a prompt, and where the model stops reading if there are too many (in UTF-16 units)."""
    if tokenizer is None:
        return
    ids, cut = tokenizer.Encode(text), None
    if len(ids) > 256:
        read = os.path.commonprefix([text, tokenizer.Decode(ids[:256])])
        cut = len(read.encode("utf-16-le")) // 2
    send("tokens", key=key, count=len(ids), cut=cut)


def read_commands() -> None:
    for line in sys.stdin:
        try:
            message = json.loads(line)
        except ValueError:
            continue
        command = message.get("cmd")
        if command == "cancel":
            cancel.set()
        elif command == "count":
            try:
                count(message["text"], message.get("key"))
            except Exception:  # only the counter is lost; this thread also carries cancel
                traceback.print_exc()
        elif command in ("generate", "warm", "rest"):
            jobs.put(message)
    os._exit(0)  # the app closed the pipe or died: never linger holding gigabytes


def load_tokenizer() -> None:
    global tokenizer
    import numpy as np
    import sentencepiece
    from weights import SCRIPT_DIR

    with np.load(SCRIPT_DIR / "models" / "mlx" / "t5gemma_f16.npz") as store:
        reader = sentencepiece.SentencePieceProcessor()
        reader.LoadFromSerializedProto(store["TOKENIZER_MODEL"].tobytes())
    tokenizer = reader


def main() -> None:
    import mlx.core as mx
    import numpy as np
    import pipeline

    mx.set_cache_limit(SPARE_MEMORY)

    def save(folder: Path, audio, recipe: dict, seed: int, region: dict | None, title: str, started: float) -> str:
        """Write the WAV and, beside it in .ether, how it was made. Returns the path of the latter."""
        (folder / ".ether").mkdir(parents=True, exist_ok=True)
        words = " ".join(re.sub(r"[^\w\s-]", "", title or recipe["prompt"]).split())[:60].strip() or "untitled"
        name = stem = f"{words} {time.strftime('%Y-%m-%d %H.%M.%S')}"
        copy = 2
        while (folder / f"{name}.wav").exists():
            name, copy = f"{stem} {copy}", copy + 1
        path = folder / f"{name}.wav"
        with wave.open(str(path), "wb") as file:
            file.setnchannels(2)
            file.setsampwidth(2)
            file.setframerate(pipeline.RATE)
            # Rounded, not cut, so that parts kept from another sound stay the same to the bit.
            file.writeframes(np.rint(audio.T * 32767).astype("<i2").tobytes())
        loudest = np.abs(audio).max(axis=0)
        edges = np.linspace(0, len(loudest), min(PEAKS, len(loudest)) + 1).astype(int)
        peaks = np.maximum.reduceat(loudest, edges[:-1])
        record = {
            "path": str(path), "title": title, "prompt": recipe["prompt"], "model": recipe["model"], "seed": seed,
            "seconds": audio.shape[1] / pipeline.RATE, "created": time.time(), "took": round(time.time() - started, 2),
            "recipe": {**recipe, "seed": seed}, "region": region,
            "peaks": np.round(peaks / max(float(peaks.max()), 1e-6), 3).astype(float).tolist(),
        }
        details = folder / ".ether" / f"{name}.json"
        details.write_text(json.dumps(record))
        return str(details)

    def generate(job: dict) -> None:
        recipe, region, seeds = job["recipe"], job.get("region"), job["seeds"]
        wanted = [s["path"] for s in recipe.get("sources") or []] + [x["path"] for x in recipe.get("loras") or []]
        for path in wanted + ([region["path"]] if region else []):
            if not Path(path).is_file():
                raise FileNotFoundError(f"This file is no longer there: {path}")
        for index, seed in enumerate(seeds):
            started = time.time()
            audio = pipeline.make(
                {**recipe, "seed": seed, "region": region},
                on_step=lambda i, n, index=index: send("step", i=i, n=n, index=index, count=len(seeds)),
                on_decode=lambda index=index: send("decoding", index=index, count=len(seeds)),
                cancelled=cancel.is_set,
            )
            record = save(Path(job["folder"]), audio, recipe, seed, region, job.get("title", ""), started)
            send("done", record=record, index=index, count=len(seeds))
        send("finished")

    def warm(model: str) -> None:
        """Load all that a sound needs and run it once, unheard."""
        if model in installed and not pipeline.is_loaded(model) and jobs.empty():
            pipeline.make({"model": model, "from": "prompt", "prompt": "", "seconds": 1, "steps": 1, "seed": 0})

    installed = pipeline.installed_models()
    if installed:
        load_tokenizer()
    send("ready", models=installed, can_listen=bool(pipeline.installed_encoders()),
         max_seconds={m: pipeline.rt.MAX_SECONDS[m] for m in pipeline.MODELS})

    patience = 300.0  # seconds without work until the models are let go
    while True:
        waits = patience >= 0 and any(map(pipeline.is_loaded, installed))
        try:
            job = jobs.get(timeout=patience if waits else None)
        except queue.Empty:
            pipeline.free_all()
            send("resting")
            continue
        try:
            if job["cmd"] == "rest":
                patience = float(job["after"])
            elif job["cmd"] == "warm":
                warm(job["model"])
            else:
                cancel.clear()
                generate(job)
        except pipeline.Cancelled:
            send("cancelled")
        except Exception as e:
            traceback.print_exc()
            send("error", message=str(e) or type(e).__name__)


if __name__ == "__main__":
    threading.Thread(target=read_commands, daemon=True).start()
    main()
