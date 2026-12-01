"""Build the addon zip and standalone .love without development dependencies."""
from pathlib import Path
from shutil import copyfile
from zipfile import ZipFile, ZIP_DEFLATED
from package_layout import preview_skin_pngs

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
DIST.mkdir(exist_ok=True)
toc = (ROOT / "WowMahjong" / "WowMahjong.toc").read_text(encoding="utf-8")
version = next(line.split(":", 1)[1].strip() for line in toc.splitlines() if line.startswith("## Version:"))
interfaces = next(line.split(":", 1)[1].strip() for line in toc.splitlines() if line.startswith("## Interface:"))
assert "16001" in {value.strip() for value in interfaces.split(",")}, "Forever interface missing"

addon_files = sorted(p for p in (ROOT / "WowMahjong").rglob("*") if p.is_file())
preview_skins = preview_skin_pngs(ROOT / "WowMahjong")
addon_zip = DIST / f"WOWboard-{version}.zip"
with ZipFile(addon_zip, "w", ZIP_DEFLATED) as archive:
    for path in addon_files:
        if path not in preview_skins:
            archive.write(path, path.relative_to(ROOT).as_posix())

preview_files = [ROOT / "main.lua", ROOT / "conf.lua", ROOT / "README.md"]
preview_files += [p for p in addon_files if p.suffix in (".lua", ".md", ".ttf", ".txt", ".png", ".ogg") and p.name != "WoW.lua"]
preview_files += sorted((ROOT / "assets").rglob("*.png"))
preview_files += [ROOT / "assets" / "manifest.json"]
preview_file = DIST / f"WOWboard-Preview-{version}.love"
with ZipFile(preview_file, "w", ZIP_DEFLATED) as archive:
    for path in preview_files:
        archive.write(path, path.relative_to(ROOT).as_posix())

with ZipFile(addon_zip) as archive:
    names = set(archive.namelist())
    assert "WowMahjong/WowMahjong.toc" in names
    assert "WowMahjong/TILE-LICENSE.md" in names
    assert sum(name.startswith("WowMahjong/Media/Tiles/") and name.endswith(".tga") for name in names) == 38 * 5
    for level in ("", "32/", "64/", "128/", "256/"):
        prefix = "WowMahjong/Media/Tiles/" + level
        assert sum(name.startswith(prefix) and "/" not in name[len(prefix):]
                   and name.endswith(".tga") for name in names) == 38
    for line in (ROOT / "WowMahjong" / "WowMahjong.toc").read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            assert "WowMahjong/" + line.replace("\\", "/") in names, line

# Both clients use the same engine and modern WoW adapters. Give Forever users
# an explicit download name without maintaining a divergent copy of the addon.
forever_zip = DIST / f"WOWboard-Forever-{version}.zip"
copyfile(addon_zip, forever_zip)

for path in (addon_zip, forever_zip, preview_file):
    with ZipFile(path) as archive:
        for skin in preview_skins:
            assert (skin.relative_to(ROOT).as_posix() in archive.namelist()) == (path == preview_file)
        suffix = 'png' if path == preview_file else 'tga'
        for game, kinds in (("chess", "kqrbnp"), ("janggi", "krcneap")):
            for side in ("w", "b"):
                for kind in kinds:
                    assert f"WowMahjong/Media/Skin/piece-{game}-{side}{kind}.{suffix}" in archive.namelist()
        assert "WowMahjong/Media/Skin/PIECE-LICENSES.txt" in archive.namelist()
        for notice in ("CREDITS.md", "TILE-LICENSE.md", "BOARD-AI-LICENSES.txt", "Media/Audio/SOURCES.md",
                       "Media/Audio/Kenney-LICENSE.txt", "Media/Audio/Kenney-Casino-LICENSE.txt"):
            assert "WowMahjong/" + notice in archive.namelist(), notice
        assert f"WowMahjong/Media/Skin/creator-mark.{suffix}" in archive.namelist()
        for board_asset in ('chess', 'go', 'gomoku', 'janggi', 'ivory', 'slate'):
            assert f"WowMahjong/Media/Skin/board-{board_asset}.{suffix}" in archive.namelist()
        for material in ('frame', 'table', 'plate', 'well', 'tile-face', 'tile-side',
                         'shadow', 'button', 'button-active', 'announcement'):
            assert f"WowMahjong/Media/Skin/{material}.{suffix}" in archive.namelist()
        assert f"WowMahjong/Media/Skin/Back.{suffix}" in archive.namelist()
        for material in ('frame','table','plate','well','button','button-active','announcement'):
            assert f"WowMahjong/Media/Skin/alliance-{material}.{suffix}" in archive.namelist()
        for faction in ('alliance', 'horde'):
            for ext in ('png', 'tga'):
                assert f"WowMahjong/Media/Skin/{faction}.{ext}" not in archive.namelist()
            assert f"assets/{faction}-logo.png" not in archive.namelist()
        assert archive.testzip() is None
        assert [n for n in archive.namelist() if n.endswith('.ttf')] == [
            "WowMahjong/Media/Fonts/Maplestory Bold.ttf"]
        assert "WowMahjong/Media/Fonts/Maplestory-LICENSE.txt" in archive.namelist()
        for sound in ('other-call','call-choice','win','board-win','yaku','special','discard','total','points','riichi'):
            assert len(archive.read(f"WowMahjong/Media/Audio/{sound}.ogg")) > 1000
            assert archive.read(f"WowMahjong/Media/Audio/{sound}.ogg").startswith(b'OggS')
    print(f"Built {path.name}: {path.stat().st_size:,} bytes")
