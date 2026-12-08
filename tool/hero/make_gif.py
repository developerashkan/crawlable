"""Turns the PNG frames from render.dart into an optimized GIF.

    python tool/hero/make_gif.py build/hero doc/hero.gif
"""
import sys
from pathlib import Path

from PIL import Image

src, dst = Path(sys.argv[1]), Path(sys.argv[2])
files = sorted(src.glob("f*.png"))
frames = [Image.open(f).convert("RGB") for f in files]
# One shared palette keeps the GIF small and stops colors from flickering.
palette = frames[-1].quantize(colors=128, method=Image.Quantize.MEDIANCUT)
quantized = [f.quantize(palette=palette, dither=Image.Dither.NONE) for f in frames]
# Drop repeated frames, adding their time to the frame before.
out, durations = [], []
for q in quantized:
    if out and q.tobytes() == out[-1].tobytes():
        durations[-1] += 83
    else:
        out.append(q)
        durations.append(83)
durations[-1] += 1500
dst.parent.mkdir(parents=True, exist_ok=True)
out[0].save(dst, save_all=True, append_images=out[1:], duration=durations, loop=0, optimize=True, disposal=1)
print(f"{len(out)} frames, {dst.stat().st_size // 1024} KB -> {dst}")
