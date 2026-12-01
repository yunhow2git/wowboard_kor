"""Fetch pinned CC0 tiles and build filtered WoW textures at multiple resolutions."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import sys
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
REVISION = "26e127ba2117f45cdce5ea0225748cc0cfad3169"
BASE = f"https://raw.githubusercontent.com/FluffyStuff/riichi-mahjong-tiles/{REVISION}"
NAMES = ([f"{s}{n}" for s in ("Man", "Pin", "Sou") for n in range(1, 10)]
         + ["Ton", "Nan", "Shaa", "Pei", "Haku", "Hatsu", "Chun"]
         + [f"{s}5-Dora" for s in ("Man", "Pin", "Sou")] + ["Back"])
SIZES = (32, 64, 128, 256, 512)


def fetch(name):
    relative = f"Export/Regular/{name}.png"
    data = urllib.request.urlopen(f"{BASE}/{relative}", timeout=40).read()
    (ROOT / "assets" / "tiles" / f"{name}.png").write_bytes(data)
    return {"file": f"{name}.png", "source": relative,
            "sha256": hashlib.sha256(data).hexdigest()}


def main():
    from PIL import Image
    from wow_textures import save_tga
    png_dir = ROOT / "assets" / "tiles"
    tga_dir = ROOT / "WowMahjong" / "Media" / "Tiles"
    png_dir.mkdir(parents=True, exist_ok=True)
    tga_dir.mkdir(parents=True, exist_ok=True)
    if "--offline" in sys.argv:
        files = json.loads((ROOT / "assets" / "manifest.json").read_text(encoding="utf-8"))["files"]
        for entry in files:
            data = (png_dir / entry["file"]).read_bytes()
            assert hashlib.sha256(data).hexdigest() == entry["sha256"], entry["file"]
    else:
        with ThreadPoolExecutor(max_workers=6) as pool:
            files = list(pool.map(fetch, NAMES))
    # TGA has no embedded mip chain. Provide prefiltered levels for small UI
    # tiles, plus a 512 px master. Every level comes directly from the original.
    for name in NAMES:
        with Image.open(png_dir / f"{name}.png") as source:
            source = source.convert("RGBA")
            # Match the preview: composite at full resolution before filtering.
            # Opaque white padding also avoids dark fringes at texture edges.
            face = Image.new("RGBA", source.size, (255, 255, 255, 255))
            face.alpha_composite(source)
            for size in SIZES:
                tile = face.resize((size * 3 // 4, size), Image.Resampling.LANCZOS)
                canvas = Image.new("RGBA", (size, size), (255, 255, 255, 255))
                canvas.alpha_composite(tile, (size // 8, 0))
                output_dir = tga_dir if size == 512 else tga_dir / str(size)
                output_dir.mkdir(parents=True, exist_ok=True)
                save_tga(canvas, output_dir / f"{name}.tga")
    if "--offline" not in sys.argv:
        license_text = urllib.request.urlopen(f"{BASE}/LICENSE.md", timeout=30).read()
        (ROOT / "WowMahjong" / "TILE-LICENSE.md").write_bytes(license_text)
    manifest = {"repository": "https://github.com/FluffyStuff/riichi-mahjong-tiles",
                "revision": REVISION, "license": "CC0-1.0", "files": files}
    (ROOT / "assets" / "manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Verified {len(files)} pinned PNG tiles and built {len(files) * len(SIZES)} TGA textures (32-512 px).")
    print("PNG dimensions:", Image.open(png_dir / "Man1.png").size)


if __name__ == "__main__":
    main()
