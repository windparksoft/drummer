#!/usr/bin/env python3

import argparse
import math
import os
import random
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import punktraster

LPI = (43, 71, 106)
WINKEL = (0, 15, 30, 45, 60, 75)
SMILEY = {"grob": 48, "mittel": 40, "fein": 32}


def write_hft(path, width, height, thresholds):
    if len(thresholds) != width * height:
        raise ValueError("Schwellwertfeld passt nicht zu %dx%d" % (width, height))
    block = struct.pack("<HHHH", width, height, 1, 1) + bytes(thresholds)
    kopf = b"tHsG" + struct.pack("<I", 1) + struct.pack("<HHII", 0, 1, 20, len(block))
    with open(path, "wb") as fh:
        fh.write(kopf + block)


def schwellen(reihenfolge, n):
    th = bytearray(n)
    for k, i in enumerate(reihenfolge):
        th[i] = 1 + (k * 255) // n
    return th


def streuung(N):
    if N == 1:
        return {(0, 0): 0}
    sigma = 1.5 if N > 3 else 0.9

    def abstoss(p, q):
        dx = min(abs(p[0] - q[0]), N - abs(p[0] - q[0]))
        dy = min(abs(p[1] - q[1]), N - abs(p[1] - q[1]))
        return math.exp(-(dx * dx + dy * dy) / (2 * sigma * sigma))

    alle = [(i, j) for j in range(N) for i in range(N)]
    gesetzt = [(0, 0)]
    while len(gesetzt) < len(alle):
        frei = [p for p in alle if p not in gesetzt]
        p = min(frei, key=lambda p: (round(sum(abstoss(p, q) for q in gesetzt), 9), p[1], p[0]))
        gesetzt.append(p)
    return {p: r for r, p in enumerate(gesetzt)}


def _punktwert(fu, fv):
    du, dv = fu - 0.5, fv - 0.5
    if abs(du) + abs(dv) <= 0.5:
        return du * du + dv * dv
    ecke = min((fu - cu) ** 2 + (fv - cv) ** 2 for cu in (0, 1) for cv in (0, 1))
    return 1.0 - ecke


def superzelle_n(lpi, angle, aufl="3x6"):
    a, b = punktraster.vektor(lpi, angle, aufl=aufl)
    px = (a * a + b * b) / (2.0 if aufl == "3x6" else 1.0)
    N = 2
    while N * N * px < 256:
        N += 1
    return N


def superzelle(lpi, angle, N=None, aufl="3x6"):
    a, b = punktraster.vektor(lpi, angle, aufl=aufl)
    if N is None:
        N = superzelle_n(lpi, angle, aufl)
    D = a * a + b * b
    g = math.gcd(a, b)
    S = N * D // g
    sx = 2 if aufl == "3x6" else 1
    W, H = S // sx, S
    folge = streuung(N)

    punkte = {}
    stelle = {}
    for y in range(H):
        Y = y + 0.5
        for x in range(W):
            X = sx * x + sx / 2.0
            u = (X * a + Y * b) / D
            v = (-X * b + Y * a) / D
            iu, iv = int(math.floor(u)), int(math.floor(v))
            fu, fv = u - iu, v - iv
            ecke = ((iu * a - iv * b) % S, (iu * b + iv * a) % S)
            punkte.setdefault(ecke, []).append((_punktwert(fu, fv), y * W + x))
            stelle[ecke] = (iu % N, iv % N)

    schluessel = []
    for ecke, pix in punkte.items():
        pix.sort()
        m = len(pix)
        versatz = (folge[stelle[ecke]] + 0.5) / (N * N)
        for r, (_, i) in enumerate(pix):
            schluessel.append(((r + versatz) / m, i))
    schluessel.sort()
    th = schwellen([i for _, i in schluessel], W * H)
    text = ("Superzelle %dx%d  Vektor (%d,%d)  %.1f Grad  %.1f lpi  %d px je Punkt  "
            "Matrix %dx%d px  %d Stufen"
            % (N, N, a, b, math.degrees(math.atan2(b, a)), 600 / math.hypot(a, b),
               round(D / sx), W, H, len(set(th))))
    return W, H, bytes(th), text


HYBRID_N = {43: 4, 71: 6, 106: 8}
HYBRID_MIN = 4
SPEKTA_VERSATZ = 0.3


_hybrid_gitter = {}


def _hybrid_punkte(lpi, angle, aufl):
    schl = (lpi, angle, aufl)
    if schl in _hybrid_gitter:
        return _hybrid_gitter[schl]
    a, b = punktraster.vektor(lpi, angle, aufl=aufl)
    N = HYBRID_N[lpi]
    D = a * a + b * b
    S = N * D // math.gcd(a, b)
    sx = 2 if aufl == "3x6" else 1
    W, H = S // sx, S
    punkte, stelle = {}, {}
    for y in range(H):
        Y = y + 0.5
        for x in range(W):
            X = sx * x + sx / 2.0
            u = (X * a + Y * b) / D
            v = (-X * b + Y * a) / D
            iu, iv = int(math.floor(u)), int(math.floor(v))
            fu, fv = u - iu, v - iv
            ecke = ((iu * a - iv * b) % S, (iu * b + iv * a) % S)
            punkte.setdefault(ecke, []).append((_punktwert(fu, fv), y * W + x, fu, fv))
            stelle[ecke] = (iu % N, iv % N)
    for pix in punkte.values():
        pix.sort()
    _hybrid_gitter.clear()
    _hybrid_gitter[schl] = (a, b, N, D, sx, W, H, punkte, stelle)
    return _hybrid_gitter[schl]


def hybrid(art, lpi, angle, aufl="3x6"):
    a, b, N, D, sx, W, H, punkte, stelle = _hybrid_punkte(lpi, angle, aufl)
    m_min = HYBRID_MIN * (2 if aufl == "6x6" else 1)
    folge = streuung(N)

    zufall = random.Random("%s-%d-%d-%s" % (art, lpi, angle, aufl))
    schluessel = []
    for ecke in sorted(punkte):
        pix = punkte[ecke]
        P = len(pix)
        m = min(m_min, P // 3)
        o = (folge[stelle[ecke]] + 0.5) / (N * N)
        if art == "spekta":
            du = zufall.uniform(-SPEKTA_VERSATZ, SPEKTA_VERSATZ)
            dv = zufall.uniform(-SPEKTA_VERSATZ, SPEKTA_VERSATZ)
            nah = sorted(pix, key=lambda p: ((p[2] - 0.5 - du) ** 2 + (p[3] - 0.5 - dv) ** 2, p[1]))
            keim = [p[1] for p in nah[:m]]
        else:
            keim = [p[1] for p in pix[:m]]
        drin = set(keim)
        rest = [p[1] for p in pix if p[1] not in drin]
        loch, rest = rest[len(rest) - m:], rest[:len(rest) - m]
        for i, idx in enumerate(keim):
            schluessel.append(((0, o, i), idx))
        G = len(rest)
        for r, idx in enumerate(rest):
            schluessel.append(((1, (r + o) / G, 0), idx))
        for i, idx in enumerate(loch):
            schluessel.append(((2, o, i), idx))
    schluessel.sort()
    th = schwellen([i for _, i in schluessel], W * H)
    text = ("%-6s %dx%d  Vektor (%d,%d)  %.1f Grad  %.1f lpi  %d px je Punkt  "
            "Mindestpunkt %d px  Matrix %dx%d px  %d Stufen"
            % (art, N, N, a, b, math.degrees(math.atan2(b, a)), 600 / math.hypot(a, b),
               round(D / sx), m_min, W, H, len(set(th))))
    return W, H, bytes(th), text


KOPF_R, STRICH = 0.40, 0.04
AUGEN, AUGE_R = ((-0.14, -0.11), (0.14, -0.11)), 0.065
MUND_M, MUND_R, MUND_VON, MUND_BIS = (0.0, -0.02), 0.24, 30.0, 150.0


def _bogenabstand(x, y):
    dx, dy = x - MUND_M[0], y - MUND_M[1]
    w = math.degrees(math.atan2(dy, dx))
    if MUND_VON <= w <= MUND_BIS:
        return abs(math.hypot(dx, dy) - MUND_R)
    return min(math.hypot(dx - MUND_R * math.cos(math.radians(e)),
                          dy - MUND_R * math.sin(math.radians(e)))
               for e in (MUND_VON, MUND_BIS))


def _smileywert(x, y):
    r = math.hypot(x, y)
    kreis = abs(r - KOPF_R)
    auge = min(math.hypot(x - ax, y - ay) for ax, ay in AUGEN)
    mund = _bogenabstand(x, y)
    strich = min(kreis / STRICH, auge / AUGE_R, mund / STRICH)
    if strich <= 1.0:
        return (0, strich)
    if r > KOPF_R:
        return (1, r)
    nah = min(kreis - STRICH, auge - AUGE_R, mund - STRICH)
    return (2, nah)


SMILEY_BLOCK = 16


def _smileyzelle(P, winkel, sx=2):
    w, h = P // sx, P
    c, s = math.cos(math.radians(winkel)), math.sin(math.radians(winkel))
    werte = []
    for y in range(h):
        for x in range(w):
            u, v = (sx * x + sx / 2.0) / P - 0.5, (y + 0.5) / P - 0.5
            werte.append((_smileywert(u * c + v * s, -u * s + v * c), y, x))
    return schwellen([y * w + x for _, y, x in sorted(werte)], w * h)


def smiley(groesse="mittel", gedreht=True, aufl="3x6"):
    P = SMILEY[groesse]
    sx = 2 if aufl == "3x6" else 1
    w, h = P // sx, P
    n = SMILEY_BLOCK if gedreht else 1
    zufall = random.Random("smiley-" + groesse)
    reihen = n if gedreht else 2
    zellen = [[_smileyzelle(P, zufall.uniform(0.0, 360.0) if gedreht else 0.0, sx)
               for _ in range(n)] for _ in range(reihen)]

    W, H = n * w, reihen * h
    th = bytearray(W * H)
    for y in range(H):
        r = y // h
        versatz = (r % 2) * (w // 2)
        for x in range(W):
            xx = (x + versatz) % W
            th[y * W + x] = zellen[r][xx // w][(y % h) * w + xx % w]
    text = ("Smiley %-6s  Zelle %dx%d px  %.2f lpi  versetzt%s  Matrix %dx%d px  %d Stufen"
            % (groesse, w, h, 600.0 / P, ", zufaellig gedreht" if gedreht else "",
               W, H, len(set(th))))
    return W, H, bytes(th), text


def name(art, aufl="3x6"):
    return art if aufl == "3x6" else "%s_%s" % (art, aufl)


def alle(aufl="3x6"):
    out = []
    for lpi in LPI:
        for w in WINKEL:
            out.append(("%s_%d_%d" % (name("superzelle", aufl), lpi, w),
                        lambda l=lpi, w=w: superzelle(l, w, aufl=aufl)))
    for g in SMILEY:
        out.append(("%s_%s" % (name("smiley", aufl), g), lambda g=g: smiley(g, aufl=aufl)))
    for lpi in LPI:
        for w in WINKEL:
            for art in ("xm", "spekta"):
                out.append(("%s_%d_%d" % (name(art, aufl), lpi, w),
                            lambda a=art, l=lpi, w=w: hybrid(a, l, w, aufl=aufl)))
    return out


def schreiben(ziel, zeigen=print, aufl="3x6"):
    os.makedirs(ziel, exist_ok=True)
    n = 0
    for name, f in alle(aufl):
        W, H, th, text = f()
        write_hft(os.path.join(ziel, name + ".hft"), W, H, th)
        zeigen("   %-22s %s" % (name, text))
        n += 1
    return n


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("cmd", choices=("plan", "superzelle", "smiley", "xm", "spekta", "alle"))
    ap.add_argument("ziel", nargs="?")
    ap.add_argument("--lpi", type=int)
    ap.add_argument("--angle", type=int)
    ap.add_argument("--n", type=int, help="Superzelle: N x N Punkte statt automatisch")
    ap.add_argument("--groesse", choices=sorted(SMILEY), default="mittel")
    ap.add_argument("-o", "--out")
    ap.add_argument("--aufloesung", choices=("3x6", "6x6"), default="3x6",
                    help="3x6 = 300 x 600 dpi (EZ, Vorgabe), 6x6 = 600 x 600 (SF)")
    a = ap.parse_args(argv)

    if a.cmd == "plan":
        for name, f in alle(a.aufloesung):
            print("%-26s %s" % (name, f()[3]))
        return 0
    if a.cmd == "alle":
        if not a.ziel:
            ap.error("alle braucht ein Zielverzeichnis")
        schreiben(a.ziel, aufl=a.aufloesung)
        return 0
    if a.cmd == "superzelle":
        if a.lpi is None or a.angle is None:
            ap.error("--lpi und --angle fehlen")
        W, H, th, text = superzelle(a.lpi, a.angle, a.n, a.aufloesung)
    elif a.cmd in ("xm", "spekta"):
        if a.lpi is None or a.angle is None:
            ap.error("--lpi und --angle fehlen")
        W, H, th, text = hybrid(a.cmd, a.lpi, a.angle, a.aufloesung)
    else:
        W, H, th, text = smiley(a.groesse, aufl=a.aufloesung)
    if a.out:
        write_hft(a.out, W, H, th)
    print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
