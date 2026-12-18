import json
import sys
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.recordingPen import RecordingPen
from fontTools.pens.t2CharStringPen import T2CharStringPen
from fontTools.pens.transformPen import TransformPen
from fontTools.svgLib import SVGPath

glyphs_file, icons_dir, out = sys.argv[1:]

UPM = 2000
# The 20px drawings come out at 22px in the shell's 16px text (1.375 em):
# at their own size the strokes are faint on the bar. They are centred on
# the middle of its capitals, with an eighth of an em either side of the ink.
SCALE = UPM * 1.375 / 20
CENTRE = round(UPM * 0.355)
BEARING = UPM // 8
# Inside the text font's own line (Geist: 1.005 em up, 0.295 em down), so an
# icon never makes a line taller.
ASCENT = CENTRE + UPM * 5 // 8
DESCENT = UPM * 5 // 8 - CENTRE

icons = {
    int(code, 16): icon
    for code, icon in json.loads(Path(glyphs_file).read_text()).items()
}

charstrings = {}
metrics = {}


def add(name, outline=None, left=0, right=0):
    width = round(right - left) + 2 * BEARING
    pen = T2CharStringPen(width, None)
    if outline:
        outline.replay(TransformPen(pen, (1, 0, 0, 1, BEARING - left, 0)))
    charstrings[name] = pen.getCharString()
    metrics[name] = (width, BEARING)


add(".notdef")
for icon in icons.values():
    outline = RecordingPen()
    flip = (SCALE, 0, 0, -SCALE, 0, 10 * SCALE + CENTRE)
    SVGPath(str(Path(icons_dir, f"{icon}.svg"))).draw(TransformPen(outline, flip))
    bounds = BoundsPen(None)
    outline.replay(bounds)
    left, _, right, _ = bounds.bounds
    add(icon, outline, left, right)

font = FontBuilder(UPM, isTTF=False)
font.setupGlyphOrder(list(charstrings))
font.setupCharacterMap(icons)
font.setupCFF("FluentSymbols-Regular", {"FullName": "Fluent Symbols"}, charstrings, {})
font.setupHorizontalMetrics(metrics)
font.setupHorizontalHeader(ascent=ASCENT, descent=-DESCENT)
font.setupNameTable(
    {
        "familyName": "Fluent Symbols",
        "styleName": "Regular",
        "copyright": "Copyright (c) Microsoft Corporation.",
        "licenseDescription": "MIT License",
        "licenseInfoURL": "https://github.com/microsoft/fluentui-system-icons/blob/main/LICENSE",
    }
)
font.setupOS2(
    sTypoAscender=ASCENT,
    sTypoDescender=-DESCENT,
    sTypoLineGap=0,
    usWinAscent=ASCENT,
    usWinDescent=DESCENT,
)
font.setupPost()
font.save(out)
