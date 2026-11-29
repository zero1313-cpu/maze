#!/usr/bin/env python3
"""Deterministic procedural asset generator for Marble Maze 3D.

Generates seamless-ish wood grain textures, a matching normal map, a steel
roughness map and all WAV sound/music assets. No third-party dependencies.

Run: python3 tools/generate_assets.py
"""
from __future__ import annotations

import math
import os
import struct
import wave
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "assets", "textures")
SND = os.path.join(ROOT, "assets", "sounds")
MUS = os.path.join(ROOT, "assets", "music")
for d in (TEX, SND, MUS):
    os.makedirs(d, exist_ok=True)


def write_png(path: str, width: int, height: int, rgba: bytearray) -> None:
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # filter type: none
        raw.extend(rgba[y * stride:(y + 1) * stride])

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def hash2(x: int, y: int) -> float:
    n = (x * 374761393 + y * 668265263) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def smooth_noise(x: float, y: float, scale: float) -> float:
    fx, fy = x / scale, y / scale
    x0, y0 = math.floor(fx), math.floor(fy)
    tx, ty = fx - x0, fy - y0
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    a = hash2(x0, y0)
    b = hash2(x0 + 1, y0)
    c = hash2(x0, y0 + 1)
    d = hash2(x0 + 1, y0 + 1)
    return (a * (1 - tx) * (1 - ty) + b * tx * (1 - ty)
            + c * (1 - tx) * ty + d * tx * ty)


def wood_height(x: int, y: int, size: int) -> float:
    # Long grain running along X with slow waves and fine pores.
    warp = smooth_noise(x, y, 94.0) * 2.0 - 1.0
    waves = math.sin((y * 0.115) + warp * 3.2 + math.sin(x * 0.017) * 1.1)
    fine = math.sin(y * 0.63 + warp * 5.0) * 0.13
    rings = math.sin(y * 0.031 + warp * 1.6) * 0.18
    pores = (hash2(x, y) - 0.5) * 0.09
    return 0.5 + waves * 0.20 + fine + rings + pores


def make_wood(name: str, base: tuple[int, int, int], grain: float, size: int = 512) -> None:
    img = bytearray(size * size * 4)
    height = bytearray(size * size)
    for y in range(size):
        for x in range(size):
            h = wood_height(x, y, size)
            idx = (y * size + x)
            height[idx] = max(0, min(255, int(h * 255)))
            shade = 1.0 + (h - 0.5) * grain
            r = min(255, max(0, int(base[0] * shade)))
            g = min(255, max(0, int(base[1] * shade)))
            b = min(255, max(0, int(base[2] * shade)))
            img[idx * 4:idx * 4 + 4] = bytes((r, g, b, 255))
    write_png(os.path.join(TEX, name), size, size, img)
    return height


def make_normal(height: bytearray, name: str, size: int = 512, strength: float = 2.2) -> None:
    img = bytearray(size * size * 4)
    for y in range(size):
        for x in range(size):
            l = height[y * size + (x - 1) % size]
            r = height[y * size + (x + 1) % size]
            u = height[((y - 1) % size) * size + x]
            d = height[((y + 1) % size) * size + x]
            nx = -(r - l) / 255.0 * strength
            ny = -(d - u) / 255.0 * strength
            nz = 1.0
            inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            idx = (y * size + x) * 4
            img[idx] = int((nx * inv * 0.5 + 0.5) * 255)
            img[idx + 1] = int((ny * inv * 0.5 + 0.5) * 255)
            img[idx + 2] = int((nz * inv * 0.5 + 0.5) * 255)
            img[idx + 3] = 255
    write_png(os.path.join(TEX, name), size, size, img)


def make_steel_roughness(name: str, size: int = 256) -> None:
    img = bytearray(size * size * 4)
    for y in range(size):
        for x in range(size):
            n = smooth_noise(x, y, 21.0)
            brushed = math.sin(y * 1.7 + n * 2.0) * 0.06
            v = int(max(0, min(255, (0.24 + brushed + (n - 0.5) * 0.12) * 255)))
            idx = (y * size + x) * 4
            img[idx:idx + 4] = bytes((v, v, v, 255))
    write_png(os.path.join(TEX, name), size, size, img)


def write_wav(path: str, samples, rate: int = 22050) -> None:
    data = bytearray()
    for s in samples:
        v = int(max(-1.0, min(1.0, s)) * 32767)
        data.extend(struct.pack("<h", v))
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(rate)
        f.writeframes(bytes(data))


def tone(freq: float, i: int, rate: int) -> float:
    return math.sin(2.0 * math.pi * freq * i / rate)


def noise(i: int) -> float:
    return hash2(i, 7919) * 2.0 - 1.0


def fade(samples, n: int = 220) -> None:
    ln = len(samples)
    for i in range(min(n, ln // 2)):
        f = i / n
        samples[i] *= f
        samples[ln - 1 - i] *= f


def main() -> None:
    h = make_wood("wood_walnut.png", (92, 58, 32), 0.85)
    make_normal(h, "wood_walnut_normal.png")
    make_wood("wood_cherry.png", (139, 82, 45), 0.68)
    make_wood("wood_dark.png", (54, 33, 20), 0.92)
    make_steel_roughness("steel_roughness.png")

    rate = 22050
    # UI click.
    s = [tone(1180, i, rate) * math.exp(-i / (rate * 0.012)) * 0.5
         + noise(i) * math.exp(-i / (rate * 0.006)) * 0.12
         for i in range(int(rate * 0.07))]
    write_wav(os.path.join(SND, "click.wav"), s, rate)

    # Wooden wall impact.
    n = int(rate * 0.16)
    s = [(noise(i) * 0.55 * math.exp(-i / (rate * 0.022))
          + tone(148, i, rate) * math.exp(-i / (rate * 0.06)) * 0.45
          + tone(231, i, rate) * math.exp(-i / (rate * 0.04)) * 0.18)
         for i in range(n)]
    fade(s, 100)
    write_wav(os.path.join(SND, "collide.wav"), s, rate)

    # Seamless rolling rumble (period chosen so base partials close the loop).
    n = rate * 2
    s = []
    for i in range(n):
        t = i / rate
        body = (math.sin(2 * math.pi * 53 * t) * 0.24
                + math.sin(2 * math.pi * 79 * t + 0.7) * 0.16
                + math.sin(2 * math.pi * 127 * t + 1.3) * 0.10)
        grit = smooth_noise(i, 0, 9.0) * 0.22 - 0.11
        s.append(body + grit * (0.6 + 0.4 * math.sin(2 * math.pi * 3 * t)))
    fade(s, 160)
    write_wav(os.path.join(SND, "roll.wav"), s, rate)

    # Falling whistle.
    n = int(rate * 0.5)
    s = []
    phase = 0.0
    for i in range(n):
        f = 520.0 - 400.0 * (i / n)
        phase += 2 * math.pi * f / rate
        s.append(math.sin(phase) * math.exp(-i / (rate * 0.28)) * 0.42
                 + noise(i) * 0.05 * (1 - i / n))
    write_wav(os.path.join(SND, "fall.wav"), s, rate)

    # Target success arpeggio.
    n = int(rate * 1.4)
    notes = [(0.0, 523.25), (0.11, 659.25), (0.22, 783.99), (0.34, 1046.5)]
    s = []
    for i in range(n):
        t = i / rate
        v = 0.0
        for start, freq in notes:
            dt = t - start
            if dt > 0:
                v += (math.sin(2 * math.pi * freq * dt)
                      + 0.28 * math.sin(2 * math.pi * freq * 2 * dt)) * math.exp(-dt * 4.2)
        s.append(v * 0.18)
    write_wav(os.path.join(SND, "success.wav"), s, rate)

    # Penalty buzz.
    n = int(rate * 0.4)
    s = [(math.sin(2 * math.pi * 92 * i / rate) * 0.5
          + math.sin(2 * math.pi * 184 * i / rate) * 0.22
          + noise(i) * 0.1) * math.exp(-i / (rate * 0.18)) for i in range(n)]
    write_wav(os.path.join(SND, "penalty.wav"), s, rate)

    # Ambient music: 8 second loop, chord pads plus slow arpeggio.
    n = rate * 8
    chords = [(0, [130.81, 164.81, 196.00]),
              (2, [146.83, 174.61, 220.00]),
              (4, [110.00, 164.81, 220.00]),
              (6, [123.47, 155.56, 196.00])]
    arp = [261.63, 329.63, 392.00, 329.63, 293.66, 349.23, 440.00, 349.23]
    s = []
    for i in range(n):
        t = i / rate
        v = 0.0
        for start, freqs in chords:
            dt = t - start
            if 0 <= dt < 2:
                env = min(1.0, dt * 4.0) * min(1.0, (2 - dt) * 4.0)
                for f in freqs:
                    v += math.sin(2 * math.pi * f * t) * 0.055 * env
        step = int(t * 2) % len(arp)
        frac = (t * 2) % 1.0
        v += math.sin(2 * math.pi * arp[step] * t) * math.exp(-frac * 4.0) * 0.045
        s.append(v)
    fade(s, 400)
    write_wav(os.path.join(MUS, "ambient_loop.wav"), s, rate)

    print("Generated assets in", ROOT)


if __name__ == "__main__":
    main()
