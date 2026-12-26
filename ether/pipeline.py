"""From the settings of a sound to its samples.

The steps are those of optimized/mlx/scripts/sa3_gradio.py:run_generation, and for everything that
function can do the audio is the same to the bit, except when it starts from a sound (see `falling`)
or is louder than a file can play (see `fitted`). What makes a sound lean on chords is in harmony.py.
They are written out here because Ether also needs several source sounds in order, several regions at
once, other samplers, the base models and extra room at the end. Models, samplers and LoRA merging
still come from the runtime.
"""

from __future__ import annotations

import copy
import gc
import hashlib
import json
import math
from collections import OrderedDict
from pathlib import Path

import harmony
import mlx.core as mx
import numpy as np
import sa3_gradio as rt
import soundfile as sf
from models.defs.lora_merge import LoraError, apply_conditioner_lora
from weights import is_present

RATE = rt.SAMPLE_RATE
FRAME = rt.SAMPLES_PER_LATENT  # samples per latent frame, about 93 ms
TOKENS = 256  # what the text encoder reads; anything longer is cut off
SEAM = 882  # samples of crossfade between kept and new audio, 20 ms
LOUDEST = 0.89  # where the peak of a sound goes that was over 1, so -1 dB
TUNED = 8  # steps the post-trained models were tuned for
MELTED = 0.83  # the noise level that Melt goes up to: above it, little is left of the sounds of a blend

# The base checkpoints use the same architecture and file layout as the post-trained ones.
BASE = {"medium-base": "medium", "sm-music-base": "sm-music", "sm-sfx-base": "sm-sfx"}
for _name, _tuned in BASE.items():
    rt.DIT_CHOICES[_name] = {**rt.DIT_CHOICES[_tuned], "ckpt": f"models/mlx/dit_{_name}_f16.npz"}
    rt.DEFAULT_DECODERS[_name] = rt.DEFAULT_DECODERS[_tuned]
    rt.MAX_SECONDS[_name] = rt.MAX_SECONDS[_tuned]
MODELS = ("medium", "sm-music", "sm-sfx", *BASE)
TITLES = {
    "medium": "Medium", "sm-music": "Small Music", "sm-sfx": "Small SFX",
    "medium-base": "Medium Base", "sm-music-base": "Small Music Base", "sm-sfx-base": "Small SFX Base",
}  # fmt: skip

DTYPES = {"fp16": mx.float16, "fp32": mx.float32}


class Cancelled(Exception):
    pass


# ── Models in memory ─────────────────────────────────────────────────────────

_dits: OrderedDict = OrderedDict()  # (name, precision, LoRAs) -> DiT, most recent last
_latents: OrderedDict = OrderedDict()  # hash of audio + codec + length -> encoded audio


def lacking(name: str, decoder: str) -> str | None:
    """What has to be installed before this model can be used with this decoder."""
    parts = {
        f"The {TITLES[name]} model": rt.DIT_CHOICES[name]["ckpt"],
        f"The {decoder.upper()} decoder": rt.DECODER_CHOICES[decoder][3],
        "The text encoder": rt.T5GEMMA_NPZ_REL,
    }
    return next((title for title, path in parts.items() if not is_present(path)), None)


def installed_models() -> list[str]:
    return [name for name in MODELS if not lacking(name, rt.DEFAULT_DECODERS[name])]


def installed_encoders() -> list[str]:
    return [name for name, spec in rt.ENCODER_CHOICES.items() if is_present(spec[2])]


def is_loaded(name: str) -> bool:
    return any(key[0] == name for key in _dits)


def get_dit(name: str, precision: str, loras: list | None, steps: int):
    """One copy per model, for every length: the audio doesn't depend on the length it was loaded with.

    A LoRA always goes on a fresh copy, and one that comes and goes between steps on a fresh copy every
    time. The runtime can take one off again, but that leaves rounding errors in the weights, and the
    same settings should always give the same sound. Loading takes a quarter of a second."""
    key = (name, precision, rt._lora_sig(loras, steps))
    if any(x["steps"] for x in loras or []):
        _dits.pop(key, None)
    if key not in _dits:
        while len(_dits) >= 2:
            _dits.popitem(last=False)
            rt._free_to_pool()
        model = rt.load_dit(name, T_lat=320, dtype=DTYPES[precision])[0]
        rt._reconcile_lora(model, name, loras, steps)
        _dits[key] = model
    _dits.move_to_end(key)
    return _dits[key]


def free_all() -> None:
    rt._t5 = None
    for cache in (_dits, _latents, rt._cond_cache, rt._dec_cache, rt._enc_cache):
        cache.clear()
    gc.collect()
    mx.clear_cache()


def pick_decoder(job: dict) -> str:
    chosen = job.get("decoder") or "auto"
    return rt.DEFAULT_DECODERS[job["model"]] if chosen == "auto" else chosen


def pick_encoder(decoder: str) -> str:
    """The decoder's own encoder, or the other one if only that is installed: SAME-S and SAME-L share
    a latent space."""
    have = installed_encoders()
    if decoder in have:
        return decoder
    if not have:
        raise RuntimeError("Working from a sound needs an audio encoder. Install the Medium model in Models.")
    return have[0]


# ── Audio in ─────────────────────────────────────────────────────────────────


def read(path: str, start: float | None = None, end: float | None = None) -> np.ndarray:
    """Stereo float32 at 44.1 kHz from any common format, optionally only a part of it."""
    audio = _fine(path)
    if audio is None:
        audio = rt.read_audio_any(path)
    a = int(round((start or 0) * RATE))
    b = audio.shape[1] if end is None else int(round(end * RATE))
    part = audio[:, max(a, 0) : max(b, a + 1)]
    if part.shape[1] < RATE // 50:
        raise ValueError("One of the source sounds is empty or shorter than 20 ms.")
    return part


def _fine(path: str) -> np.ndarray | None:
    """A file with more than 16 bits, such as Ether's own, just as it is. The runtime would round it to 16 bits
    and cut off what is over 1. None if it has to be converted anyway."""
    try:
        info = sf.info(path)
        if info.samplerate != RATE or info.subtype not in ("FLOAT", "PCM_24", "PCM_32"):
            return None
        audio = sf.read(path, dtype="float32", always_2d=True)[0].T
    except sf.LibsndfileError:
        return None
    return np.ascontiguousarray(audio[:2] if len(audio) > 1 else np.repeat(audio, 2, axis=0))


def write(path: str, audio: np.ndarray) -> None:
    """A WAV in 32-bit float, so that parts kept from another sound stay the same to the bit."""
    sf.write(path, audio.T, RATE, format="WAV", subtype="FLOAT")


def fitted(audio: np.ndarray) -> tuple[np.ndarray, float]:
    """The models go up to 10 dB over what a file can play when they make something loud. The runtime cuts that
    off, which distorts it. Here the whole sound is turned down instead. Also returns by how much."""
    peak = float(np.abs(audio).max())
    gain = LOUDEST / peak if peak > 1 else 1.0
    return (audio * np.float32(gain) if gain < 1 else audio), gain


def gain_of(path: str) -> float:
    """How much `fitted` turned down this file. The model goes on at its own level, not at the one of the file, so
    whatever is made from a sound has to undo this first. 1 for any other file, and for Ether's before 1.2."""
    file = Path(path)
    try:
        gain = float(json.loads((file.parent / ".ether" / f"{file.stem}.json").read_text()).get("gain", 1))
    except (OSError, ValueError, TypeError, AttributeError):
        return 1.0
    return gain if 0 < gain <= 1 else 1.0


def encode(audio: np.ndarray, codec: str, T: int, dtype) -> mx.array:
    """Audio to T latent frames, cut or padded with silence to fit."""
    key = (hashlib.sha1(np.ascontiguousarray(audio).tobytes()).hexdigest(), codec, T)
    if key not in _latents:
        encoder, modulo = rt.get_encoder(codec)
        frames = T
        if (T * 16) % modulo != 0:
            frames = math.ceil((T * 16) / modulo) * modulo // 16
        size = frames * FRAME
        audio = audio[:, :size] if audio.shape[1] >= size else np.pad(audio, ((0, 0), (0, size - audio.shape[1])))
        latents = encoder(mx.array(rt.patch_audio(audio[None, ...], patch_size=256)))[..., :T]
        mx.eval(latents)
        while len(_latents) >= 32:
            _latents.popitem(last=False)
        _latents[key] = np.array(latents.astype(mx.float32))
    return mx.array(_latents[key]).astype(dtype)


def _join(a: np.ndarray, b: np.ndarray, overlap: int) -> np.ndarray:
    """b after a, crossfaded at equal power over `overlap` samples."""
    overlap = min(overlap, a.shape[1], b.shape[1])
    if overlap <= 0:
        return np.concatenate([a, b], axis=1)
    t = np.linspace(0, np.pi / 2, overlap, dtype=np.float32)
    middle = a[:, -overlap:] * np.cos(t) + b[:, :overlap] * np.sin(t)
    return np.concatenate([a[:, :-overlap], middle, b[:, overlap:]], axis=1)


def in_sequence(clips: list[np.ndarray], size: int, crossfade: int) -> np.ndarray:
    """The clips one after another in exactly `size` samples: each gives up the same share of its end
    if they are too long together, and they start over if they are too short."""
    crossfade = min(crossfade, *(c.shape[1] // 2 for c in clips))
    total = sum(c.shape[1] for c in clips)
    room = size + crossfade * (len(clips) - 1)
    if total > room:
        clips = [c[:, : max(int(c.shape[1] * room / total), 1)] for c in clips]
        crossfade = min(crossfade, *(c.shape[1] // 2 for c in clips))
    out, turn = clips[0], 1
    while turn < len(clips) or out.shape[1] < size:
        out = _join(out, clips[turn % len(clips)], crossfade)
        turn += 1
    return out[:, :size]


def blend(clips: list[np.ndarray], amounts: list[float], codec: str, T: int) -> mx.array:
    """The latents of one sound that is part each of the clips, matched in loudness. Short ones repeat.

    Latents that are simply averaged cancel out and come out flat. So each clip gives its average and its
    spread, per channel and by its amount, and what they do together over time is brought to that spread."""
    total = mean = spread = movement = 0.0
    for clip, amount in zip(clips, amounts):
        audio = in_sequence([clip], T * FRAME, SEAM)
        level = float(np.sqrt(np.mean(audio**2)))
        if amount <= 0 or level < 1e-5:
            continue
        audio = audio * (0.1 / level)
        latents = np.array(encode(audio / max(float(np.abs(audio).max()) / 0.98, 1.0), codec, T, mx.float32))
        center, width = latents.mean(axis=-1, keepdims=True), latents.std(axis=-1, keepdims=True) + 1e-4
        total, mean, spread = total + amount, mean + amount * center, spread + amount * width
        movement = movement + amount * (latents - center) / width
    if not total:
        raise ValueError("There is nothing to blend: every sound is silent or turned down to 0.")
    movement /= max(float(np.sqrt(np.mean(movement**2))), 1e-6)
    return mx.array(((mean + movement * spread) / total).astype(np.float32))


def with_gaps(clips: list[np.ndarray], size: int, gap: int) -> tuple[np.ndarray, list[tuple[int, int]]]:
    """The clips as they are, with room between them and after them. Returns the timeline and the parts
    of it that are still to be made, in samples. Every clip starts on a latent frame."""
    timeline, spans, at = np.zeros((2, size), dtype=np.float32), [], 0
    for i, clip in enumerate(clips):
        if i:
            start = math.ceil((at + max(gap, FRAME)) / FRAME) * FRAME
            spans.append((at, min(start, size)))
            at = start
        if at >= size:
            break
        part = clip[:, : size - at]
        timeline[:, at : at + part.shape[1]] = part
        at += part.shape[1]
    if at < size:
        spans.append((at, size))
    return timeline, [(a, b) for a, b in spans if b > a]


def splice(kept: np.ndarray, made: np.ndarray, spans: list[tuple[int, int]]) -> np.ndarray:
    """`made` inside the spans and `kept` everywhere else, to the sample, but for 20 ms around each join."""
    size = made.shape[1]
    new = np.zeros(size, dtype=np.float32)
    for a, b in spans:
        a, b = max(a, 0), min(b, size)
        new[a:b] = 1
        if a > 0:
            n = min(SEAM, a)
            new[a - n : a] = np.maximum(new[a - n : a], np.linspace(0, 1, n, dtype=np.float32))
        if b < size:
            n = min(SEAM, size - b)
            new[b : b + n] = np.maximum(new[b : b + n], np.linspace(1, 0, n, dtype=np.float32))
    kept = kept[:, :size] if kept.shape[1] >= size else np.pad(kept, ((0, 0), (0, size - kept.shape[1])))
    return np.where(new == 0, kept, np.where(new == 1, made, kept * (1 - new) + made * new))


# ── Samplers ─────────────────────────────────────────────────────────────────
# Ping-pong comes from the runtime. The others are ported from stable_audio_3/inference/sampling.py.


def _euler(velocity, x, sigmas):
    for i in range(len(sigmas) - 1):
        x = x + (sigmas[i + 1] - sigmas[i]) * velocity(x, sigmas[i], i)
        mx.eval(x)
    return x


def _rk4(velocity, x, sigmas):
    for i in range(len(sigmas) - 1):
        now, then = sigmas[i], sigmas[i + 1]
        dt = then - now
        k1 = velocity(x, now, i)
        k2 = velocity(x + dt / 2 * k1, now + dt / 2, i)
        k3 = velocity(x + dt / 2 * k2, now + dt / 2, i)
        k4 = velocity(x + dt * k3, max(then, 1e-5), i)  # the model isn't defined at exactly 0
        x = x + dt / 6 * (k1 + 2 * k2 + 2 * k3 + k4)
        mx.eval(x)
    return x


def _dpmpp(velocity, x, sigmas):
    def log_snr(t):
        return math.log(max(1 - t, 1e-10) / max(t, 1e-10))

    before = None
    for i in range(len(sigmas) - 1):
        now, then = sigmas[i], sigmas[i + 1]
        clean = x - now * velocity(x, now, i)
        slope = (then - now) / (max(1 - then, 1e-10) * max(now, 1e-10))
        target = clean
        if before is not None and then > 0:
            r = (log_snr(now) - log_snr(sigmas[i - 1])) / (log_snr(then) - log_snr(now))
            target = (1 + 1 / (2 * r)) * clean - (1 / (2 * r)) * before
        x = (then / max(now, 1e-10)) * x - (1 - then) * slope * target
        before = clean
        mx.eval(x)
    return x


def falling(steps: int, start: float) -> mx.array:
    """The noise levels for a sound that starts from another one: evenly in log-SNR from `start` to where the
    runtime's schedule ends, then 0.

    The runtime, like the PyTorch package, bends all levels and then only puts the first one back. After a step
    at 0.45 that goes up to 0.77, or to 0.83 with 30 steps, and the more steps, the less is left of the start."""
    first = math.log((1 - start) / start)
    levels = 1 / (1 + np.exp(np.linspace(max(first, -6.2), max(first + 1, 2.0), steps + 1)))
    levels = np.maximum(levels, rt.MIN_SIGMA)
    levels[0], levels[-1] = start, 0
    return mx.array(levels.astype(np.float32))


def _pingpong_from(velocity, x, sigmas, seed: int, before_step=None):
    """Ping-pong for a sound that starts from another one. It adds new noise after every step, and each time a
    little of the start is lost. So all steps together add as much here as the 8 do that the models are tuned
    for; up to 8 it is the runtime's own. The rest is the noise that was there already."""
    key, steps = mx.random.key(seed), sigmas.shape[0] - 1
    fresh = math.sqrt(min(1.0, TUNED / steps))
    for i in range(steps):
        now, then = float(sigmas[i]), float(sigmas[i + 1])
        if before_step:
            before_step(i)
        v = velocity(x, mx.full((x.shape[0],), now, dtype=x.dtype)).astype(mx.float32)
        clean = x.astype(mx.float32) - now * v
        if then > 0:
            key, sub = mx.random.split(key)
            noise = fresh * mx.random.normal(x.shape, key=sub) + math.sqrt(1 - fresh**2) * (clean + v)
            clean = (1 - then) * clean + then * noise
        x = clean.astype(x.dtype)
        mx.eval(x)
    return x


SAMPLERS = {"euler": _euler, "rk4": _rk4, "dpmpp": _dpmpp}
CALLS = {"rk4": 4}  # model calls per step, where it isn't one


def pick_sampler(job: dict) -> str:
    chosen = job.get("sampler") or "auto"
    if chosen == "auto":
        return "euler" if job["model"] in BASE else "pingpong"
    return chosen


# ── One sound ────────────────────────────────────────────────────────────────


def leaning(job: dict, T: int, seconds: float):
    """What pulls the sound towards its harmony, or None if there is nothing to lean on."""
    plan = job.get("harmony") or {}
    kind, pull, loose = plan.get("kind"), float(plan.get("pull", 0)), min(max(float(plan.get("loose", 0)), 0), 1)
    if pull <= 0:
        return None
    if kind == "sound" and plan.get("sound"):
        source = plan["sound"]
        clip = read(source["path"], source.get("start"), source.get("end"))
        wish = harmony.borrowed(in_sequence([clip], T * FRAME, 0), loose)
    elif kind == "scale" and plan.get("tones"):
        wish = harmony.within(plan["tones"][0], int(plan["root"]), T)
    elif kind == "chords" and any(plan.get("tones") or []):
        tones = plan["tones"]
        wish = harmony.in_turn(tones, seconds * RATE / FRAME / len(tones), T, loose, int(job["seed"]))
    else:
        return None
    pull = min(pull, 1)
    if pick_sampler(job) != "pingpong":
        pull = 1 - (1 - pull) ** harmony.FIRMER
    return harmony.puller(*wish, pull=pull)


def make(job: dict, on_step=lambda i, n: None, on_decode=lambda: None, cancelled=lambda: False) -> tuple[np.ndarray, float]:
    """Stereo float32 samples for one job, and how much they were turned down. See engine.py for its fields."""
    mx.set_default_device(mx.gpu)
    name, steps, seed = job["model"], max(int(job["steps"]), 1), int(job["seed"])
    seconds = float(min(max(job["seconds"], 0.5), rt.MAX_SECONDS[name]))
    room = min(max(float(job.get("room", 0)), 0), 30)
    size = int(round(seconds * RATE))
    T = max(1, math.ceil((seconds + room) * RATE / FRAME))
    precision = job.get("precision", "fp16")
    dtype = DTYPES[precision]
    decoder_name = pick_decoder(job)
    if part := lacking(name, decoder_name):
        raise RuntimeError(f"{part} isn't installed yet. Get it in Models.")
    loras = [
        {"path": x["path"], "strength": float(x.get("strength", 1)), "steps": _step_range(x, steps)}
        for x in job.get("loras") or []
    ] or None

    # What the sound starts from (guide, in latents) and what must stay as it is (kept, outside the spans).
    guide = kept = None
    gain = 1.0  # from the level of the model to the one of `kept`
    spans: list[tuple[int, int]] = []
    sigma = float(job.get("start", 1.0))
    origin, region = job["from"], job.get("region")
    sources = [] if origin == "prompt" else job.get("sources") or []
    if origin != "prompt" and not sources:
        raise ValueError("There is no sound to start from.")
    codec = pick_encoder(decoder_name) if sources or region else ""
    if region:
        kept, gain = read(region["path"]), gain_of(region["path"])
        if kept.shape[1] > rt.MAX_SECONDS[name] * RATE:
            raise ValueError(f"This sound is too long for {TITLES[name]}, which can handle {rt.MAX_SECONDS[name]} seconds.")
        size = min(size, kept.shape[1])
        spans = sorted((int(round(a * RATE)), int(round(b * RATE))) for a, b in region["spans"])
        change = float(region.get("change", 1.0))
        guide, sigma = (encode(kept / np.float32(gain), codec, T, dtype), change) if change < 1 else (None, 1.0)
    elif sources:
        clips = [read(s["path"], s.get("start"), s.get("end")) / np.float32(gain_of(s["path"])) for s in sources]
        if origin == "blend":
            guide = blend(clips, [float(s.get("amount", 0.5)) for s in sources], codec, T).astype(dtype)
            sigma = MELTED * min(max(float(job.get("melt", 0.9)), 0), 1)
        elif job.get("method") == "connect":
            kept, spans = with_gaps(clips, size, int(float(job.get("gap", 2)) * RATE))
            sigma = 1.0
            if not spans:
                raise ValueError("There is nothing to make: the sounds already fill the whole length. Set a longer Length.")
        else:
            guide = encode(in_sequence(clips, T * FRAME, int(float(job.get("crossfade", 0.5)) * RATE)), codec, T, dtype)
            sigma = float(job.get("change", 0.7))
    sigma = max(sigma, rt.MIN_SIGMA)
    lean = leaning(job, T, seconds)
    let_go = min(harmony.LET_GO, sigma / 2)  # what starts close to a source would otherwise never be pulled
    paste = None

    def finish(latents: mx.array) -> tuple[np.ndarray, float]:
        """The latents as audio, with the parts to keep put back."""
        mx.eval(latents)
        on_decode()
        audio = decode(latents.astype(mx.float32), decoder_name, T, bool(job.get("chunks", True)))[:, :size]
        if cancelled():
            raise Cancelled
        if not np.isfinite(audio).all():
            raise RuntimeError("The model returned unusable audio with these settings. Try another seed, or a lower Guidance.")
        if kept is not None:
            audio = splice(kept, audio * np.float32(gain), spans)
        audio, more = fitted(audio)
        return audio, gain * more

    if guide is not None and kept is None and sigma <= rt.MIN_SIGMA:
        # At so little noise the model hands on what it gets, so it is left out, and the prompt with it.
        return finish(lean(guide.astype(mx.float32)) if lean else guide)

    # Text and length.
    prompt, negative = job.get("prompt", ""), (job.get("negative") or "").strip()
    cfg, apg = float(job.get("guidance", 1.0)), float(job.get("apg", 1.0))
    reader = rt.get_t5()
    padding, length = rt.get_conditioner(name)
    if loras:
        weight, count = apply_conditioner_lora(length.W, loras)
        if count:
            length = copy.copy(length)
            length.W = weight

    def understand(text: str) -> mx.array:
        embeds, mask = reader.encode([text], max_len=TOKENS)
        mx.eval(embeds, mask)
        return rt.apply_prompt_padding(embeds.astype(dtype), mask, padding.astype(dtype))

    duration = length(seconds).astype(dtype)
    cross = mx.concatenate([understand(prompt), duration], axis=1)
    whole = duration[:, 0, :]
    against = None
    if cfg != 1.0:
        against = mx.concatenate([understand(negative), duration], axis=1) if negative else mx.zeros_like(cross)
        mx.eval(against)
    mx.eval(cross, whole)

    # Audio, noise and the parts to keep.
    noise = mx.random.normal((1, 256, T), dtype=dtype, key=mx.random.key(seed))
    if guide is not None:
        noise = guide * (1.0 - sigma) + noise * sigma
    context = None
    if kept is not None:
        latents = encode(kept / np.float32(gain), codec, T, dtype)
        keep = np.ones((1, 1, T), dtype=np.float32)
        for a, b in spans:
            keep[:, :, a // FRAME : math.ceil(b / FRAME)] = 0
        if room:
            keep[:, :, size // FRAME :] = 0
        keep = mx.array(keep)
        context = mx.concatenate([keep, latents.astype(mx.float32) * keep], axis=1).transpose(0, 2, 1).astype(dtype)
        paste = (latents, keep)
    mx.eval(noise)

    model = get_dit(name, precision, loras, steps)
    plan = getattr(model, "_lora_plan", None)
    sampler = pick_sampler(job)
    total, done = steps * CALLS.get(sampler, 1), 0
    on_step(0, total)

    def velocity(x, t):
        """The model's prediction, steered by guidance and pulled by the harmony. Without one, same arithmetic as
        run_generation."""
        nonlocal done
        if cancelled():
            raise Cancelled
        if cfg == 1.0:
            v = model(x, t, cross, whole, local_add_cond=context)
        else:
            twice = [mx.concatenate([a, b], axis=0) for a, b in ((x, x), (t, t), (cross, against), (whole, whole))]
            around = None if context is None else mx.concatenate([context, context], axis=0)
            with_v, without_v = mx.split(model(*twice, local_add_cond=around), 2, axis=0)
            s = t.reshape(-1, 1, 1).astype(mx.float32)
            x32 = x.astype(mx.float32)
            with_d = x32 - with_v.astype(mx.float32) * s
            push = with_d - (x32 - without_v.astype(mx.float32) * s)
            if apg > 0.0 and cfg >= 1.0:
                norm = mx.sqrt((with_d * with_d).sum(axis=(-2, -1), keepdims=True))
                unit = with_d / mx.maximum(norm, 1e-8)
                across = push - (push * unit).sum(axis=(-2, -1), keepdims=True) * unit
                push = across if apg >= 1.0 else (apg * across + (1.0 - apg) * push)
            v = ((x32 - (with_d + (cfg - 1.0) * push)) / s).astype(x.dtype)
        if lean and (level := float(t.reshape(-1)[0])) >= let_go:
            x32 = x.astype(mx.float32)
            v = ((x32 - lean(x32 - level * v.astype(mx.float32))) / level).astype(x.dtype)
        mx.eval(v)
        done += 1
        on_step(done, total)
        return v

    follows = guide is not None and sigma < 1
    sigmas = falling(steps, sigma) if follows else rt.build_pingpong_schedule(steps, sigma_max=sigma, use_logsnr_shift=True)
    if sampler == "pingpong" and follows:
        latents = _pingpong_from(velocity, noise, sigmas, seed + 1, plan.sync if plan else None)
    elif sampler == "pingpong":
        latents = rt.sample_flow_pingpong(
            velocity, noise, sigmas, seed=seed + 1, paste_back=paste, before_step=plan.sync if plan else None
        )
    else:

        def at(x, t: float, step: int):
            if plan:
                plan.sync(step)
            return velocity(x, mx.full((1,), t, dtype=dtype))

        latents = SAMPLERS[sampler](at, noise, [float(s) for s in np.array(sigmas)])
    if paste and (follows or sampler != "pingpong"):
        latents = paste[0] * paste[1].astype(dtype) + latents * (1.0 - paste[1].astype(dtype))
    return finish(latents)


def decode(latents: mx.array, name: str, T: int, chunks: bool) -> np.ndarray:
    """Latents to audio, in overlapping chunks when it is long or has an odd number of frames."""
    decoder, in_chunks, (chunk, overlap) = rt.get_decoder(name)
    if T > chunk + 2 * overlap and (chunks or T % 2):
        patches = in_chunks(decoder, latents, chunk, overlap)
    elif T % 2 == 0:
        patches = decoder(latents)
    elif T > 6:
        patches = in_chunks(decoder, latents, 2, 2)
    else:
        even = mx.concatenate([latents, latents[..., -1:]], axis=-1)
        patches = decoder(even)[..., : T * 16]
    mx.eval(patches)
    audio = rt.patched_decode(patches, patch_size=256, channels=2)
    mx.eval(audio)
    return np.array(audio.astype(mx.float32))[0]


def _step_range(lora: dict, steps: int):
    """1-based first and last step a LoRA is active in, as the runtime wants them. None means no limit."""
    first, last = int(lora.get("first") or 1), int(lora.get("last") or 0)
    first = first if first > 1 else None
    last = last if 0 < last < steps else None
    if (first or 1) > (last or steps):
        raise LoraError(f"A LoRA is set to start at step {first}, but it can't be active before step {last or steps} ends.")
    return None if first is None and last is None else (first, last)
