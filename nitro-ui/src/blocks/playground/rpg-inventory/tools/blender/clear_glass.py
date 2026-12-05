"""Clear the dark film out of the rendered glass so the live liquid underneath stays vivid.

Cycles' transparent glass keeps a little alpha where the glass reflects the black studio;
over a dark card that reads as smoked glass and dims the liquid drawn beneath it. This
fades alpha out of dark pixels while keeping rims, highlights, the cork and the twine.

  python3 tools/blender/clear_glass.py <in.png> <out.png>
"""

import sys

import numpy as np
from PIL import Image


def interior(mask_path, shape):
    """1 deep inside the cavity, 0 near and outside its walls."""
    from PIL import ImageFilter

    m = Image.open(mask_path).convert("RGBA").getchannel("A")
    small = m.resize((shape[1] // 4, shape[0] // 4), Image.BILINEAR)
    small = small.point(lambda v: 255 if v > 128 else 0).filter(ImageFilter.MinFilter(9))
    small = small.filter(ImageFilter.GaussianBlur(3))
    return np.asarray(small.resize((shape[1], shape[0]), Image.BILINEAR)).astype(np.float32) / 255.0


def clear(src, dst, mask_path=None):
    im = np.asarray(Image.open(src).convert("RGBA")).astype(np.float32) / 255.0
    rgb, alpha = im[..., :3], im[..., 3]
    # Straight-alpha PNG: brightness of the light the glass actually carries.
    lum = rgb.max(axis=2)
    keep = np.clip((lum - 0.05) / 0.32, 0.0, 1.0) ** 0.85
    # A faint pale film keeps the empty glass reading as glass.
    film = (alpha > 0.12) * (1.0 - keep) * 0.08
    lit = alpha * keep
    total = lit + film
    tint = np.array([0.8, 0.9, 1.0], dtype=np.float32)
    out = im.copy()
    safe = np.maximum(total, 1e-4)[..., None]
    out[..., :3] = (rgb * lit[..., None] + tint * film[..., None]) / safe
    out[..., 3] = total
    if mask_path:
        # Keep the thick rims, the lip and the specular streaks; clear the lavender film
        # off the middle of the body so the liquid behind it stays saturated.
        inside = interior(mask_path, total.shape)
        highlight = np.clip((lum - 0.72) / 0.2, 0.0, 1.0)
        out[..., 3] = total * (1.0 - inside * (1.0 - highlight) * 0.8)
    Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA").save(dst)


if __name__ == "__main__":
    clear(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
