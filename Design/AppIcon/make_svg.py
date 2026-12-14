import math, sys

W = 1024
NIB = math.radians(35)      # broad-nib angle
INK = "#1F172E"

def bezier(p0, p1, p2, p3, n=160):
    pts = []
    for i in range(n + 1):
        t = i / n; u = 1 - t
        x = u**3*p0[0] + 3*u*u*t*p1[0] + 3*u*t*t*p2[0] + t**3*p3[0]
        y = u**3*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t**3*p3[1]
        pts.append((x, y))
    return pts

def nib_stroke(curves, width):
    """Quads swept by a flat nib held at NIB along the path: thick and thin like a broad pen."""
    dx, dy = math.cos(NIB) * width / 2, -math.sin(NIB) * width / 2
    pts = [p for c in curves for p in bezier(*c)]
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        quad = [(x0 - dx, y0 - dy), (x0 + dx, y0 + dy), (x1 + dx, y1 + dy), (x1 - dx, y1 - dy)]
        out.append("M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in quad) + "Z")
    return f'<path d="{" ".join(out)}" fill="{INK}"/>'

# Open book: two pages meeting at a gutter, gently curved tops.
book_top, book_bottom, gutter = 318, 742, 512
left = (f"M{gutter},{book_top+26} C{gutter-70},{book_top-8} {gutter-210},{book_top-14} {gutter-318},{book_top+18} "
        f"L{gutter-318},{book_bottom} C{gutter-210},{book_bottom-30} {gutter-70},{book_bottom-24} {gutter},{book_bottom+8} Z")
right = (f"M{gutter},{book_top+26} C{gutter+70},{book_top-8} {gutter+210},{book_top-14} {gutter+318},{book_top+18} "
         f"L{gutter+318},{book_bottom} C{gutter+210},{book_bottom-30} {gutter+70},{book_bottom-24} {gutter},{book_bottom+8} Z")
cover = (f"M{gutter},{book_top+44} C{gutter-80},{book_top+14} {gutter-240},{book_top+10} {gutter-346},{book_top+40} "
         f"L{gutter-346},{book_bottom+28} C{gutter-220},{book_bottom+2} {gutter-80},{book_bottom+6} {gutter},{book_bottom+36} "
         f"C{gutter+80},{book_bottom+6} {gutter+220},{book_bottom+2} {gutter+346},{book_bottom+28} "
         f"L{gutter+346},{book_top+40} C{gutter+240},{book_top+10} {gutter+80},{book_top+14} {gutter},{book_top+44} Z")

# Calligraphy guide lines on both pages (x-height pairs), clipped to the pages.
guides = []
for i, y in enumerate(range(402, 700, 58)):
    for x0, x1 in ((gutter - 292, gutter - 26), (gutter + 26, gutter + 292)):
        guides.append(f'<line x1="{x0}" y1="{y}" x2="{x1}" y2="{y}" stroke="#6F478E" stroke-opacity="{0.28 if i % 2 else 0.18}" stroke-width="3"/>')

# Ink on the pages: a broad-nib flourish on the right page, short written lines on the left.
flourish = nib_stroke([
    ((552, 600), (560, 470), (650, 400), (712, 452)),
    ((712, 452), (760, 492), (720, 590), (650, 600)),
    ((650, 600), (610, 604), (616, 548), (676, 540)),
    ((676, 540), (730, 534), (770, 560), (790, 640)),
], 34)
lines = []
for y, (a, b) in zip((430, 488, 546, 604, 662), ((222, 470), (222, 440), (222, 462), (222, 410), (222, 452))):
    lines.append(nib_stroke([((a, y), (a + (b - a) * .3, y - 10), (a + (b - a) * .7, y + 10), (b, y))], 12))

svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{W}" viewBox="0 0 {W} {W}">
  <defs>
    <radialGradient id="bg" cx="50%" cy="38%" r="75%">
      <stop offset="0" stop-color="#7A529A"/>
      <stop offset="0.55" stop-color="#4E3266"/>
      <stop offset="1" stop-color="#2A1B38"/>
    </radialGradient>
    <linearGradient id="gutterL" x1="1" x2="0" y1="0" y2="0">
      <stop offset="0" stop-color="#000" stop-opacity="0.16"/><stop offset="0.18" stop-color="#000" stop-opacity="0"/>
    </linearGradient>
    <linearGradient id="gutterR" x1="0" x2="1" y1="0" y2="0">
      <stop offset="0" stop-color="#000" stop-opacity="0.16"/><stop offset="0.18" stop-color="#000" stop-opacity="0"/>
    </linearGradient>
    <clipPath id="pages"><path d="{left}"/><path d="{right}"/></clipPath>
    <filter id="shadow" x="-20%" y="-20%" width="140%" height="160%">
      <feDropShadow dx="0" dy="18" stdDeviation="22" flood-color="#12091C" flood-opacity="0.45"/>
    </filter>
  </defs>
  <rect width="{W}" height="{W}" fill="url(#bg)"/>
  <g transform="translate(512 530) scale(1.14) translate(-512 -530)">
  <g filter="url(#shadow)">
    <path d="{cover}" fill="#C9A35B"/>
    <path d="{left}" fill="#F7F0E5"/>
    <path d="{right}" fill="#F3EADD"/>
  </g>
  <rect x="{gutter-318}" y="{book_top-20}" width="318" height="{book_bottom-book_top+60}" fill="url(#gutterL)" clip-path="url(#pages)"/>
  <rect x="{gutter}" y="{book_top-20}" width="318" height="{book_bottom-book_top+60}" fill="url(#gutterR)" clip-path="url(#pages)"/>
  <g clip-path="url(#pages)">{"".join(guides)}{"".join(lines)}{flourish}</g>
  </g>
</svg>'''
open(sys.argv[1], "w").write(svg)
