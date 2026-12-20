#!/usr/bin/env python3
"""Writes UITests/Fixtures/linked-two-pages.pdf (raw PDF, standard library only).

Page 1 has a link to page 2 and a checkbox named "Call Sam"; page 2 is plain.
Run from the repository root: python3 scripts/fixtures/make-linked-pdf.py
"""
import os

objs = {}
def put(n, body): objs[n] = body if isinstance(body, bytes) else body.encode("latin-1")
def stream(d, data):
    data = data.encode("latin-1")
    return b"<< " + d.encode() + b" /Length %d >>\nstream\n" % len(data) + data + b"\nendstream"

put(1, "<< /Type /Catalog /Pages 2 0 R /AcroForm << /Fields [7 0 R] /NeedAppearances false /DA (/Helv 0 Tf 0 g) >> >>")
put(2, "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>")
res = "/Resources << /Font << /F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >> >>"
put(3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 5 0 R %s /Annots [6 0 R 7 0 R] >>" % res)
put(4, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 8 0 R %s >>" % res)
put(5, stream("", "0.2 0.4 0.8 RG 2 w 50 700 200 60 re S\nBT /F1 18 Tf 60 723 Td (Go to page 2) Tj ET\nBT /F1 14 Tf 80 606 Td (Call Sam) Tj ET\n"))
put(6, "<< /Type /Annot /Subtype /Link /Rect [50 700 250 760] /Border [0 0 0] /Dest [4 0 R /Fit] >>")
put(7, "<< /Type /Annot /Subtype /Widget /FT /Btn /T (Call Sam) /V /Off /AS /Off /F 4 /Rect [50 600 70 620] "
       "/P 3 0 R /MK << /CA (4) /BC [0] >> /AP << /N << /Yes 9 0 R /Off 10 0 R >> >> >>")
put(8, stream("", "BT /F1 24 Tf 72 700 Td (Page two) Tj ET\n"))
put(9, stream("/Type /XObject /Subtype /Form /BBox [0 0 20 20]", "0 G 1 w 0.5 0.5 19 19 re S 3 10 m 8 4 l 17 16 l S\n"))
put(10, stream("/Type /XObject /Subtype /Form /BBox [0 0 20 20]", "0 G 1 w 0.5 0.5 19 19 re S\n"))

out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
offsets = {}
for n in sorted(objs):
    offsets[n] = len(out)
    out += b"%d 0 obj\n" % n + objs[n] + b"\nendobj\n"
xref = len(out)
out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
for n in sorted(objs):
    out += b"%010d 00000 n \n" % offsets[n]
out += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, xref)

path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "UITests", "Fixtures", "linked-two-pages.pdf")
with open(path, "wb") as f: f.write(out)
print("wrote", os.path.normpath(path), len(out), "bytes")
