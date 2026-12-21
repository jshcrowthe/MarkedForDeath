#!/usr/bin/env python3
"""A page to compare pictures before and after: side by side, swipe, onion skin, redline.

    tools/compare_html.py <artifact name> <heading> <note> <manifest.tsv> <out prefix> [max MB]

The manifest has a line for each picture that changed, tab-separated:
    name  before.png  after.png  redline.png  source.diff  [anchor]
("-" or a missing path for none: a new picture has no before, a removed one
no after, a window no source diff). With an anchor, each picture links to
@@IMAGE_DIFF@@#<anchor>: its place on the commit page where GitHub shows its
own image diff (the workflow fills in the address). Writes <out prefix>-1.html, -2.html ...,
each at most [max MB] (default 8), every picture inside it, so a page needs
nothing else to show. Its first line is "<!-- name: <artifact name> -->"
(with "part N of M" when there is more than one), which the pull request
workflow publishes it under, as an embedded HTML artifact.

Each picture can be looked at four ways, chosen per picture:
    Side by side  before and after next to each other
    Swipe         after over before, cut at a line moved across
    Onion skin    after over before, faded in and out
    Redline       what changed, in red
The modes and the steps of the swipe and the fade work with CSS alone; where
scripts run, the steps become sliders. Needs Pillow (for the pictures' sizes).
"""
import base64
import html
import os
import sys

from PIL import Image

STEPS = [0, 10, 25, 50, 75, 90, 100]

CSS = """
:root { color-scheme: light dark; --bg: #fff; --fg: #1f2328; --mute: #59636e; --line: #d1d9e0;
  --tab: #f6f8fa; --on: #0969da; --red: #cf222e; --add: #1a7f37; }
@media (prefers-color-scheme: dark) { :root { --bg: #0d1117; --fg: #e6edf3; --mute: #9198a1;
  --line: #3d444d; --tab: #151b23; --on: #4493f8; --red: #f85149; --add: #3fb950; } }
* { box-sizing: border-box; }
body { margin: 0; padding: 16px; background: var(--bg); color: var(--fg);
  font: 14px/1.5 -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif; }
h1 { font-size: 20px; margin: 0 0 4px; } h2 { font-size: 16px; margin: 0 0 8px; }
p.note { color: var(--mute); margin: 0 0 12px; }
nav { display: flex; flex-wrap: wrap; gap: 6px; margin-bottom: 16px; }
nav a { color: var(--on); text-decoration: none; border: 1px solid var(--line); border-radius: 12px;
  padding: 1px 8px; font-size: 12px; }
.item { border: 1px solid var(--line); border-radius: 6px; padding: 12px; margin-bottom: 20px; }
.tag { font-size: 11px; font-weight: normal; border-radius: 10px; padding: 1px 7px; margin-left: 6px;
  border: 1px solid var(--line); color: var(--mute); }
h2 .gh, p.note .gh { font-size: 12px; font-weight: normal; margin-left: 8px; color: var(--on); }
.tag.new { color: var(--add); border-color: var(--add); } .tag.removed { color: var(--red); border-color: var(--red); }
.item > input, .v > input { position: absolute; opacity: 0; pointer-events: none; }
.tabs { display: inline-flex; flex-wrap: wrap; border: 1px solid var(--line); border-radius: 6px;
  overflow: hidden; margin-bottom: 10px; }
.tabs label { padding: 4px 12px; cursor: pointer; background: var(--tab); border-right: 1px solid var(--line); }
.tabs label:last-child { border-right: 0; }
.v { display: none; }
.ms:checked ~ .tabs .ls, .mw:checked ~ .tabs .lw, .mo:checked ~ .tabs .lo, .mr:checked ~ .tabs .lr
  { background: var(--on); color: #fff; }
.ms:checked ~ .views .side, .mw:checked ~ .views .swipe, .mo:checked ~ .views .onion,
  .mr:checked ~ .views .red { display: block; }
.side .pair { display: flex; flex-wrap: wrap; gap: 12px; align-items: flex-start; }
figure { margin: 0; flex: 1 1 300px; min-width: 0; }
figcaption { color: var(--mute); font-size: 12px; margin-bottom: 4px; }
.pic { background-size: 100% 100%; background-repeat: no-repeat; max-width: 100%; }
.none { color: var(--mute); border: 1px dashed var(--line); border-radius: 6px; padding: 24px; text-align: center; }
.stage { position: relative; max-width: 100%; border: 1px solid var(--line); }
.stage .pic { position: absolute; left: 0; top: 0; }
.stage .top { position: absolute; inset: 0; }
.stage .bar { position: absolute; top: 0; bottom: 0; width: 2px; margin-left: -1px; background: var(--red); }
.steps { display: flex; flex-wrap: wrap; align-items: center; gap: 4px; margin-bottom: 8px; color: var(--mute); font-size: 12px; }
.steps label { border: 1px solid var(--line); border-radius: 4px; padding: 0 6px; cursor: pointer; }
.slider { display: none; width: min(420px, 100%); }
.js .steps label, .js .steps .ends { display: none; } .js .slider { display: block; }
details { margin-top: 10px; } pre { overflow: auto; font-size: 12px; padding: 8px; border: 1px solid var(--line); border-radius: 6px; }
.d-add { color: var(--add); } .d-del { color: var(--red); } .d-hunk { color: var(--on); }
"""

SCRIPT = """
document.documentElement.classList.add('js');
document.querySelectorAll('.slider').forEach(function (s) {
  s.addEventListener('input', function () {
    var stage = s.closest('.v').querySelector('.stage'), v = s.value;
    if (s.dataset.kind === 'swipe') {
      stage.querySelector('.top').style.clipPath = 'inset(0 0 0 ' + v + '%)';
      stage.querySelector('.bar').style.left = v + '%';
    } else {
      stage.querySelector('.top').style.opacity = v / 100;
    }
  });
});
"""


def exists(path):
    return path and path != "-" and os.path.exists(path)


class Pics:
    """Each picture once, as a CSS class with the picture inside it."""

    def __init__(self):
        self.rules = []
        self.size = {}

    def add(self, path):
        if not exists(path):
            return None
        cls = f"p{len(self.rules)}"
        with Image.open(path) as im:
            self.size[cls] = im.size
        data = base64.b64encode(open(path, "rb").read()).decode()
        self.rules.append(f".{cls} {{ background-image: url(data:image/png;base64,{data}); }}")
        return cls


def pic(cls, size, box=None):
    """A picture at its own size (no larger), or placed in a box of box = (W, H) at the top left."""
    w, h = size
    if box is None:
        return f'<div class="pic {cls}" style="width:{w}px;aspect-ratio:{w}/{h}"></div>'
    bw, bh = box
    return f'<div class="pic {cls}" style="width:{100 * w / bw:.4f}%;height:{100 * h / bh:.4f}%"></div>'


def stage(before, after, sizes, kind, n):
    """after over before in one box: cut at a line (swipe) or faded (onion)."""
    bw = max(sizes[c][0] for c in (before, after))
    bh = max(sizes[c][1] for c in (before, after))
    start = 50
    radios, labels, rules = [], [], []
    for v in STEPS:
        sid = f"{kind}{n}_{v}"
        radios.append(f'<input type="radio" name="{kind}{n}" id="{sid}"{" checked" if v == start else ""}>')
        labels.append(f'<label for="{sid}">{v}%</label>')
        rules.append(f"#{sid}:checked ~ .steps label[for={sid}] {{ background: var(--on); color: #fff; border-color: var(--on); }}")
        if kind == "w":
            rules.append(f"#{sid}:checked ~ .stage .top {{ clip-path: inset(0 0 0 {v}%); }}"
                         f"#{sid}:checked ~ .stage .bar {{ left: {v}%; }}")
        else:
            rules.append(f"#{sid}:checked ~ .stage .top {{ opacity: {v / 100}; }}")
    if kind == "w":
        top_style, bar = f"clip-path: inset(0 0 0 {start}%)", f'<div class="bar" style="left:{start}%"></div>'
        slider = (f'<input class="slider" type="range" min="0" max="100" value="{start}" data-kind="swipe" '
                  'aria-label="Where the after picture starts">')
        ends = ("after from", "")
    else:
        top_style, bar = f"opacity: {start / 100}", ""
        slider = (f'<input class="slider" type="range" min="0" max="100" value="{start}" data-kind="onion" '
                  'aria-label="How much of the after picture shows">')
        ends = ("after at", "")
    return (f'<style>{"".join(rules)}</style>{"".join(radios)}'
            f'<div class="steps"><span class="ends">{ends[0]}</span>{"".join(labels)}{slider}</div>'
            f'<div class="stage" style="width:{bw}px;aspect-ratio:{bw}/{bh}">'
            f'{pic(before, sizes[before], (bw, bh))}'
            f'<div class="top" style="{top_style}">{pic(after, sizes[after], (bw, bh))}</div>{bar}</div>')


def source(path):
    if not exists(path):
        return ""
    lines = []
    for line in open(path, encoding="utf-8").read().splitlines():
        cls = ("d-hunk" if line.startswith("@@") else "d-add" if line.startswith("+") and not line.startswith("+++")
               else "d-del" if line.startswith("-") and not line.startswith("---") else "")
        text = html.escape(line)
        lines.append(f'<span class="{cls}">{text}</span>' if cls else text)
    return "<details><summary>The chart's source</summary><pre>" + "\n".join(lines) + "</pre></details>"


def item(n, row, pics):
    name, before, after, redline, diff, anchor = (row + ["-"] * 6)[:6]
    b, a, r = pics.add(before), pics.add(after), pics.add(redline)
    sizes = pics.size
    status = "new" if b is None else "removed" if a is None else "changed"
    out = [f'<section class="item" id="{html.escape(name)}"><h2>{html.escape(name)}'
           f'<span class="tag {status}">{status}</span>'
           + (f'<a class="gh" href="@@IMAGE_DIFF@@#{html.escape(anchor)}" target="_blank">On GitHub</a>'
              if anchor not in ("", "-") else "") + "</h2>"]
    modes = [("s", "Side by side")]
    if a and b:
        modes += [("w", "Swipe"), ("o", "Onion skin")]
    if r and b and a:
        modes.append(("r", "Redline"))
    first = modes[-1][0] if modes[-1][0] == "r" else "s"
    for key, _ in modes:
        out.append(f'<input type="radio" name="m{n}" id="m{n}{key}" class="m{key}"{" checked" if key == first else ""}>')
    out.append('<div class="tabs">' + "".join(
        f'<label for="m{n}{key}" class="l{key}">{label}</label>' for key, label in modes) + "</div>")
    out.append('<div class="views">')
    none = '<div class="none">(none)</div>'
    out.append('<div class="v side"><div class="pair">'
               f'<figure><figcaption>Before</figcaption>{pic(b, sizes[b]) if b else none}</figure>'
               f'<figure><figcaption>After</figcaption>{pic(a, sizes[a]) if a else none}</figure></div></div>')
    if a and b:
        out.append(f'<div class="v swipe">{stage(b, a, sizes, "w", n)}</div>')
        out.append(f'<div class="v onion">{stage(b, a, sizes, "o", n)}</div>')
    if r and b and a:
        out.append(f'<div class="v red">{pic(r, sizes[r])}</div>')
    out.append("</div>")
    out.append(source(diff))
    out.append("</section>")
    return name, status, "".join(out)


def page(name, heading, note, sections, rules):
    nav = "".join(f'<a href="#{html.escape(n)}">{html.escape(n)}</a>' for n, _, _ in sections)
    return (f"<!-- name: {name} -->\n<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\">"
            f"<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><title>{html.escape(name)}</title>"
            f"<style>{CSS}{''.join(rules)}</style></head><body>"
            f"<h1>{html.escape(heading)}</h1><p class=\"note\">{note}</p><nav>{nav}</nav>"
            + "".join(s for _, _, s in sections) + f"<script>{SCRIPT}</script></body></html>\n")


def main():
    if len(sys.argv) < 6:
        sys.exit(__doc__)
    name, heading, note, manifest, prefix = sys.argv[1:6]
    limit = float(sys.argv[6] if len(sys.argv) > 6 else 8) * 1024 * 1024
    rows = [l.rstrip("\n").split("\t") for l in open(manifest, encoding="utf-8") if l.strip()]
    if not rows:
        return
    # split into pages of at most `limit`, each with only its own pictures
    pages, cur, pics = [], [], Pics()
    for n, row in enumerate(rows):
        trial = Pics()
        trial.rules, trial.size = list(pics.rules), dict(pics.size)
        sec = item(n, row, trial)
        weight = sum(len(x) for x in trial.rules) + sum(len(s) for _, _, s in cur) + len(sec[2])
        if cur and weight > limit:
            pages.append((cur, pics.rules))
            cur, pics = [], Pics()
            sec = item(n, row, pics)
        else:
            pics = trial
        cur.append(sec)
    pages.append((cur, pics.rules))
    for i, (sections, rules) in enumerate(pages, 1):
        title = name if len(pages) == 1 else f"{name} part {i} of {len(pages)}"
        with open(f"{prefix}-{i}.html", "w", encoding="utf-8") as f:
            f.write(page(title, heading if len(pages) == 1 else f"{heading} ({i} of {len(pages)})", note, sections, rules))
    print(f"{name}: {len(rows)} pictures, {len(pages)} page(s)")


if __name__ == "__main__":
    main()
