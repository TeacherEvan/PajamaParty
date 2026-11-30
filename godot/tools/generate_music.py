#!/usr/bin/env python3
"""Synthesize seamless ambient beds for Prince Parody (stdlib only).

The three beds match the tone layers in the GDD:
  surface  - deadpan bureaucratic lounge (clock, paper, flat pads)
  archives - muffled paper-cellar drone with distant rustle
  deep     - surreal detuned drone with slow impossible chimes

Each tone's frequency is snapped to an integer number of cycles over the loop
so the raw WAV loops without a seam. ffmpeg applies echo/EQ/normalization and
encodes the result to compact Ogg Vorbis.
"""
from __future__ import annotations

import math
import os
import random
import struct
import wave

SR = 22050
DURATION = 24.0
N = int(SR * DURATION)


def snap(freq: float) -> float:
    return round(freq * DURATION) / DURATION


def env_cycles(t: float, cycles: float, phase: float = 0.0) -> float:
    return 0.5 + 0.5 * math.sin(2 * math.pi * cycles * t / DURATION + phase)


def build(seed: int, voices, drone, noise_level: float, tick_gain: float, tick_period: float):
    rnd = random.Random(seed)
    noise = [rnd.uniform(-1.0, 1.0) for _ in range(SR)]
    buf = [0.0] * N
    for i in range(N):
        t = i / SR
        v = 0.0
        for freq, gain, cycles, phase in voices:
            v += gain * math.sin(2 * math.pi * snap(freq) * t + 2 * math.pi * cycles * t / DURATION + phase)
        for freq, gain in drone:
            v += gain * math.sin(2 * math.pi * snap(freq) * t + 0.35 * math.sin(2 * math.pi * t / DURATION))
        # Smoothed noise texture (one-pole low pass).
        n = noise[i % SR]
        prev = noise[(i - 1) % SR]
        v += noise_level * (0.6 * n + 0.4 * prev)
        # Regular bureaucratic tick with an integer-cycle period.
        phase_in_tick = (t % tick_period) / tick_period
        if phase_in_tick < 0.035:
            v += tick_gain * math.exp(-phase_in_tick * 55.0) * math.sin(2 * math.pi * 900 * t)
        buf[i] = v
    peak = max(abs(x) for x in buf) or 1.0
    frames = bytearray()
    for x in buf:
        frames += struct.pack("<h", int(max(-1.0, min(1.0, x / peak * 0.82)) * 26000))
    return frames


TRACKS = {
    "surface_loop": dict(
        seed=11,
        voices=[
            (146.83, 0.20, 1, 0.0),  # D3
            (174.61, 0.16, 1, 1.1),  # F3
            (220.00, 0.13, 2, 2.0),  # A3
            (293.66, 0.10, 1, 0.6),  # D4
        ],
        drone=[(73.42, 0.10), (110.0, 0.05)],
        noise_level=0.035,
        tick_gain=0.16,
        tick_period=1.0,
    ),
    "archives_loop": dict(
        seed=29,
        voices=[
            (110.0, 0.22, 1, 0.2),
            (130.81, 0.15, 1, 1.4),
            (164.81, 0.09, 2, 0.9),
        ],
        drone=[(55.0, 0.16), (82.41, 0.06)],
        noise_level=0.075,
        tick_gain=0.10,
        tick_period=2.0,
    ),
    "deep_loop": dict(
        seed=47,
        voices=[
            (98.0, 0.18, 1, 0.0),
            (103.83, 0.14, 2, 0.7),  # deliberate beating detune
            (155.56, 0.10, 3, 2.2),
            (311.13, 0.05, 2, 1.5),
        ],
        drone=[(49.0, 0.18), (73.42, 0.07)],
        noise_level=0.055,
        tick_gain=0.06,
        tick_period=3.0,
    ),
}


def main() -> None:
    # Intermediates live outside the Godot project so the 1 MB source WAVs can
    # never be swept into the exported PCK by include_filter="*.wav".
    out = "/tmp/opencode/pp_music"
    os.makedirs(out, exist_ok=True)
    for name, cfg in TRACKS.items():
        frames = build(**cfg)
        path = os.path.join(out, name + ".wav")
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(bytes(frames))
        print("wrote", path, len(frames), "bytes")


if __name__ == "__main__":
    main()
