#!/usr/bin/env python3
"""
caelestia-depth-cutout.py - Crisp ONNX (U2-NetP) foreground subject cutout & palette/depth
metadata generator for Depth-Effect Clock + Living Wallpaper Animation.
Generates once per wallpaper (static image or live video frame) and caches in ~/.cache/caelestia/depth_cutouts/.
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
U2NETP_MODEL = Path.home() / ".cache" / "caelestia" / "models" / "u2netp.onnx"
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


def onnx_saliency_mask(rgb_img: Image.Image) -> np.ndarray | None:
    """Run U2-NetP ONNX segmentation if onnxruntime + u2netp.onnx are available."""
    if not U2NETP_MODEL.exists():
        return None
    try:
        import onnxruntime as ort
    except ImportError:
        return None

    inp = rgb_img.resize((320, 320), Image.Resampling.BILINEAR)
    arr = np.asarray(inp, dtype=np.float32) / 255.0
    mean = np.array([0.485, 0.456, 0.406], dtype=np.float32)
    std = np.array([0.229, 0.224, 0.225], dtype=np.float32)
    arr = (arr - mean) / std
    arr = np.transpose(arr, (2, 0, 1))[None, ...]  # 1x3x320x320

    sess = ort.InferenceSession(str(U2NETP_MODEL), providers=["CPUExecutionProvider"])
    in_name = sess.get_inputs()[0].name
    pred = sess.run(None, {in_name: arr})[0][0, 0]
    p_min, p_max = float(pred.min()), float(pred.max())
    if p_max - p_min > 1e-6:
        pred = (pred - p_min) / (p_max - p_min)
    else:
        pred = np.zeros_like(pred)
    # Sharpen soft probabilities into a crisp cutout alpha while keeping smooth edges
    pred = np.clip((pred - 0.35) / 0.35, 0.0, 1.0)
    return (pred * 255.0).astype(np.uint8)


def fallback_saliency_mask(rgb_img: Image.Image) -> np.ndarray:
    pw = 480
    ow, oh = rgb_img.size
    ph = max(1, int(oh * (pw / ow)))
    small = rgb_img.resize((pw, ph), Image.Resampling.BILINEAR)
    arr = np.asarray(small, dtype=np.float32)
    top = arr[:max(4, ph // 14), :, :].reshape(-1, 3)
    left = arr[:, :max(4, pw // 16), :].reshape(-1, 3)
    right = arr[:, -max(4, pw // 16):, :].reshape(-1, 3)
    bg = np.vstack([top, left, right])
    bg_mean = np.median(bg, axis=0)
    bg_std = np.maximum(np.std(bg, axis=0), 12.0)
    dist = np.sqrt(np.sum(((arr - bg_mean) / bg_std) ** 2, axis=2))
    edges = np.asarray(small.convert("L").filter(ImageFilter.FIND_EDGES), dtype=np.float32) / 255.0
    yy, xx = np.mgrid[0:ph, 0:pw]
    spatial = np.exp(-(((xx / float(pw) - 0.5) / 0.4) ** 2 + ((yy / float(ph) - 0.62) / 0.45) ** 2))
    score = (dist * 0.65 + edges * 2.2) * (0.35 + 0.85 * spatial)
    thresh = np.percentile(score, 68)
    return ((score > thresh).astype(np.uint8) * 255)


def extract_accent_hex(rgb_img: Image.Image) -> str:
    tiny = rgb_img.resize((64, 64), Image.Resampling.BILINEAR)
    arr = np.asarray(tiny, dtype=np.float32).reshape(-1, 3)
    # Pick bright/saturated pixels for particle glow
    sat = arr.max(axis=1) - arr.min(axis=1)
    bright = arr.mean(axis=1)
    score = sat * 1.5 + bright * 0.3
    top_idx = np.argsort(score)[-20:]
    rgb = np.median(arr[top_idx], axis=0).astype(int)
    r, g, b = [max(80, min(255, int(c))) for c in rgb]
    return f"#{r:02x}{g:02x}{b:02x}"


def compute_cutout(wall_path_str: str) -> dict:
    src = Path(wall_path_str).expanduser()
    if not src.exists():
        return {"cutout": "", "subjectTop": 0.30, "subjectCenterX": 0.5, "accentColor": "#88d4ff"}

    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    stat = src.stat()
    key = hashlib.md5(f"v3:{src}:{stat.st_mtime_ns}:{stat.st_size}".encode()).hexdigest()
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
        rgb = orig.convert("RGB")
        ow, oh = orig.size

        raw_mask = onnx_saliency_mask(rgb)
        if raw_mask is None:
            raw_mask = fallback_saliency_mask(rgb)

        # Upscale mask smoothly to full wallpaper resolution before edge feathering
        mask_full_l = Image.fromarray(raw_mask, mode="L").resize((ow, oh), Image.Resampling.LANCZOS)
        mask_full_l = mask_full_l.filter(ImageFilter.GaussianBlur(radius=1.4))
        m_arr = np.asarray(mask_full_l, dtype=np.float32) / 255.0
        m_arr = np.clip((m_arr - 0.36) / 0.32, 0.0, 1.0)
        full_mask = Image.fromarray((m_arr * 255.0).astype(np.uint8), mode="L")

        m_np = m_arr > 0.5
        ys, xs = np.where(m_np)
        mh, mw = m_np.shape
        if len(ys) > 40:
            subject_top = float(np.percentile(ys, 4)) / float(mh)
            subject_cx = float(np.median(xs)) / float(mw)
        else:
            subject_top = 0.30
            subject_cx = 0.5

        subject_top = max(0.16, min(0.60, subject_top))
        subject_cx = max(0.25, min(0.75, subject_cx))

        orig.putalpha(full_mask)
        orig.save(out_png, "PNG", optimize=True)

        meta = {
            "cutout": str(out_png),
            "subjectTop": round(subject_top, 3),
            "subjectCenterX": round(subject_cx, 3),
            "accentColor": extract_accent_hex(rgb),
        }
        meta_json.write_text(json.dumps(meta))
        return meta
    except Exception:
        return {"cutout": "", "subjectTop": 0.30, "subjectCenterX": 0.5, "accentColor": "#88d4ff"}
    finally:
        tmp_frame.unlink(missing_ok=True)


if __name__ == "__main__":
    path = sys.argv[1] if len(sys.argv) > 1 else ""
    print(json.dumps(compute_cutout(path)))
