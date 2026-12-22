#!/usr/bin/env python3
"""
Jhayi: cuts Zenny's flat artwork into the moving layers used by `ZennyMascotView`.

Reads ZennyIdle and ZennyMedBody from the asset catalog and writes these image sets, all on the
same 768 x 768 canvas so the view can stack them without per-layer offsets:

  ZennyRigHead       head with the sprout, eyes, nose and mouth painted out
  ZennyRigNose       nose
  ZennyRigSprout     sprout
  ZennyRigBody       seated body without a head        (from ZennyIdle)
  ZennyRigTorso      upper part of that body, faded at the belt so it can breathe
  ZennyRigMedBody    hands-on-knees body without a head (from ZennyMedBody)
  ZennyRigMedTorso   upper part of that body

Eyes, eyelids, brows and mouth are drawn in code, so they are not layers.

Usage: pip install numpy opencv-python-headless && python scripts/build_zenny_layers.py
"""

import json
import sys
from pathlib import Path

import cv2
import numpy as np

ASSETS = Path(__file__).resolve().parent.parent / "Jhayi" / "Assets.xcassets"
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ASSETS
SIZE = 768
OUTLINE_BGR = (33, 46, 84)
SS = 4  # supersampling for smooth mask edges


def load(name):
    return cv2.imread(str(ASSETS / f"{name}.imageset" / f"{name}.png"), cv2.IMREAD_UNCHANGED)


def save(name, bgra):
    bgra = bgra.copy()
    bgra[bgra[..., 3] == 0] = 0
    folder = OUT / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(folder / f"{name}.png"), bgra)
    contents = {"images": [{"filename": f"{name}.png", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def head_contour(alpha, rows, chin, center):
    """Smooth closed outer edge of the head: a low-order polar Fourier fit to the visible silhouette and chin."""
    pts = []
    for y in rows:
        xs = np.where(alpha[y] > 128)[0]
        pts += [(xs.min(), y), (xs.max(), y)]
    pts = np.array(pts + chin * 6, float)
    cx, cy = center
    theta = np.arctan2(pts[:, 1] - cy, pts[:, 0] - cx)
    r = np.hypot(pts[:, 0] - cx, pts[:, 1] - cy)

    def basis(t):
        return np.stack([np.ones_like(t)] + [f(k * t) for k in range(1, 6) for f in (np.cos, np.sin)], 1)

    coef = np.linalg.lstsq(basis(theta), r, rcond=None)[0]
    t = np.linspace(-np.pi, np.pi, 720, endpoint=False)
    rr = basis(t) @ coef
    print("contour fit, max error px:", round(float(np.abs(basis(theta) @ coef - r).max()), 1))
    return np.stack([cx + rr * np.cos(t), cy + rr * np.sin(t)], 1)


def polygon_mask(poly):
    big = np.zeros((SIZE * SS, SIZE * SS), np.uint8)
    cv2.fillPoly(big, [np.round((poly + 0.5) * SS).astype(np.int32)], 255)
    return cv2.resize(big, (SIZE, SIZE), interpolation=cv2.INTER_AREA)


def ellipse_mask(cx, cy, rx, ry):
    t = np.linspace(0, 2 * np.pi, 120)
    return polygon_mask(np.stack([cx + rx * np.cos(t), cy + ry * np.sin(t)], 1))


def inset(poly, center, d):
    v = poly - np.array(center)
    n = np.linalg.norm(v, axis=1, keepdims=True)
    return np.array(center) + v * (n - d) / n


def blend(bgr, colour, mask):
    m = mask[..., None].astype(float) / 255
    return (bgr * (1 - m) + np.array(colour) * m).astype(np.uint8)


def headless(src, contour, center, fill_x, shoulder_y, margin=1.5):
    """Body with the head removed, and neck and robe extended up behind the chin so a tilting head never shows a gap."""
    inside = polygon_mask(inset(contour, center, -margin))
    out = src.copy()
    out[..., 3] = np.minimum(out[..., 3], 255 - inside)
    for x in range(*fill_x):
        col = np.where(inside[:, x] > 0)[0]
        chin_y = col.max()
        # Clipped to a shallow dome between the shoulders, so nothing square peeks out beside a tilted head.
        middle, half = (fill_x[0] + fill_x[1]) / 2, (fill_x[1] - fill_x[0]) / 2
        top = int(shoulder_y - 34 * (1 - ((x - middle) / half) ** 2))
        if top < chin_y + 3:
            out[top:chin_y + 3, x] = out[chin_y + 3, x]
            out[top:chin_y + 3, x, 3] = 255
    out[: shoulder_y - 40, :, 3] = 0
    return out


def torso(body, belt_y, feather):
    out = body.copy()
    ramp = np.clip((belt_y - np.arange(SIZE)) / feather, 0, 1)[:, None]
    out[..., 3] = (out[..., 3] * ramp).astype(np.uint8)
    return out


def main():
    idle = load("ZennyIdle")
    center = (384.0, 270.0)
    contour = head_contour(idle[..., 3], range(140, 392, 4), [(306, 421), (384, 426), (462, 421)], center)

    b, g, r = (idle[..., i].astype(int) for i in range(3))
    green = ((g > r + 8) & (g > b + 15) & (idle[..., 3] > 40)).astype(np.uint8)
    green[135:] = 0
    green = cv2.morphologyEx(green, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    sprout_mask = cv2.dilate(green, np.ones((3, 3), np.uint8))
    sprout = idle.copy()
    sprout[..., 3] = np.minimum(idle[..., 3], cv2.GaussianBlur(sprout_mask * 255, (3, 3), 0))
    save("ZennyRigSprout", sprout)

    nose_mask = ellipse_mask(384, 289, 30, 20)
    nose = idle.copy()
    nose[..., 3] = nose_mask
    save("ZennyRigNose", nose)

    head = idle[..., :3].copy()
    holes = cv2.dilate(sprout_mask, np.ones((7, 7), np.uint8)) * 255
    holes[idle[..., 3] < 250] = 255
    head = cv2.inpaint(head, holes, 5, cv2.INPAINT_TELEA)
    face = np.zeros((SIZE, SIZE), np.uint8)
    for m in (ellipse_mask(299, 264, 30, 31), ellipse_mask(468, 264, 30, 31), ellipse_mask(384, 291, 34, 24)):
        face = np.maximum(face, m)
    cv2.ellipse(face, (384, 312), (52, 24), 0, 0, 360, 255, -1)
    head = cv2.inpaint(head, (face > 0).astype(np.uint8), 7, cv2.INPAINT_TELEA)
    ring = cv2.subtract(polygon_mask(contour), polygon_mask(inset(contour, center, 7)))
    head = blend(head, OUTLINE_BGR, ring)
    save("ZennyRigHead", np.dstack([head, polygon_mask(contour)]))

    body = headless(idle, contour, center, (254, 515), 408)
    save("ZennyRigBody", body)
    save("ZennyRigTorso", torso(body, 590, 40))

    med = load("ZennyMedBody")
    med_center = (383.0, 230.0)
    med_contour = head_contour(med[..., 3], range(140, 328, 4), [(322, 351), (383, 357), (444, 351)], med_center)
    med_body = headless(med, med_contour, med_center, (284, 484), 346, margin=4)
    save("ZennyRigMedBody", med_body)
    save("ZennyRigMedTorso", torso(med_body, 484, 30))


if __name__ == "__main__":
    main()
