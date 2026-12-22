import sys
from pathlib import Path

from fontTools.ttLib import TTFont
from fontTools.ttLib.tables._c_m_a_p import CmapSubtable

BASE = 0x100000

src, out = sys.argv[1], Path(sys.argv[2])
font = TTFont(src)
cmap = font.getBestCmap()
low = {cp: name for cp, name in cmap.items() if cp < 0xE000}
codes = {
    name: BASE + cp - 0xE000 for cp, name in cmap.items() if 0xE000 <= cp <= 0xF8FF
}

tables = []
for platform, encoding, fmt in ((3, 1, 4), (3, 10, 12)):
    t = CmapSubtable.newSubtable(fmt)
    t.platformID, t.platEncID, t.language = platform, encoding, 0
    t.cmap = dict(low)
    if fmt == 12:
        t.cmap.update({cp: name for name, cp in codes.items()})
    tables.append(t)
font["cmap"].tables = tables
if "GSUB" in font:
    del font["GSUB"]

names = font["name"]
names.names = [n for n in names.names if n.nameID not in (1, 2, 3, 4, 6, 16, 17)]
for nid, value in (
    (1, "Lucide Term"),
    (2, "Regular"),
    (3, "LucideTerm"),
    (4, "Lucide Term"),
    (6, "LucideTerm"),
):
    names.setName(value, nid, 3, 1, 0x409)

(out / "share/fonts/truetype").mkdir(parents=True)
font.save(out / "share/fonts/truetype/LucideTerm.ttf")

data = out / "share/lucide-term"
data.mkdir(parents=True)


def lua_bytes(cp):
    return "".join(f"\\{b}" for b in chr(cp).encode())


rows = sorted(codes.items())
(data / "lucide.lua").write_text(
    "return {\n"
    + "".join(f'  ["{n}"] = "{lua_bytes(cp)}",\n' for n, cp in rows)
    + "}\n"
)
(data / "lucide.el").write_text(
    ";;; -*- lexical-binding: t -*-\n(defconst neru-lucide-codes\n  (let ((h (make-hash-table :test #'equal)))\n"
    + "".join(f'    (puthash "{n}" #x{cp:x} h)\n' for n, cp in rows)
    + "    h))\n"
)
print(f"{len(codes)} icons, U+{min(codes.values()):X}-U+{max(codes.values()):X}")
