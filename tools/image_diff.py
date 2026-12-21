#!/usr/bin/env python3
"""Puts two pictures side by side with what changed between them.

    tools/image_diff.py [--pair] <before.png> <after.png> <out.png> [title]
    tools/image_diff.py --redline <before.png> <after.png> <out.png>

--pair: two panels only, Before and After (for pictures whose layout moves
when anything changes, such as charts, where a pixel difference shows little).
Otherwise the output has three panels: Before, After, and Changes (the after picture,
faded, with every pixel that differs from before in red). Pictures of
different sizes are padded to the larger one. Either input may be missing
("-" or a path that does not exist): a new or removed picture is shown
against an empty panel. --redline writes the Changes panel alone (after,
faded, with the differing pixels in red), the size of the larger picture.
Needs Pillow (pip install pillow).
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont

PAD, HEAD = 16, 34
BG, INK, RED = (24, 24, 28), (235, 235, 240), (255, 64, 64)


def load(path):
    if path == "-" or not os.path.exists(path):
        return None
    return Image.open(path).convert("RGB")


def font(size):
    for name in ("DejaVuSans.ttf", "Arial.ttf", "/System/Library/Fonts/Supplemental/Arial.ttf",
                 "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def fit(img, w, h):
    """img on a canvas of w x h (top left), or an empty one with a note."""
    canvas = Image.new("RGB", (w, h), BG)
    if img is None:
        ImageDraw.Draw(canvas).text((PAD, PAD), "(none)", fill=INK, font=font(18))
    else:
        canvas.paste(img, (0, 0))
    return canvas


def changes(before, after, w, h):
    """after, faded, with the pixels that differ from before in red."""
    a, b = fit(after, w, h), fit(before, w, h)
    faded = Image.blend(Image.new("RGB", (w, h), (255, 255, 255)), a.convert("L").convert("RGB"), 0.35)
    mask = ImageChops.difference(a, b).convert("L").point(lambda v: 255 if v > 16 else 0)
    faded.paste(Image.new("RGB", (w, h), RED), (0, 0), mask)
    count = sum(1 for v in mask.getdata() if v)
    return faded, count


def main():
    args = sys.argv[1:]
    pair = args[:1] == ["--pair"]
    redline = args[:1] == ["--redline"]
    if pair or redline:
        args = args[1:]
    if len(args) < 3:
        sys.exit(__doc__)
    before, after, out = load(args[0]), load(args[1]), args[2]
    title = args[3] if len(args) > 3 else os.path.splitext(os.path.basename(out))[0]
    if before is None and after is None:
        sys.exit("neither picture exists")
    w = max(i.width for i in (before, after) if i is not None)
    h = max(i.height for i in (before, after) if i is not None)
    diff, count = changes(before, after, w, h)
    if redline:
        diff.save(args[2])
        print(f"{count:,} pixels differ")
        return
    if before is None:
        note = "new"
    elif after is None:
        note = "removed"
    else:
        note = f"{count:,} pixels differ ({100 * count / (w * h):.1f}%)"
    if pair:
        what = "new" if before is None else "removed" if after is None else "changes in red"
        panels = [("Before", fit(before, w, h)), ("After: " + what, fit(after, w, h))]
        note = what
    else:
        panels = [("Before", fit(before, w, h)), ("After", fit(after, w, h)), ("Changes: " + note, diff)]
    sheet = Image.new("RGB", (PAD + len(panels) * (w + PAD), HEAD * 2 + h + PAD), BG)
    draw = ImageDraw.Draw(sheet)
    draw.text((PAD, 8), title, fill=INK, font=font(20))
    for i, (label, img) in enumerate(panels):
        x = PAD + i * (w + PAD)
        draw.text((x, HEAD + 6), label, fill=INK, font=font(16))
        sheet.paste(img, (x, HEAD * 2))
    sheet.save(out)
    print(f"{title}: {note}")


if __name__ == "__main__":
    main()
