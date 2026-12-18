"""Run the shipping script inside a mocked VISE host, using the Luau CLI."""
import os
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1]
template = (root / "tests/scenarios.luau").read_text(encoding="utf-8")
mod = (root / "FirstStrike.luau").read_text(encoding="utf-8")
assert template.count("-- INSERT SCRIPT") == 1
suite = root / "tests/generated.luau"
suite.write_text(template.replace("-- INSERT SCRIPT", mod), encoding="utf-8")
subprocess.run([os.environ.get("LUAU", "luau"), str(suite)], check=True)
