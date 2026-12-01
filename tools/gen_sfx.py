#!/usr/bin/env python3
"""Generates lightweight procedural WAV SFX into assets/audio/:
  - engine_loop.wav: smooth low-RPM 4-cylinder engine thrum (loopable)
  - footstep.wav: crisp stone footstep tap
  - chime.wav: warm Himalayan arrival bell chime
"""
import math
import os
import struct
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "audio")


def write_wav(path, samples, sr=22050):
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        frames = bytearray()
        for s in samples:
            v = max(-32767, min(32767, int(s * 32767)))
            frames += struct.pack("<h", v)
        wf.writeframes(frames)


def gen_engine_loop(sr=22050, dur=1.0):
    n = int(sr * dur)
    out = []
    # Base 55 Hz + harmonics so pitch_scale 0.8..2.2 sounds like an engine
    for i in range(n):
        t = i / sr
        s = (
            0.45 * math.sin(2.0 * math.pi * 55.0 * t)
            + 0.28 * math.sin(2.0 * math.pi * 110.0 * t)
            + 0.14 * math.sin(2.0 * math.pi * 165.0 * t)
            + 0.08 * math.sin(2.0 * math.pi * 220.0 * t)
        )
        out.append(s * 0.35)
    return out


def gen_footstep(sr=22050, dur=0.11):
    n = int(sr * dur)
    out = []
    seed = 42
    for i in range(n):
        t = i / sr
        seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF
        noise = (seed / 0xFFFFFFFF) * 2.0 - 1.0
        env = math.exp(-t * 36.0)
        thump = math.sin(2.0 * math.pi * 130.0 * t) * math.exp(-t * 45.0)
        out.append((noise * 0.25 + thump * 0.65) * env * 0.5)
    return out


def gen_chime(sr=22050, dur=1.2):
    n = int(sr * dur)
    out = []
    for i in range(n):
        t = i / sr
        env = math.exp(-t * 3.2)
        s = (
            0.55 * math.sin(2.0 * math.pi * 528.0 * t)
            + 0.25 * math.sin(2.0 * math.pi * 1056.0 * t)
            + 0.12 * math.sin(2.0 * math.pi * 1584.0 * t)
        )
        out.append(s * env * 0.45)
    return out


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    write_wav(os.path.join(OUT_DIR, "engine_loop.wav"), gen_engine_loop())
    write_wav(os.path.join(OUT_DIR, "footstep.wav"), gen_footstep())
    write_wav(os.path.join(OUT_DIR, "chime.wav"), gen_chime())
    print("Generated engine_loop.wav, footstep.wav, chime.wav in assets/audio/")


if __name__ == "__main__":
    main()
