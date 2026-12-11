#!/usr/bin/env python3
"""Render a high-quality cropped/framed wallpaper from a full-resolution image."""
import fcntl
import hashlib
import json
import os
import struct
import subprocess
import sys
from io import BytesIO
from pathlib import Path
from tempfile import NamedTemporaryFile

from PIL import Image, ImageOps

VIDEO_SUFFIXES = {".mp4", ".webm", ".mkv", ".mov", ".avi"}
SQUARE_PIXELS = "scale='max(1,round(iw*if(gt(sar,0),sar,1)))':ih,setsar=1"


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


def prepare_depth(crop_path):
    # Generate the drawing-v1 manifest used by the wallpaper depth widgets.
    try:
        pack_json = Path.home() / ".local" / "share" / "skwd-deck" / "models" / "drawing" / "pack.json"
        draw_bin = Path.home() / ".local" / "bin" / "skwd-wall-draw"
        if pack_json.exists() and draw_bin.exists():
            resolved = crop_path.resolve()
            path_hash = hashlib.sha256(str(resolved).encode()).hexdigest()
            src_hash = hashlib.sha256(resolved.read_bytes()).hexdigest()
            draw_root = Path.home() / ".cache" / "skwd-wall-v2" / "drawing-v1"
            prep_dir = draw_root / "prepared" / path_hash
            index = draw_root / "index" / f"{path_hash}.json"
            proc_file = draw_root / "processing.json"
            pack_hash = "18b1f45f7a734d5e341c7b22ce2dea3637db7d0ff76c7efc1a1ce96a93d70795"
            if proc_file.exists():
                pack_hash = json.loads(proc_file.read_text()).get("pack", pack_hash)
            record = {"artifact": path_hash, "pack": pack_hash, "recipe": "natural-ink-v3"}
            if index.is_file() and json.loads(index.read_text()) == record:
                manifest = prep_dir / "manifest.json"
                if manifest.is_file():
                    source = json.loads(manifest.read_text()).get("source", {})
                    stat = resolved.stat()
                    if (source.get("sha256"), source.get("mtime_ns")) == (src_hash, stat.st_mtime_ns):
                        return
            prep_dir.mkdir(parents=True, exist_ok=True)
            res = subprocess.run(
                [str(draw_bin), "--pack", str(pack_json), "--input", str(resolved), "--output", str(prep_dir), "--source-sha256", src_hash, "--device", "cpu"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30
            )
            if res.returncode == 0:
                write_preview(index, data=json.dumps(record).encode())
    except Exception:
        pass


def prepare_preview(source, crop_path):
    # Limit optional preview work so it doesn't compete with the desktop.
    os.nice(10)
    cores = sorted(os.sched_getaffinity(0))
    os.sched_setaffinity(0, cores[:2])
    crop_store = Path.home() / ".local/share/caelestia/wallpaper_crops.json"
    with (crop_path.parent / ".selector-refresh.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if json.loads(crop_store.read_text()).get(str(source), {}).get("croppedPath") != str(crop_path):
            return
        try:
            refresh_selector(source, read_preview(crop_path))
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            print(f"Skwd thumbnail refresh failed: {error}", file=sys.stderr)

    if crop_path.suffix.lower() not in VIDEO_SUFFIXES:
        prepare_depth(crop_path)


def video_frame(path):
    return subprocess.check_output(
        ["ffmpeg", "-v", "error", "-i", str(path), "-map", "0:v:0",
         "-vf", SQUARE_PIXELS, "-frames:v", "1", "-c:v", "mjpeg", "-q:v", "2", "-f", "image2pipe", "-"],
        timeout=15,
    )


def read_preview(path):
    if path.suffix.lower() in VIDEO_SUFFIXES:
        with Image.open(BytesIO(video_frame(path))) as image:
            return image.convert("RGB")
    with Image.open(path) as image:
        return image.convert("RGB")


def video_preview_path(source):
    stat = source.stat()
    version = hashlib.sha256(repr((str(source.resolve()), stat.st_mtime_ns, stat.st_size)).encode()).hexdigest()[:16]
    target = Path.home() / ".cache" / "caelestia" / "crop-previews" / f"{version}.jpg"
    if not target.is_file():
        write_preview(target, data=video_frame(source))
    return target


def main() -> int:
    if len(sys.argv) == 3 and sys.argv[1] == "--video-preview":
        print(video_preview_path(Path(sys.argv[2])))
        return 0
    if len(sys.argv) == 4 and sys.argv[1] == "--refresh-thumbnail":
        refresh_selector(Path(sys.argv[2]), read_preview(Path(sys.argv[3])))
        return 0
    if len(sys.argv) == 4 and sys.argv[1] == "--prepare-preview":
        prepare_preview(Path(sys.argv[2]), Path(sys.argv[3]))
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
    is_video = src_path.suffix.lower() in VIDEO_SUFFIXES
    if is_video:
        out_w += out_w % 2
        out_h += out_h % 2
    stat = src_path.stat()
    crop_identity = (
        str(src_path.resolve()), stat.st_mtime_ns, stat.st_size, out_w, out_h, pan_x, pan_y, zoom,
    )
    if is_video:
        crop_identity += ("square-pixel-h264",)
    revision = hashlib.sha256(repr(crop_identity).encode()).hexdigest()[:16]
    suffix = ".mp4" if is_video else ".jpg"
    out_path = out_dir / f"{src_path.stem}_crop-{revision}{suffix}"
    if not out_path.is_file():
        with NamedTemporaryFile(dir=out_dir, suffix=suffix, delete=False) as stream:
            temporary = Path(stream.name)
        try:
            render_crop(src_path, temporary, out_w, out_h, pan_x, pan_y, zoom, is_video)
            temporary.replace(out_path)
        finally:
            temporary.unlink(missing_ok=True)

    if not is_video:
        widget_store = Path.home() / ".local/share/caelestia/wallpaper_widgets.json"
        saved = json.loads(widget_store.read_text()) if widget_store.is_file() else {}
        items = saved.get(str(src_path))
        if items is None:
            config_home = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
            config = config_home / "skwd-wall-v2/config.json"
            items = json.loads(config.read_text()).get("widgets", {}).get("items", []) if config.is_file() else []
        if any(widget.get("depth") == "behind" for widget in items):
            prepare_depth(out_path)

    print(str(out_path))
    return 0


def render_crop(src_path, out_path, out_w, out_h, pan_x, pan_y, zoom, is_video):
    if is_video:
        with Image.open(video_preview_path(src_path)) as preview:
            iw, ih = preview.size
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
        cw, ch = max(1, round(crop_w)), max(1, round(crop_h))
        video_filter = f"{SQUARE_PIXELS},crop={cw}:{ch}:{left}:{top}:exact=1,scale={out_w}:{out_h},setsar=1"
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-filter_threads", "2", "-i", str(src_path),
             "-map", "0:v:0", "-map", "0:a?", "-vf", video_filter,
             "-c:v", "libx264", "-preset", "veryfast", "-crf", "18", "-threads:v", "4",
             "-pix_fmt", "yuv420p", "-c:a", "aac", "-movflags", "+faststart", str(out_path)],
            stdout=subprocess.DEVNULL, check=True, timeout=120
        )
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

if __name__ == "__main__":
    raise SystemExit(main())
