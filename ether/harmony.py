"""Harmony as a pull: while a sound is being made, its notes are read and moved a little towards the wanted ones.

The autoencoder was trained so that a linear map can read the notes of a sound from its latents (arXiv 2605.18613).
tuner.npz holds such a map, and how the latents usually change when the notes do. Both were learned from 228 sounds
made with Ether, played faster or slower so that every key turned up equally often. They fit all models, which share
one latent space.

At every step the model has a guess of the finished sound. The pull moves that guess, and the model goes on from
there in its own way. Nothing is tuned or put on a grid afterwards: a sound leans on its harmony, and may disagree.
"""

from __future__ import annotations

import math
from pathlib import Path

import mlx.core as mx
import numpy as np
from sa3_gradio import SAMPLE_RATE as RATE
from sa3_gradio import SAMPLES_PER_LATENT as FRAME

HEARD, MISSING = 1.7, 0.25  # what the tuner reads for a tone that is in a chord, and for one that isn't
LET_GO = 0.3  # the noise level at which the pull ends, so that the model finishes the sound by itself
DRIFT, MELT = 0.45, 0.25  # how early or late chords come at full looseness, and how softly, in parts of their length
FIRMER = 3  # how many times the pull counts with samplers that only go part of the way to each guess, unlike Ping-pong
HOME = 0.5  # how much the root of a scale is pulled up, next to how much is pushed down that isn't in it

_tuner = {name: mx.array(values) for name, values in np.load(Path(__file__).with_name("tuner.npz")).items()}

# Each of these says for every frame and each tone, from C to B, how much of it is wanted, how hard to pull it up
# where there is less of it, and how hard to push it down where there is more: three arrays of [T, 12].


def in_turn(slots: list, each: float, T: int, loose: float, seed: int) -> tuple:
    """Chords one after another, each for `each` frames. An empty slot leaves that time free.

    Loosely, they come early or late and melt into each other. When is up to chance, but the same for the same seed."""
    drift = np.random.default_rng(seed).uniform(-DRIFT, DRIFT, len(slots) - 1)
    changes = each * (np.arange(1, len(slots)) + drift * loose)
    late = (np.arange(T)[:, None] + 0.5 - changes) / max(MELT * loose * each, 0.05)
    begun = 1 / (1 + np.exp(-np.clip(late, -30, 30)))
    ones = np.ones((T, 1))
    share = np.hstack([ones, begun]) * np.hstack([1 - begun, ones])
    share = share / share.sum(axis=1, keepdims=True) * [bool(tones) for tones in slots]
    chords = np.array([[HEARD if tone in (tones or ()) else MISSING for tone in range(12)] for tones in slots])
    taken = share.sum(axis=1, keepdims=True)
    return share @ chords / np.maximum(taken, 1e-6), taken, taken


def within(tones: list[int], root: int, T: int) -> tuple:
    """A scale. Whatever isn't in it is pushed away, and its root is pulled up a little; the rest is left alone."""
    wish, up, down = np.full((T, 12), MISSING), np.zeros((T, 12)), np.ones((T, 12))
    wish[:, root], up[:, root], down[:, tones] = HEARD, HOME, 0
    return wish, up, down


def borrowed(audio: np.ndarray, loose: float) -> tuple:
    """The notes of another sound. Loosely, they are smoothed over time, up to about three seconds."""
    found = tones_in(audio)
    if not found.any():
        raise ValueError("The sound to borrow notes from has none.")
    T = len(found)
    width = min(int(3 * 10**loose) | 1, T - 1 + T % 2)  # odd, and no longer than the sound
    window = np.hanning(width + 2)[1:-1]
    found = np.stack([np.convolve(tone, window / window.sum(), "same") for tone in found.T], axis=1)
    clear = np.clip(4 * found.sum(axis=1, keepdims=True) / found.sum(axis=1).mean(), 0, 1)
    return np.log1p(found / found.mean()), clear, clear


def tones_in(audio: np.ndarray) -> np.ndarray:
    """How much of each tone there is in every latent frame. Only peaks of the spectrum count, and by their square
    root, so that noise adds little and the bass doesn't drown the rest."""
    size, T = 16384, math.ceil(audio.shape[1] / FRAME)
    mono = np.pad(audio.mean(axis=0), ((size - FRAME) // 2, size))
    window, hz = np.hanning(size).astype(np.float32), np.fft.rfftfreq(size, 1 / RATE)
    bins = np.where((hz > 65) & (hz < 2100))[0]
    result = np.zeros((T, 12), dtype=np.float32)
    for first in range(0, T, 256):  # a long sound at once would take gigabytes
        rows = np.arange(first, min(first + 256, T))
        spectrum = np.abs(np.fft.rfft(np.stack([mono[i * FRAME : i * FRAME + size] * window for i in rows]), axis=1))
        below, here, above = spectrum[:, bins - 1], spectrum[:, bins], spectrum[:, bins + 1]
        around = np.lib.stride_tricks.sliding_window_view(np.pad(here, ((0, 0), (15, 15)), mode="edge"), 31, axis=1)
        loud = np.where((here > below) & (here >= above), np.maximum(here - 2 * np.median(around, axis=2), 0), 0)
        shift = np.clip(0.5 * (below - above) / np.minimum(below - 2 * here + above, -1e-9), -0.5, 0.5)
        pitch = 69 + 12 * np.log2((bins + shift) * RATE / size / 440)
        nearest = np.rint(pitch)
        loud = np.sqrt(loud) * np.exp(-0.5 * ((pitch - nearest) / 0.2) ** 2)
        np.add.at(result, (np.broadcast_to(rows[:, None], loud.shape), nearest.astype(int) % 12), loud)
    return result


def puller(wish: np.ndarray, up: np.ndarray, down: np.ndarray, pull: float):
    """Moves a guess of the model, [1, 256, T], towards the wish. At 1 it goes all the way there."""
    wish, up, down = (mx.array(np.broadcast_to(x, wish.shape).astype(np.float32)) for x in (wish, up, down))
    read, usual, center, move = (_tuner[name] for name in ("read", "usual", "center", "move"))

    def lean(guess: mx.array) -> mx.array:
        frames = guess[0].T
        lack = wish - ((frames - center) @ read.T + usual)
        lack = mx.where(lack > 0, lack * up, lack * down)
        return (frames + pull * (lack @ move.T)).T[None]

    return lean
