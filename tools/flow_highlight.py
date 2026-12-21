#!/usr/bin/env python3
"""Marks what changed in a Mermaid chart, for drawing.

    tools/flow_highlight.py <before.mmd> <after.mmd> <out.mmd>

Writes the after chart with the parts whose lines are new or changed since
before shown in red. Flowchart and state diagram nodes named on those lines
(an edge marks both its ends) get a red outline. In a sequence diagram, the
changed messages and notes get a red band. Charts of other kinds are written
unchanged. Moving a line counts as changing it.
"""
import difflib
import re
import sys

CLASS = "mfdChanged"
STYLE = f"classDef {CLASS} fill:#ffe3e3,stroke:#e02020,stroke-width:3px,color:#000"
# words of the Mermaid syntax, never node names
KEYWORDS = {
    "flowchart", "graph", "td", "tb", "lr", "rl", "bt", "subgraph", "end", "direction", "classdef", "class",
    "click", "style", "linkstyle", "statediagram", "statediagram-v2", "state", "note", "as", "yes", "no",
}


def changed_lines(before, after):
    """indexes of lines in after that are new or changed"""
    out = set()
    sm = difflib.SequenceMatcher(a=before, b=after, autojunk=False)
    for tag, _, _, j1, j2 in sm.get_opcodes():
        if tag in ("replace", "insert"):
            out.update(range(j1, j2))
    return out


def node_ids(lines, kind):
    """the names of the nodes the chart declares or links"""
    ids = set()
    for line in lines:
        text = re.sub(r'"[^"]*"|\|[^|]*\||\[[^\]]*\]|\([^)]*\)|\{[^}]*\}', " ", line)  # (labels out)
        text = text.split(":")[0] if kind == "state" else text
        for word in re.findall(r"\b[A-Za-z_][\w]*\b", text):
            if word.lower() not in KEYWORDS:
                ids.add(word)
    return ids


def highlight(before_text, after_text):
    before, after = before_text.splitlines(), after_text.splitlines()
    head = after[0].strip().lower() if after else ""
    changed = changed_lines(before, after)
    if not changed:
        return after_text
    if head.startswith("sequencediagram"):
        out = []
        for i, line in enumerate(after):
            msg = "->>" in line or "-->>" in line or "->" in line or line.strip().lower().startswith("note ")
            if i in changed and msg and i > 0:
                indent = line[: len(line) - len(line.lstrip())]
                out += [indent + "rect rgb(255, 210, 210)", line, indent + "end"]
            else:
                out.append(line)
        return "\n".join(out) + "\n"
    if head.startswith(("flowchart", "graph")):
        kind = "flow"
    elif head.startswith("statediagram"):
        kind = "state"
    else:
        return after_text
    known = node_ids(after[1:], kind)
    marked = set()
    for i in changed:
        if i == 0:
            continue
        marked |= node_ids([after[i]], kind) & known
    marked.discard("*")
    if not marked:
        return after_text
    return after_text.rstrip("\n") + f"\n    {STYLE}\n    class {','.join(sorted(marked))} {CLASS}\n"


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    with open(sys.argv[1]) as f:
        before = f.read()
    with open(sys.argv[2]) as f:
        after = f.read()
    with open(sys.argv[3], "w") as f:
        f.write(highlight(before, after))


if __name__ == "__main__":
    main()
