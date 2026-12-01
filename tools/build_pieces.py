"""Render the vendored board-piece SVGs with Inkscape, including their filters."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from PIL import Image
from wow_textures import save_tga

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/pieces"
OUTPUT = ROOT / "WowMahjong/Media/Skin"
INKSCAPE = shutil.which("inkscape") or str(
    Path(os.environ.get("ProgramFiles", "")) / "Inkscape/bin/inkscape.com")


def render(source, filename, width, scratch):
    png = scratch / (filename + ".png")
    subprocess.run([INKSCAPE, str(source), "--export-area-page", "--export-width",
                    str(width * 4), "--export-filename", str(png)], check=True)
    with Image.open(png) as original:
        face = original.convert("RGBA")
    face.thumbnail((width, width), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (128, 128))
    canvas.alpha_composite(face, ((128-face.width)//2, (128-face.height)//2))
    canvas.save(OUTPUT / f"{filename}.png")
    save_tga(canvas, OUTPUT / f"{filename}.tga")


with tempfile.TemporaryDirectory() as directory:
    scratch = Path(directory)
    for side, shade in (("w", "l"), ("b", "d")):
        for kind in "kqrbnp":
            render(SOURCE / "cburnett" / f"Chess_{kind}{shade}t45.svg",
                   f"piece-chess-{side}{kind}", 122, scratch)
    janggi = {"k": "king", "r": "chariot", "c": "cannon", "n": "horse",
              "e": "elephant", "a": "advisor", "p": "pawn"}
    for side, color in (("w", "blue"), ("b", "red")):
        for kind, name in janggi.items():
            render(SOURCE / "kadagaden-white" / f"{color}_{name}.svg",
                   f"piece-janggi-{side}{kind}", 124 if kind == "k" else 114, scratch)
