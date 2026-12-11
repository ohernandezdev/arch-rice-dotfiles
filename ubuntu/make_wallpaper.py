"""Procedural 'Bastos' wallpaper: near-black #0E1114, orange #FF6B2C topographic
contours that glow from the lower right, soft grain. Lossless PNG master."""
import sys, numpy as np
from PIL import Image, ImageFilter

W, H = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 3 else (3440, 1440)
out = sys.argv[1]
rng = np.random.default_rng(42)

# smooth height field: blurred noise at a few octaves
def octave(scale, amp):
    # float all the way: 8-bit intermediates make the isolines stair-step
    gh, gw = max(4, H // scale + 3), max(4, W // scale + 3)
    small = rng.standard_normal((gh, gw)).astype(np.float32)
    im = Image.fromarray(small, mode="F").resize((W + 2 * scale, H + 2 * scale), Image.BICUBIC)
    a = np.asarray(im, np.float32)
    # separable gaussian via FFT to remove bicubic ridges
    sig = scale / 2.5
    ky = np.fft.fftfreq(a.shape[0])[:, None]; kx = np.fft.fftfreq(a.shape[1])[None, :]
    a = np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (np.pi * sig) ** 2 * (kx ** 2 + ky ** 2))))
    a = a[scale:scale + H, scale:scale + W]
    a = (a - a.mean()) / (a.std() + 1e-6)
    return a * amp * 0.25
field = octave(480, 1.0) + octave(200, 0.45) + octave(90, 0.12)
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
nx, ny = xx / W, yy / H
field += 0.9 * nx + 0.5 * ny  # drift so the lines flow diagonally

# contour lines: distance to nearest isoline, anti-aliased
levels = 26
f = field * levels
frac = np.abs(f - np.round(f))
grad = np.hypot(*np.gradient(f)) + 1e-6
dist_px = frac / grad
line = np.clip(1.2 - dist_px, 0, 1)  # ~1.2 px lines
major = (np.round(f).astype(int) % 5 == 0)
line_alpha = line * np.where(major, 1.0, 0.45)

# glow: radial from lower-right, plus a faint counter-glow top-left
d1 = np.hypot((nx - 0.86) * (W / H), ny - 0.92)
d2 = np.hypot((nx - 0.08) * (W / H), ny - 0.05)
glow = np.exp(-(d1 / 0.85) ** 2) * 1.0 + np.exp(-(d2 / 0.6) ** 2) * 0.18
glow = np.clip(glow, 0, 1)

bg = np.array([0x0E, 0x11, 0x14], np.float32)
import os
ACC = os.environ.get("ACCENT", "FF6B2C"); EMB = os.environ.get("EMBER", "3A180C")
orange = np.array([int(ACC[i:i+2], 16) for i in (0, 2, 4)], np.float32)
ember = np.array([int(EMB[i:i+2], 16) for i in (0, 2, 4)], np.float32)

img = bg[None, None, :] * np.ones((H, W, 1), np.float32)
img = img + (ember - bg)[None, None, :] * (glow[..., None] ** 1.6) * 0.55
la = (line_alpha * (0.06 + 0.75 * glow ** 1.2))[..., None]
img = img * (1 - la) + orange[None, None, :] * la
# vignette
vig = 1 - 0.35 * np.clip(np.hypot(nx - 0.5, ny - 0.5) / 0.75, 0, 1) ** 2
img *= vig[..., None]
img += rng.normal(0, 1.4, (H, W, 1)).astype(np.float32)  # grain, kills banding
Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(out, optimize=True)
print(out, W, H)
