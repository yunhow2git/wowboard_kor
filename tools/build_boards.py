"""Regenerate the interchangeable prototype boards and counters for both renderers."""
from pathlib import Path
from PIL import Image, ImageDraw
from wow_textures import save_tga

SKIN = Path(__file__).resolve().parents[1] / "WowMahjong/Media/Skin"
WOOD, INK = "#dcb87b", "#644829"


def save(image, name):
    image.save(SKIN / f"board-{name}.png")
    save_tga(image, SKIN / f"board-{name}.tga")


def board(name, cols, rows):
    size = 512
    image = Image.new("RGB", (size, size), WOOD)
    draw = ImageDraw.Draw(image)
    if name == "chess":
        for y in range(rows):
            for x in range(cols):
                if (x + y) % 2:
                    draw.rectangle((64*x, 64*y, 64*x+63, 64*y+63), fill="#826346")
    else:
        def at(x, y):
            return round((x+.5)*size/cols), round((y+.5)*size/rows)

        for x in range(cols):
            draw.line((at(x, 0), at(x, rows-1)), fill=INK, width=2)
        for y in range(rows):
            draw.line((at(0, y), at(cols-1, y)), fill=INK, width=2)
        if name == "janggi":
            for y in (0, 7):
                draw.line((at(3, y), at(5, y+2)), fill=INK, width=2)
                draw.line((at(5, y), at(3, y+2)), fill=INK, width=2)
        else:
            if name == "go":
                stars = [(x, y) for x in (3, 9, 15) for y in (3, 9, 15)]
            else:
                stars = [(3, 3), (cols-4, 3), (cols//2, rows//2), (3, rows-4), (cols-4, rows-4)]
            for col, row in stars:
                x, y = at(col, row)
                draw.ellipse((x-4, y-4, x+4, y+4), fill=INK)
    save(image, name)


for game, width, height in (("chess", 8, 8), ("go", 19, 19), ("gomoku", 15, 15), ("janggi", 9, 10)):
    board(game, width, height)

for name, face, rim in (("ivory", "#ffffff", "#969696"), ("slate", "#000000", "#303030")):
    image = Image.new("RGBA", (256, 256))
    draw = ImageDraw.Draw(image)
    draw.ellipse((18, 22, 238, 242), fill=(0, 0, 0, 80))
    draw.ellipse((18, 15, 238, 235), fill=face, outline=rim, width=5)
    save(image.resize((128, 128), Image.Resampling.LANCZOS), name)
