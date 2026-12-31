"""Checks the catalogue against modules/, and that no personal name survives an install."""

import re
import shutil
import sys
import tempfile
from pathlib import Path

import engine

source = Path(sys.argv[1])
listing = engine.catalogue(source / "modules/installer/catalogue.toml")
optional = [m["name"] for m in listing["module"]]
listed = [*listing["core"], *listing["personal"], *listing["hardware"], *optional]
folders = {p.name for p in (source / "modules").iterdir()}
split = {f"packages/{p.name}" for p in (source / "modules/packages").glob("*.nix")}
problems = [f"{name} is listed twice" for name in set(listed) if listed.count(name) > 1]
problems += [
    f"modules/{n} is not in the catalogue" for n in (folders | split) - set(listed)
]
problems += [
    f"the catalogue lists {n}, which is gone" for n in set(listed) - folders - split
]

LEFT = re.compile(
    r'\bvictus\b|\busers\.neru\b|(?<!require\()"neru"|/home/neru|neru@|Diogo Nogueira'
)
for chosen in (optional + listing["hardware"], [], ["neovim"]):
    with tempfile.TemporaryDirectory() as spot:
        tree = Path(spot) / "flake"
        engine.LOG = Path(spot) / "log"
        engine.copy_source(source, tree)
        answers = {
            "user": "alice",
            "full_name": 'Alice "Ali" ${Example}',
            "host": "example",
            "keyboard": "us",
            "timezone": "UTC",
            "modules": chosen,
            "secure_boot": bool(chosen),
        }
        engine.personalise(
            tree, listing, answers, {"nvidia": "PCI:1:0:0", "intel": "PCI:0:2:0"}
        )
        for part in ("flake.nix", "hosts", "modules", "scripts"):
            for path in [tree / part, *(tree / part).rglob("*")]:
                if path.is_file() and (
                    hit := LEFT.search(path.read_text(errors="ignore"))
                ):
                    problems.append(f"{path.relative_to(tree)} still says {hit[0]}")
        shutil.rmtree(tree)

cards = "0000:00:02.0 0300: 8086:46a6\n0000:01:00.0 0302: 10de:25a0\n0000:00:1f.3 0403: 8086:51c8\n"
if engine.graphics(cards) != {"intel": "PCI:0:2:0", "nvidia": "PCI:1:0:0"}:
    problems.append(f"wrong graphics cards: {engine.graphics(cards)}")

old = "0000:00:02.0 0300: 8086:3e9b\n0000:01:00.0 0300: 10de:1c8d\n"
if engine.graphics(old) != {"intel": "PCI:0:2:0"}:
    problems.append(f"an NVIDIA card too old for the driver: {engine.graphics(old)}")

if problems:
    sys.exit("\n".join(problems))
