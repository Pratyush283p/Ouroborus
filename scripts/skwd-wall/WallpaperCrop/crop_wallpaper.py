#!/usr/bin/env python3
"""Render a high-quality cropped/framed wallpaper from a full-resolution image."""
import sys
from pathlib import Path
from PIL import Image


def main() -> int:
    if len(sys.argv) < 7:
        return 1
    src_path = Path(sys.argv[1])
    out_w = max(640, int(float(sys.argv[2])))
    out_h = max(360, int(float(sys.argv[3])))
    pan_x = float(sys.argv[4])  # normalized -0.5..0.5
    pan_y = float(sys.argv[5])  # normalized -0.5..0.5
    zoom = max(1.0, min(3.0, float(sys.argv[6])))

    if not src_path.exists():
        return 1

    out_dir = Path.home() / ".cache" / "caelestia" / "cropped_wallpapers"
    out_dir.mkdir(parents=True, exist_ok=True)
    is_video = src_path.suffix.lower() in {".mp4", ".webm", ".mkv", ".mov", ".avi"}
    out_path = out_dir / f"{src_path.stem}_crop{src_path.suffix if is_video else '.jpg'}"

    import json
    import subprocess

    if is_video:
        probe = subprocess.check_output(
            ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height", "-of", "csv=p=0", str(src_path)],
            timeout=10
        ).decode().strip().split(",")
        iw, ih = int(probe[0]), int(probe[1])
        target_ratio = out_w / float(out_h)
        src_ratio = iw / float(ih)
        if src_ratio > target_ratio:
            crop_h = ih / zoom
            crop_w = crop_h * target_ratio
        else:
            crop_w = iw / zoom
            crop_h = crop_w / target_ratio
        crop_w = min(float(iw), crop_w)
        crop_h = min(float(ih), crop_h)
        max_dx = max(0.0, (iw - crop_w) * 0.5)
        max_dy = max(0.0, (ih - crop_h) * 0.5)
        cx = iw * 0.5 - pan_x * max_dx * 2.0
        cy = ih * 0.5 - pan_y * max_dy * 2.0
        left = int(round(max(0.0, min(iw - crop_w, cx - crop_w * 0.5))))
        top = int(round(max(0.0, min(ih - crop_h, cy - crop_h * 0.5))))
        cw, ch = int(round(crop_w)) & ~1, int(round(crop_h)) & ~1
        subprocess.run(
            ["ffmpeg", "-y", "-i", str(src_path), "-vf", f"crop={cw}:{ch}:{left}:{top},scale={out_w}:{out_h}", "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-an", str(out_path)],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=120
        )
        frame_tmp = out_dir / f"{src_path.stem}_thumb_tmp.jpg"
        subprocess.run(["ffmpeg", "-y", "-ss", "00:00:01", "-i", str(out_path), "-vframes", "1", str(frame_tmp)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
        with Image.open(frame_tmp) as fim:
            resized = fim.convert("RGB").resize((out_w, out_h), Image.Resampling.LANCZOS)
        frame_tmp.unlink(missing_ok=True)
    else:
        with Image.open(src_path) as im:
            im = im.convert("RGB")
            iw, ih = im.size
            target_ratio = out_w / float(out_h)
            src_ratio = iw / float(ih)

            if src_ratio > target_ratio:
                crop_h = ih / zoom
                crop_w = crop_h * target_ratio
            else:
                crop_w = iw / zoom
                crop_h = crop_w / target_ratio

            crop_w = min(float(iw), crop_w)
            crop_h = min(float(ih), crop_h)

            max_dx = max(0.0, (iw - crop_w) * 0.5)
            max_dy = max(0.0, (ih - crop_h) * 0.5)

            cx = iw * 0.5 - pan_x * max_dx * 2.0
            cy = ih * 0.5 - pan_y * max_dy * 2.0

            left = max(0.0, min(iw - crop_w, cx - crop_w * 0.5))
            top = max(0.0, min(ih - crop_h, cy - crop_h * 0.5))
            right = left + crop_w
            bottom = top + crop_h

            cropped = im.crop((int(round(left)), int(round(top)), int(round(right)), int(round(bottom))))
            resized = cropped.resize((out_w, out_h), Image.Resampling.LANCZOS)
            resized.save(out_path, "JPEG", quality=95)

        # Generate drawing-v1 depth/outline manifest for cropped static wallpaper so widget depth works
        try:
            import hashlib
            pack_json = Path.home() / ".local" / "share" / "skwd-deck" / "models" / "drawing" / "pack.json"
            draw_bin = Path.home() / ".local" / "bin" / "skwd-wall-draw"
            if pack_json.exists() and draw_bin.exists():
                resolved = out_path.resolve()
                path_hash = hashlib.sha256(str(resolved).encode()).hexdigest()
                src_hash = hashlib.sha256(resolved.read_bytes()).hexdigest()
                draw_root = Path.home() / ".cache" / "skwd-wall-v2" / "drawing-v1"
                prep_dir = draw_root / "prepared" / path_hash
                prep_dir.mkdir(parents=True, exist_ok=True)
                res = subprocess.run(
                    [str(draw_bin), "--pack", str(pack_json), "--input", str(resolved), "--output", str(prep_dir), "--source-sha256", src_hash, "--device", "cpu"],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30
                )
                if res.returncode == 0:
                    proc_file = draw_root / "processing.json"
                    pack_hash = "18b1f45f7a734d5e341c7b22ce2dea3637db7d0ff76c7efc1a1ce96a93d70795"
                    if proc_file.exists():
                        pack_hash = json.loads(proc_file.read_text()).get("pack", pack_hash)
                    idx_dir = draw_root / "index"
                    idx_dir.mkdir(parents=True, exist_ok=True)
                    (idx_dir / f"{path_hash}.json").write_text(json.dumps({
                        "artifact": path_hash,
                        "pack": pack_hash,
                        "recipe": "natural-ink-v3",
                    }))
        except Exception:
            pass

    # Update skwd-wall-v2 preview thumbnails & clear BC1/BC7 blocks so selector shows crisp cropped framing
    try:
        raw = subprocess.check_output(["/home/pratyush283p/.local/bin/skwd-helm", "list", "--json"], timeout=5)
        for w in json.loads(raw).get("wallpapers", []):
            if w.get("path") == str(src_path):
                for tkey in ("thumb", "thumb_sm"):
                    tp = w.get(tkey)
                    if tp:
                        tp_path = Path(tp)
                        resized.resize((640, 360), Image.Resampling.LANCZOS).save(tp_path, "WEBP", quality=95)
                        if tkey == "thumb":
                            tall_path = tp_path.with_name(f"{tp_path.stem}.tall.webp")
                            if tall_path.exists():
                                resized.resize((640, 360), Image.Resampling.LANCZOS).save(tall_path, "WEBP", quality=95)
                            blocks_dir = Path.home() / ".cache" / "skwd-wall-v2" / "blocks"
                            stem = f"vid--{tp_path.stem}" if is_video else tp_path.stem
                            for ext in (".bc1", ".bc7"):
                                (blocks_dir / f"{stem}{ext}").unlink(missing_ok=True)
                subprocess.run(["pkill", "-x", "skwd-wall-v2"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                break
    except Exception:
        pass

    print(str(out_path))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
