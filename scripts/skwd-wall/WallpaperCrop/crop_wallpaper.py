#!/usr/bin/env python3
"""Render a high-quality cropped/framed wallpaper from a full-resolution image."""
import json
import struct
import subprocess
import sys
from io import BytesIO
from pathlib import Path
from tempfile import NamedTemporaryFile

from PIL import Image, ImageOps


def write_preview(path, *, image=None, data=None):
    # Replace the cache entry in one step so a running picker can't read a partial file.
    path.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        temp = Path(stream.name)
        try:
            if image is not None:
                image.save(stream, "WEBP", quality=95)
            else:
                stream.write(data)
            stream.close()
            temp.replace(path)
        finally:
            temp.unlink(missing_ok=True)


def block_paths(thumb):
    stem = str(thumb).removesuffix(".webp")
    for directory, prefix in (("thumbs", ""), ("video-thumbs", "vid--"), ("we-thumbs", "we--")):
        marker = f"/{directory}/"
        if marker in stem:
            root, name = stem.split(marker, 1)
            return Path(root) / "blocks" / (prefix + name)
    return None


def compress_preview(preview):
    import ispc_texcomp as encoder

    def surface(image):
        return encoder.RGBASurface(image.tobytes(), image.width, image.height)

    profile = encoder.BC7EncSettings.from_profile("fast")
    rgba = preview.convert("RGBA")
    far = BytesIO()
    rgba.resize((160, 88), Image.Resampling.LANCZOS).save(far, "DDS", pixel_format="DXT1")
    table = bytearray()
    payload = bytearray()
    width, height = rgba.size
    # SKB1 stores a BC7 mip chain with a table of unpadded dimensions.
    while min(width, height) >= 16:
        level = rgba.resize((width, height), Image.Resampling.LANCZOS)
        padded_width, padded_height = (width + 3) & ~3, (height + 3) & ~3
        if level.size != (padded_width, padded_height):
            padded = Image.new("RGBA", (padded_width, padded_height))
            padded.paste(level)
            padded.paste(level.crop((0, height - 1, width, height)).resize(
                (width, padded_height - height), Image.Resampling.NEAREST
            ), (0, height))
            level = padded
        blocks = encoder.compress_blocks_bc7(surface(level), profile)
        table.extend(struct.pack("<HHI", width, height, len(blocks)))
        payload.extend(blocks)
        width //= 2
        height //= 2

    header = struct.pack("<4sBBHHH", b"SKB1", 0, len(table) // 8, *rgba.size, 0)
    return far.getvalue()[128:], header + table + payload


def refresh_selector(src_path, image):
    try:
        raw = subprocess.check_output(["skwd-helm", "list", "--json"], timeout=5)
    except (FileNotFoundError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        print(f"Skwd thumbnail refresh unavailable: {error}", file=sys.stderr)
        return

    source = src_path.resolve()
    rows = [
        row for row in json.loads(raw)["wallpapers"]
        if any(path and Path(path).resolve() == source for path in (row.get("path"), row.get("video_file")))
    ]
    if not rows:
        return

    preview = ImageOps.pad(image, (640, 360), Image.Resampling.LANCZOS)
    try:
        far, near = compress_preview(preview)
    except ImportError:
        print("Install ispc-texcomp to refresh Skwd's compressed thumbnails.", file=sys.stderr)
        return

    for row in rows:
        for key in ("thumb", "thumb_sm"):
            if not row.get(key):
                continue
            thumb = Path(row[key])
            write_preview(thumb, image=preview)
            if key == "thumb":
                tall = thumb.with_name(f"{thumb.stem}.tall.webp")
                if tall.exists():
                    write_preview(tall, image=preview)
                base = block_paths(thumb)
                if base is not None:
                    write_preview(Path(f"{base}.bc1"), data=far)
                    write_preview(Path(f"{base}.bc7"), data=near)

    # Closing the warm selector clears its GPU atlas. It reads the new textures on the next open.
    subprocess.run(["skwd-helm", "ui", "close"], stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL, timeout=5, check=False)


def main() -> int:
    if len(sys.argv) == 4 and sys.argv[1] == "--refresh-thumbnail":
        with Image.open(sys.argv[3]) as crop:
            refresh_selector(Path(sys.argv[2]), crop.convert("RGB"))
        return 0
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

    try:
        refresh_selector(src_path, resized)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"Skwd thumbnail refresh failed: {error}", file=sys.stderr)

    print(str(out_path))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
