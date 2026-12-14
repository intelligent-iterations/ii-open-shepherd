"""Seed Herdr's editable phone profile, preserving the user's other settings."""
from pathlib import Path
import os
import sys
import tempfile

import tomlkit


def create_profile(source, target):
    updating = target.exists()
    settings = target if updating else source
    document = tomlkit.parse(settings.read_text()) if settings.exists() else tomlkit.document()
    ui = document.setdefault("ui", tomlkit.table())
    if updating and "mouse_scroll_lines" in ui:
        return
    # A finger moves in terminal rows. Desktop wheel mice normally advance three rows per notch.
    ui["mouse_scroll_lines"] = 1
    if not updating:
        document.setdefault("onboarding", False)
        ui["mobile_width_threshold"] = 140
        document.setdefault("theme", tomlkit.table()).setdefault("name", "rose-pine")
    target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=target.parent, delete=False) as stage:
        stage.write(tomlkit.dumps(document))
        stage.flush()
    try:
        if updating:
            os.replace(stage.name, target)
        else:
            try:
                os.link(stage.name, target)
            except FileExistsError:
                pass
    finally:
        Path(stage.name).unlink(missing_ok=True)


if __name__ == "__main__":
    create_profile(Path(sys.argv[1]), Path(sys.argv[2]))
