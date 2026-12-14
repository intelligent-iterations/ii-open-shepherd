"""Embed the SSH helper as a Dart string so iOS signs it with the application."""
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = (root / "host/relay_herdr.py").read_bytes().decode("utf-8")
if "'''" in source or not source.endswith("\n"):
    raise ValueError("The helper must fit a triple-single-quoted raw string and end in a newline")
target = root / "lib/data/ssh/herdr_source.g.dart"
target.write_bytes((
    "// GENERATED CODE - DO NOT MODIFY BY HAND\n"
    "// Edit host/relay_herdr.py, then run python3 tool/generate_herdr.py.\n"
    "// This text runs over verified SSH for configured or detected Herdr sessions.\n"
    "const herdrSource = r'''\n" + source + "''';\n"
).encode("utf-8"))
