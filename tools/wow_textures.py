"""Encode lossless WoW TGA textures without redundant alpha or larger RLE data."""
from io import BytesIO

from PIL import Image


def save_tga(image, path):
    rgba = image.convert("RGBA")
    pixels = rgba.convert("RGB") if rgba.getchannel("A").getextrema() == (255, 255) else rgba
    raw = BytesIO()
    rle = BytesIO()
    pixels.save(raw, format="TGA", compression=None)
    pixels.save(rle, format="TGA", compression="tga_rle")
    data = min(raw.getvalue(), rle.getvalue(), key=len)
    with Image.open(BytesIO(data)) as decoded:
        if decoded.size != rgba.size or decoded.convert("RGBA").tobytes() != rgba.tobytes():
            raise ValueError(f"TGA round-trip changed pixels: {path}")
    path.write_bytes(data)
