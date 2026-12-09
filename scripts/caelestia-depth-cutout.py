#!/usr/bin/env python3
"""
caelestia-depth-cutout.py - Fast foreground subject extractor for Depth-Effect Desktop Clock.
Works on both static wallpapers and live video wallpapers (extracts a frame via ffmpeg).
Uses center-weighted border-distance saliency + edge refinement via Pillow + NumPy,
and caches the transparent RGBA cutout PNG in ~/.cache/caelestia/depth_cutouts/.
"""

import os
import sys
import json
import hashlib
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

CACHE_DIR = Path.home() / ".cache" / "caelestia" / "depth_cutouts"
VIDEO_EXTS = {".mp4", ".webm", ".mkv", ".mov", ".avi", ".gif"}


def extract_frame(src: Path, tmp_img: Path) -> Path:
    if src.suffix.lower() in VIDEO_EXTS:
        try:
            subprocess.run(
                ["ffmpeg", "-y", "-ss", "00:00:01", "-i", str(src), "-vframes", "1", "-q:v", "2", str(tmp_img)],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10, check=True
            )
            if tmp_img.exists():
                return tmp_img
        except Exception:
            pass
    return src


def compute_cutout(wall_path_str: str) -> dict:
    src = Path(wall_path_str).expanduser()
    if not src.exists():
        return {"cutout": "", "subjectTop": 0.34, "subjectCenterX": 0.5}

    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    stat = src.stat()
    key = hashlib.md5(f"{src}:{stat.st_mtime_ns}:{stat.st_size}".encode()).hexdigest()
    out_png = CACHE_DIR / f"{key}.png"
    meta_json = CACHE_DIR / f"{key}.json"

    if out_png.exists() and meta_json.exists():
        try:
            return json.loads(meta_json.read_text())
        except Exception:
            pass

    tmp_frame = CACHE_DIR / f"{key}_frame.jpg"
    img_path = extract_frame(src, tmp_frame)

    try:
        orig = Image.open(img_path).convert("RGBA")
        ow, oh = orig.size

        # Work on a fast 640px-wide proxy for segmentation
        pw = 640
        ph = max(1, int(oh * (pw / ow)))
        small = orig.convert("RGB").resize((pw, ph), Image.Resampling.BILINEAR)
        arr = np.asarray(small, dtype=np.float32)

        # Sample top + left + right borders as background color distribution
        top_strip = arr[:max(4, ph // 14), :, :].reshape(-1, 3)
        left_strip = arr[:, :max(4, pw // 16), :].reshape(-1, 3)
        right_strip = arr[:, -max(4, pw // 16):, :].reshape(-1, 3)
        bg_samples = np.vstack([top_strip, left_strip, right_strip])
        bg_mean = np.median(bg_samples, axis=0)
        bg_std = np.maximum(np.std(bg_samples, axis=0), 12.0)

        # Normalized color distance from background
        dist = np.sqrt(np.sum(((arr - bg_mean) / bg_std) ** 2, axis=2))

        # Edge magnitude boost
        edges = np.asarray(small.convert("L").filter(ImageFilter.FIND_EDGES), dtype=np.float32) / 255.0

        # Spatial prior: main subject typically occupies center-lower / middle region
        yy, xx = np.mgrid[0:ph, 0:pw]
        ny = yy / float(ph)
        nx = xx / float(pw)
        spatial = np.exp(-(((nx - 0.5) / 0.38) ** 2 + ((ny - 0.62) / 0.45) ** 2))

        score = (dist * 0.65 + edges * 2.2) * (0.35 + 0.85 * spatial)
        thresh = np.percentile(score, 68)
        mask_arr = (score > thresh).astype(np.uint8) * 255

        # Smooth & clean mask
        mask_img = Image.fromarray(mask_arr, mode="L")
        mask_img = mask_img.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.MinFilter(5))
        mask_img = mask_img.filter(ImageFilter.GaussianBlur(radius=3))

        # Find bounding top/center of the main subject
        m_np = np.asarray(mask_img) > 120
        ys, xs = np.where(m_np)
        if len(ys) > 50:
            subject_top = float(np.percentile(ys, 4)) / float(ph)
            subject_cx = float(np.median(xs)) / float(pw)
        else:
            subject_top = 0.34
            subject_cx = 0.5

        # Clamp subject_top so the clock sits nicely in the upper-middle behind the subject
        subject_top = max(0.18, min(0.58, subject_top))
        subject_cx = max(0.25, min(0.75, subject_cx))

        full_mask = mask_img.resize((ow, oh), Image.Resampling.BICUBIC)
        orig.putalpha(full_mask)
        orig.save(out_png, "PNG", optimize=True)

        meta = {
            "cutout": str(out_png),
            "subjectTop": round(subject_top, 3),
            "subjectCenterX": round(subject_cx, 3),
        }
        meta_json.write_text(json.dumps(meta))
        return meta
    except Exception:
        return {"cutout": "", "subjectTop": 0.34, "subjectCenterX": 0.5}
    finally:
        tmp_frame.unlink(missing_ok=True)


if __name__ == "__main__":
    path = sys.argv[1] if len(sys.argv) > 1 else ""
    print(json.dumps(compute_cutout(path)))
