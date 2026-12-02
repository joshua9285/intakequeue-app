"""Small grid-based flowchart engine for the IntakeQueue thesis flowchart.

Nodes sit on a grid (col, row). Edges are orthogonal lines between node ports.
`check()` reports lines that cross boxes, unmatched connectors and text that
does not fit, so the figures can be verified before printing.
"""
from html import escape

FONT = 12.5
LH = 15
CHAR_W = 5.95      # average Arial glyph width at 12.5px (measured)
NODE_W = 186
GAP = 38

ACTORS = {
    "pat":   ("Patient",                "#e6f4ea", "#2e7d4f"),
    "desk":  ("Front-desk staff",       "#e5eefa", "#2b5ea7"),
    "hw":    ("Station health staff",   "#e0f2f1", "#1f6f6f"),
    "adm":   ("Administrator",          "#fbefd9", "#9a6512"),
    "staff": ("Authorized RHU staff",   "#e5eefa", "#2b5ea7"),
    "sys":   ("System (automatic)",     "#efedf8", "#56509a"),
    "res":   ("Researchers",            "#f3f3f1", "#55554f"),
    "none":  ("",                       "#ffffff", "#3a3a3a"),
}


class Node:
    def __init__(self, fig, nid, col, row, kind, text, actor="sys", d=None,
                 db=False, w=None, cap=None, cap_side="r", code=True):
        self.fig, self.id, self.col, self.row = fig, nid, col, row
        self.kind, self.text, self.actor, self.desc = kind, text, actor, d
        self.db, self.cap, self.cap_side = db, cap, cap_side
        self.lines = text.split("\n") if text else []
        n = max(1, len(self.lines))
        if kind == "dec":
            self.w = w or NODE_W + 12
            self.h = n * LH + (46 if n >= 3 else 40)
        elif kind in ("start", "end"):
            self.w = w or 150
            self.h = max(36, n * LH + 14)
        elif kind == "conn":
            self.w = self.h = 30
        elif kind in ("opin", "opout"):
            self.w, self.h = 44, 40
        elif kind == "db":
            self.w = w or NODE_W
            self.h = n * LH + 34
        else:
            self.w = w or NODE_W
            self.h = max(40, n * LH + 16)
        self.coded = code and kind in ("proc", "dec", "io", "man", "disp", "db")
        self.code = None

    # geometry ---------------------------------------------------------
    @property
    def x(self):
        return self.fig.X(self.col)

    @property
    def y(self):
        return self.fig.Y(self.row)

    def bbox(self):
        return (self.x - self.w / 2, self.y - self.h / 2,
                self.x + self.w / 2, self.y + self.h / 2)

    def port(self, side):
        x, y, w, h = self.x, self.y, self.w, self.h
        inset = 9 if self.kind == "io" else 0
        if self.kind == "opin" or self.kind == "opout":
            return {"T": (x, y - h / 2), "B": (x, y + h / 2),
                    "L": (x - w / 2, y), "R": (x + w / 2, y)}[side]
        return {"T": (x, y - h / 2), "B": (x, y + h / 2),
                "L": (x - w / 2 + inset, y), "R": (x + w / 2 - inset, y)}[side]


class Edge:
    def __init__(self, a, b, label=None, s=None, t=None, lane=None, pts=None,
                 dashed=False, lp=None):
        self.a, self.b, self.label = a, b, label
        self.s, self.t, self.lane, self.pts = s, t, lane, pts
        self.dashed, self.lp = dashed, lp
        self.path = []


class Fig:
    def __init__(self, key, title, about, cw=234, prefix=None, loose=False):
        self.key, self.title, self.about = key, title, about
        self.cw = cw
        self.nodes, self.edges, self.order = {}, [], []
        self.num = None
        self.prefix = prefix
        self.loose = loose

    def n(self, nid, col, row, kind, text="", actor="sys", **kw):
        node = Node(self, nid, col, row, kind, text, actor, **kw)
        self.nodes[nid] = node
        self.order.append(node)
        return node

    def e(self, a, b, label=None, **kw):
        self.edges.append(Edge(a, b, label, **kw))

    # grid ---------------------------------------------------------------
    def layout(self):
        rows = {}
        for nd in self.order:
            r = int(round(nd.row))
            rows[r] = max(rows.get(r, 0), nd.h)
        self.rowc = {}
        y = 0.0
        prev = None
        for r in range(min(rows), max(rows) + 1):
            h = rows.get(r, 24)
            if prev is None:
                y = h / 2
            else:
                y += prev / 2 + GAP + h / 2
            self.rowc[r] = y
            prev = h
        k = 1
        for nd in self.order:
            if nd.coded:
                nd.code = f"{self.num}.{k}"
                k += 1

    def X(self, c):
        return c * self.cw + self.cw / 2

    def Y(self, r):
        lo, hi = int(r // 1), int(r // 1) + 1
        if r == lo:
            return self.rowc[lo]
        if hi not in self.rowc:
            return self.rowc[lo] + (r - lo) * 80
        if lo not in self.rowc:
            return self.rowc[hi] - (hi - r) * 80
        return self.rowc[lo] + (r - lo) * (self.rowc[hi] - self.rowc[lo])

    # routing ------------------------------------------------------------
    def route(self, e):
        A, B = self.nodes[e.a], self.nodes[e.b]
        s, t = e.s, e.t
        if s is None or t is None:
            if abs(A.col - B.col) < 1e-6 and B.row > A.row:
                s, t = s or "B", t or "T"
            elif abs(A.row - B.row) < 1e-6:
                s = s or ("R" if B.col > A.col else "L")
                t = t or ("L" if B.col > A.col else "R")
            elif B.row > A.row:
                s, t = s or "B", t or "T"
            else:
                raise ValueError(f"{self.key}: need sides for {e.a}->{e.b}")
        e.s, e.t = s, t
        P0, P1 = A.port(s), B.port(t)
        pts = [P0]
        if e.pts:
            cur = P0
            for c, r in e.pts:
                nx = self.X(c) if c is not None else cur[0]
                ny = self.Y(r) if r is not None else cur[1]
                cur = (nx, ny)
                pts.append(cur)
            if cur[0] != P1[0] and cur[1] != P1[1]:
                pts.append((P1[0], cur[1]) if t in "TB" else (cur[0], P1[1]))
        else:
            x0, y0 = P0
            x1, y1 = P1
            if (s, t) in (("B", "T"), ("T", "B")):
                if abs(x0 - x1) > 0.5:
                    ym = self.Y(e.lane) if e.lane is not None else y1 - 16
                    pts += [(x0, ym), (x1, ym)]
            elif s in "LR" and t in "LR" and s != t:
                if abs(y0 - y1) > 0.5:
                    xm = self.X(e.lane) if e.lane is not None else (x0 + x1) / 2
                    pts += [(xm, y0), (xm, y1)]
            elif s in "LR" and t in "TB":
                pts.append((x1, y0))
            elif s in "TB" and t in "LR":
                pts.append((x0, y1))
            elif s == t and s in "LR":
                if e.lane is None:
                    xl = (max(x0, x1) + 24) if s == "R" else (min(x0, x1) - 24)
                else:
                    xl = self.X(e.lane)
                pts += [(xl, y0), (xl, y1)]
            elif s == t and s in "TB":
                yl = self.Y(e.lane)
                pts += [(x0, yl), (x1, yl)]
            else:
                raise ValueError(f"{self.key}: unsupported route {s}->{t} {e.a}->{e.b}")
        pts.append(P1)
        # drop duplicate points
        clean = [pts[0]]
        for p in pts[1:]:
            if abs(p[0] - clean[-1][0]) > 0.1 or abs(p[1] - clean[-1][1]) > 0.1:
                clean.append(p)
        e.path = clean

    def build(self):
        self.layout()
        for e in self.edges:
            self.route(e)

    # checks -------------------------------------------------------------
    def check(self):
        probs = []
        boxes = {nid: nd.bbox() for nid, nd in self.nodes.items()}
        for e in self.edges:
            p = e.path
            for i in range(len(p) - 1):
                (x0, y0), (x1, y1) = p[i], p[i + 1]
                if abs(x0 - x1) > 0.5 and abs(y0 - y1) > 0.5:
                    probs.append(f"diagonal segment {e.a}->{e.b}")
                sx0, sx1 = sorted((x0, x1))
                sy0, sy1 = sorted((y0, y1))
                for nid, (bx0, by0, bx1, by1) in boxes.items():
                    if nid in (e.a, e.b):
                        continue
                    if sx1 > bx0 + 1 and sx0 < bx1 - 1 and sy1 > by0 + 1 and sy0 < by1 - 1:
                        probs.append(f"line {e.a}->{e.b} crosses node {nid}")
        # node overlap
        ids = list(boxes)
        for i in range(len(ids)):
            for j in range(i + 1, len(ids)):
                a, b = boxes[ids[i]], boxes[ids[j]]
                if a[2] > b[0] + 4 and b[2] > a[0] + 4 and a[3] > b[1] + 4 and b[3] > a[1] + 4:
                    probs.append(f"nodes overlap {ids[i]} / {ids[j]}")
        # text fit
        for nd in self.order:
            for i, ln in enumerate(nd.lines):
                tw = len(ln) * CHAR_W
                if nd.kind == "dec":
                    dy = abs((i - (len(nd.lines) - 1) / 2) * LH) + 4
                    avail = nd.w * (1 - dy / (nd.h / 2)) - 6
                elif nd.kind == "io":
                    avail = nd.w - 30
                elif nd.kind == "man":
                    avail = nd.w - 34
                elif nd.kind in ("conn", "opin", "opout"):
                    avail = 40
                else:
                    avail = nd.w - 14
                if tw > avail:
                    probs.append(f"text too wide in {nd.id}: '{ln}' ({tw:.0f}>{avail:.0f})")
        # every decision has >= 2 exits, labelled
        for nd in self.order:
            if self.loose:
                break
            outs = [e for e in self.edges if e.a == nd.id and not e.dashed]
            ins = [e for e in self.edges if e.b == nd.id and not e.dashed]
            if nd.kind == "dec":
                if len(outs) < 2:
                    probs.append(f"decision {nd.id} has {len(outs)} exit(s)")
                if any(not e.label for e in outs):
                    probs.append(f"decision {nd.id} has an unlabelled exit")
            elif nd.kind not in ("end", "opout", "db") and not outs:
                if not (nd.kind == "conn" and ins):
                    probs.append(f"dead end at {nd.id}")
            dashed_in = any(e.b == nd.id and e.dashed for e in self.edges)
            if nd.kind in ("proc", "io", "man", "disp", "dec", "db", "end", "opout") and not ins and not dashed_in:
                probs.append(f"unreachable {nd.id}")
            if nd.kind in ("proc", "io", "man", "disp", "db") and len(outs) > 1:
                probs.append(f"process {nd.id} has {len(outs)} exits")
        # on-page connectors
        conns = {}
        for nd in self.order:
            if nd.kind == "conn":
                ins = any(e.b == nd.id for e in self.edges)
                outs = any(e.a == nd.id for e in self.edges)
                conns.setdefault(nd.text, []).append((ins, outs))
        for lab, lst in conns.items():
            n_out = sum(1 for i, o in lst if o)
            n_in = sum(1 for i, o in lst if i and not o)
            if n_out != 1 or n_in < 1:
                probs.append(f"on-page connector {lab}: {n_in} source(s), {n_out} target(s)")
        return probs

    # drawing ------------------------------------------------------------
    def svg(self):
        xs, ys = [], []
        for nd in self.order:
            b = nd.bbox()
            xs += [b[0], b[2]]
            ys += [b[1], b[3]]
            if nd.cap:
                cw = max(len(l) for l in nd.cap.split("\n")) * 6.2 + 12
                if nd.cap_side == "r":
                    xs.append(b[2] + cw)
                else:
                    xs.append(b[0] - cw)
        for e in self.edges:
            for x, y in e.path:
                xs.append(x)
                ys.append(y)
        pad = 18
        x0, y0 = min(xs) - pad, min(ys) - pad - 8
        W, H = max(xs) - x0 + pad, max(ys) - y0 + pad
        out = [f'<svg class="fc" viewBox="{x0:.0f} {y0:.0f} {W:.0f} {H:.0f}" '
               f'width="{W:.0f}" height="{H:.0f}" role="img" '
               f'aria-label="{escape(self.title)}" xmlns="http://www.w3.org/2000/svg">']
        out.append('<defs><marker id="ah" viewBox="0 0 10 10" refX="9" refY="5" '
                   'markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
                   '<path d="M0,0 L10,5 L0,10 z" fill="#333"/></marker></defs>')
        out.append(f'<rect x="{x0}" y="{y0}" width="{W}" height="{H}" fill="#fff"/>')
        for e in self.edges:
            d = "M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in e.path)
            dash = ' stroke-dasharray="5 4"' if e.dashed else ""
            out.append(f'<path d="{d}" fill="none" stroke="#333" stroke-width="1.3"{dash} '
                       f'marker-end="url(#ah)"/>')
        for nd in self.order:
            out.append(self.draw_node(nd))
        for e in self.edges:
            if e.label:
                out.append(self.draw_label(e))
        out.append("</svg>")
        return "\n".join(out)

    def draw_label(self, e):
        (x0, y0), (x1, y1) = e.path[0], e.path[1]
        s = e.s
        if s == "B":
            x, y, anc = x0 + 6, y0 + 14, "start"
        elif s == "T":
            x, y, anc = x0 + 6, y0 - 7, "start"
        elif s == "R":
            x, y, anc = x0 + 7, y0 - 6, "start"
        else:
            x, y, anc = x0 - 7, y0 - 6, "end"
        if e.lp:
            x += e.lp[0]
            y += e.lp[1]
        return (f'<text x="{x:.1f}" y="{y:.1f}" text-anchor="{anc}" class="lbl">'
                f'{escape(e.label)}</text>')

    def draw_node(self, nd):
        _, fill, stroke = ACTORS[nd.actor]
        x, y, w, h = nd.x, nd.y, nd.w, nd.h
        L, T, R, Bm = x - w / 2, y - h / 2, x + w / 2, y + h / 2
        k = nd.kind
        g = []
        sw = 'stroke-width="1.4"'
        if k == "proc":
            g.append(f'<rect x="{L}" y="{T}" width="{w}" height="{h}" rx="3" fill="{fill}" stroke="{stroke}" {sw}/>')
        elif k == "io":
            sk = 12
            g.append(f'<polygon points="{L+sk},{T} {R},{T} {R-sk},{Bm} {L},{Bm}" fill="{fill}" stroke="{stroke}" {sw}/>')
        elif k == "man":
            sk = 14
            g.append(f'<polygon points="{L},{T} {R},{T} {R-sk},{Bm} {L+sk},{Bm}" fill="{fill}" stroke="{stroke}" {sw}/>')
        elif k == "disp":
            g.append(f'<path d="M{L+16},{T} L{R-18},{T} Q{R+4},{y} {R-18},{Bm} L{L+16},{Bm} L{L},{y} Z" fill="{fill}" stroke="{stroke}" {sw}/>')
        elif k == "dec":
            g.append(f'<polygon points="{x},{T} {R},{y} {x},{Bm} {L},{y}" fill="{fill}" stroke="{stroke}" {sw}/>')
        elif k in ("start", "end"):
            g.append(f'<rect x="{L}" y="{T}" width="{w}" height="{h}" rx="{h/2}" fill="#1f2a37" stroke="#1f2a37"/>')
        elif k == "conn":
            g.append(f'<circle cx="{x}" cy="{y}" r="15" fill="#fff" stroke="#333" {sw}/>')
        elif k in ("opin", "opout"):
            g.append(f'<polygon points="{L},{T} {R},{T} {R},{Bm-12} {x},{Bm} {L},{Bm-12}" fill="#fff" stroke="#333" {sw}/>')
        elif k == "db":
            ry = 8
            g.append(f'<path d="M{L},{T+ry} A{w/2},{ry} 0 0 1 {R},{T+ry} L{R},{Bm-ry} A{w/2},{ry} 0 0 1 {L},{Bm-ry} Z" fill="{fill}" stroke="{stroke}" {sw}/>')
            g.append(f'<path d="M{L},{T+ry} A{w/2},{ry} 0 0 0 {R},{T+ry}" fill="none" stroke="{stroke}" {sw}/>')
        # text
        lines = nd.lines
        n = len(lines)
        cls = "tt" if k in ("start", "end") else ("cn" if k in ("conn", "opin", "opout") else "nt")
        cy = y - (n - 1) * LH / 2 + 4.5
        if k in ("opin", "opout"):
            cy -= 5
        if k == "db":
            cy += 4
        for i, ln in enumerate(lines):
            g.append(f'<text x="{x}" y="{cy + i*LH:.1f}" text-anchor="middle" class="{cls}">{escape(ln)}</text>')
        # caption for off-page connectors
        if nd.cap:
            cl = nd.cap.split("\n")
            for i, ln in enumerate(cl):
                yy = y - (len(cl) - 1) * 6.5 + i * 13 + 1
                if nd.cap_side == "r":
                    g.append(f'<text x="{R+7}" y="{yy:.1f}" class="cap">{escape(ln)}</text>')
                else:
                    g.append(f'<text x="{L-7}" y="{yy:.1f}" text-anchor="end" class="cap">{escape(ln)}</text>')
        # step code badge
        if nd.code:
            bx = L - 4 if k not in ("dec",) else x - w / 2 + 8
            by = T - 7 if k != "dec" else y - h / 2 + 2
            bw = len(nd.code) * 6.4 + 10
            g.append(f'<rect x="{bx}" y="{by}" width="{bw}" height="15" rx="7.5" fill="{stroke}"/>')
            g.append(f'<text x="{bx + bw/2}" y="{by + 11}" text-anchor="middle" class="code">{nd.code}</text>')
        if nd.db:
            cx, cyy = R - 13, T + 4
            g.append(f'<g class="dbi"><path d="M{cx-7},{cyy+3} a7,2.6 0 0 1 14,0 v8 a7,2.6 0 0 1 -14,0 z" fill="#fff" stroke="{stroke}" stroke-width="1.1"/>'
                     f'<path d="M{cx-7},{cyy+3} a7,2.6 0 0 0 14,0" fill="none" stroke="{stroke}" stroke-width="1.1"/></g>')
        return "<g>" + "".join(g) + "</g>"
