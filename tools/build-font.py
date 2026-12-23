# Builds fonts/NewsreaderTerminal-Regular.ttf: Newsreader Regular plus the symbols
# that the Remote Control window needs and Newsreader lacks (check marks, lines, QR blocks).
# The added symbols are drawn here, so the whole font stays under the SIL Open Font License.
#
#   uv run --no-project --with fonttools python tools/build-font.py Newsreader.ttf fonts/NewsreaderTerminal-Regular.ttf
#
# Newsreader.ttf is "Newsreader[opsz,wght].ttf" from https://github.com/google/fonts/tree/main/ofl/newsreader
import sys

from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

FAMILY = "Newsreader Terminal"
source, output = sys.argv[1:3]

font = TTFont(source)
font = instancer.instantiateVariableFont(font, {a.axisTag: a.defaultValue for a in font["fvar"].axes})
os2 = font["OS/2"]
top, bottom = os2.usWinAscent, -os2.usWinDescent
cell = round((top - bottom) * 7 / 18)  # the Windows console draws this font in 7x18 cells
existing = dict(font.getBestCmap())
added = {}


def add(code, *shapes):
    """Each shape is a list of (x, y) points, as fractions of the character cell, y from the bottom."""
    if code in existing:
        return
    pen = TTGlyphPen(None)
    for shape in shapes:
        points = [(round(x * cell), round(bottom + y * (top - bottom))) for x, y in shape]
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))
        if area > 0:  # TrueType outlines are filled clockwise
            points.reverse()
        pen.moveTo(points[0])
        for point in points[1:]:
            pen.lineTo(point)
        pen.closePath()
    name = "term%04X" % code
    font["glyf"].glyphs[name] = pen.glyph()
    font["hmtx"].metrics[name] = (cell, 0)
    added[code] = name


def box(x0, y0, x1, y1):
    return [(x0, y0), (x0, y1), (x1, y1), (x1, y0)]


# Check marks, light and heavy
add(0x2713, [(0.10, 0.42), (0.20, 0.46), (0.36, 0.33), (0.82, 0.66), (0.90, 0.63), (0.38, 0.24)])
add(0x2714, [(0.04, 0.42), (0.20, 0.49), (0.38, 0.37), (0.80, 0.68), (0.97, 0.64), (0.38, 0.22)])

# Block elements, used by QR codes
for n in range(1, 9):
    add(0x2580 + n, box(0, 0, 1, n / 8))  # lower 1/8 up to the full block
    add(0x2590 - n, box(0, 0, n / 8, 1))  # left 1/8 up to the full block
add(0x2580, box(0, 0.5, 1, 1))
add(0x2590, box(0.5, 0, 1, 1))
LL, LR, UL, UR = box(0, 0, 0.5, 0.5), box(0.5, 0, 1, 0.5), box(0, 0.5, 0.5, 1), box(0.5, 0.5, 1, 1)
for code, parts in zip(range(0x2596, 0x25A0), [[LL], [LR], [UL], [UL, LL, LR], [UL, LR], [UL, UR, LL], [UL, UR, LR], [UR], [UR, LL], [UR, LL, LR]]):
    add(code, *parts)

# Light lines; rounded corners are drawn square
W, H = 0.07, 0.028
left, right = box(0, 0.5 - H, 0.5 + W, 0.5 + H), box(0.5 - W, 0.5 - H, 1, 0.5 + H)
down, up = box(0.5 - W, 0, 0.5 + W, 0.5 + H), box(0.5 - W, 0.5 - H, 0.5 + W, 1)
lines = {0x2500: (left, right), 0x2502: (up, down), 0x250C: (right, down), 0x2510: (left, down), 0x2514: (right, up),
         0x2518: (left, up), 0x251C: (up, down, right), 0x2524: (up, down, left), 0x252C: (left, right, down),
         0x2534: (left, right, up), 0x253C: (left, right, up, down), 0x256D: (right, down), 0x256E: (left, down),
         0x256F: (left, up), 0x2570: (right, up)}
for code, parts in lines.items():
    add(code, *parts)

# "Show as text" and "show as emoji" marks are invisible
add(0xFE0E)
add(0xFE0F)

font.setGlyphOrder(font.getGlyphOrder() + [n for n in added.values() if n not in font.getGlyphOrder()])
for table in font["cmap"].tables:
    if table.isUnicode() and table.format in (4, 12):
        table.cmap.update(added)
for name in added.values():
    glyph = font["glyf"][name]
    glyph.recalcBounds(font["glyf"])
    font["hmtx"].metrics[name] = (cell, getattr(glyph, "xMin", 0) or 0)

for tag in ("STAT", "avar", "HVAR", "MVAR", "DSIG", "hdmx", "VDMX", "LTSH"):
    if tag in font:
        del font[tag]
names = font["name"]
for name_id in (16, 17, 21, 22, 25):
    names.removeNames(nameID=name_id)
for name_id, text in {1: FAMILY, 2: "Regular", 3: FAMILY + " 1.0", 4: FAMILY, 6: "NewsreaderTerminal-Regular"}.items():
    names.removeNames(nameID=name_id)
    names.setName(text, name_id, 3, 1, 0x409)
os2.recalcUnicodeRanges(font)
font["head"].modified = font["head"].created  # same input, same output
font.recalcTimestamp = False
font.save(output)

check = TTFont(output).getBestCmap()
assert 0x2714 in check and all(check[c] == g for c, g in existing.items())
print("Added %d symbols; all %d original characters are unchanged." % (len(added), len(existing)))
