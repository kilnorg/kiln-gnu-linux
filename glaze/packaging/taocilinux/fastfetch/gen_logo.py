#!/usr/bin/env python3
"""Generate the Taoci ASCII logo (brush arches) for fastfetch.

Reads the two arch paths from brand/taoci/taoci-brush-symbol.svg, flattens the
Bezier curves and samples them on a half-block character grid (each cell holds
two vertical pixels, so the art stays square). Output: logo.txt with fastfetch
colour placeholders:
  $1 = red (outer arch), $2 = default foreground (inner arch).
Deterministic, stdlib only.
"""
import os
import re

COLS, ROWS = 38, 19          # ROWS * 2 pixel rows
SS = 4                       # supersamples per pixel axis
THRESH = 0.5                 # coverage needed to ink a pixel

HERE = os.path.dirname(os.path.abspath(__file__))
SVG = os.path.join(HERE, "..", "..", "..", "..", "brand", "taoci", "taoci-brush-symbol.svg")


def load_paths():
    svg = open(SVG, encoding="utf-8").read()
    return re.findall(r'<path fill="([^"]+)" d="([^"]+)"', svg)


def flatten(d, steps=8):
    """Polygon from an absolute M/C/Z path."""
    nums = [float(n) for n in re.findall(r"-?\d+(?:\.\d+)?", d)]
    toks = re.findall(r"[MCZ]", d)
    pts, i = [], 0
    for t in toks:
        if t == "M":
            pts.append((nums[i], nums[i + 1]))
            i += 2
        elif t == "C":
            x0, y0 = pts[-1]
            x1, y1, x2, y2, x3, y3 = nums[i:i + 6]
            i += 6
            for s in range(1, steps + 1):
                u = s / steps
                a, b, c, e = (1 - u) ** 3, 3 * u * (1 - u) ** 2, 3 * u * u * (1 - u), u ** 3
                pts.append((a * x0 + b * x1 + c * x2 + e * x3, a * y0 + b * y1 + c * y2 + e * y3))
    return pts


def inside(poly, x, y):
    hit = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            hit = not hit
        j = i
    return hit


def build():
    (_, outer_d), (_, inner_d) = load_paths()  # outer arch is drawn first
    shapes = [("$1", flatten(outer_d)), ("$2", flatten(inner_d))]
    allpts = shapes[0][1] + shapes[1][1]
    x0, x1 = min(p[0] for p in allpts), max(p[0] for p in allpts)
    y0, y1 = min(p[1] for p in allpts), max(p[1] for p in allpts)
    pw, ph = (x1 - x0) / COLS, (y1 - y0) / (ROWS * 2)

    def pixel(c, r):
        best, best_cov = None, 0.0
        for tag, poly in shapes:
            n = 0
            for sy in range(SS):
                for sx in range(SS):
                    x = x0 + (c + (sx + 0.5) / SS) * pw
                    y = y0 + (r + (sy + 0.5) / SS) * ph
                    n += inside(poly, x, y)
            cov = n / (SS * SS)
            if cov > best_cov:
                best, best_cov = tag, cov
        return best if best_cov >= THRESH else None

    lines = []
    for row in range(ROWS):
        out, cur = "", None
        for c in range(COLS):
            top, bot = pixel(c, 2 * row), pixel(c, 2 * row + 1)
            if top and bot:
                tag, ch = (top if top == bot else top), "█"
            elif top:
                tag, ch = top, "▀"
            elif bot:
                tag, ch = bot, "▄"
            else:
                tag, ch = None, " "
            if tag and tag != cur:
                out += tag
                cur = tag
            out += ch
        lines.append(out.rstrip())
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    with open(os.path.join(HERE, "logo.txt"), "w", encoding="utf-8") as f:
        f.write(build())
    print("wrote logo.txt")
