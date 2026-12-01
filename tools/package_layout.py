"""Files used only by the preview renderer have TGA counterparts in WoW."""


def preview_skin_pngs(addon_dir):
    return {p for p in (addon_dir / "Media/Skin").glob("*.png")
            if p.is_file() and p.with_suffix(".tga").is_file()}
