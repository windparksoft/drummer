#!/usr/bin/env python3

import argparse
import math
import os
import sys

GITTER = 600
PI = 3.1416
AUFLOESUNGEN = ("3x6", "6x6")


def vektor(lpi, angle, aufl="3x6"):
    w = angle * PI / 180.0
    a = int(math.cos(w) * GITTER / lpi + 0.5)
    b = int(math.sin(w) * GITTER / lpi + 0.5)
    if aufl == "3x6":
        a, b = a + (a & 1), b + (b & 1)
    return a, b


def _koordinaten(x, y, a, b):
    return b * x - a * (y - a), a * x + b * (y - a)


def _im_quadrat(x, y, a, b):
    u, v = _koordinaten(x, y, a, b)
    n = a * a + b * b
    return 0 <= u < n and 0 <= v < n


def _zurueckholen(x, y, a, b):
    u, v = _koordinaten(x, y, a, b)
    n = a * a + b * b
    ku, kv = u // n, v // n
    return x - ku * b - kv * a, y + ku * a - kv * b


def _punktfunktion(x, y, a, b, mitte_x):
    s, d = a + b, a - b
    ex, ey = 2 * x - b, 2 * y - a
    r1 = ex * s - ey * d
    r2 = ex * d + ey * s
    seite = s * s + d * d
    if 0 <= r1 <= seite and 0 <= r2 <= seite:
        return (x - mitte_x) ** 2 + (y - s // 2) ** 2
    ecke = min((x - ex_) ** 2 + (y - ey_) ** 2
               for ex_, ey_ in ((0, a), (a, s), (s, b), (b, 0)))
    return 10000 - ecke


def _treppe(n):
    erster = 256 // (n + 1)
    return [min(255, 1 + 256 * (k + 1) // (n + 1) - erster) for k in range(n)]


def _spalten(aufl):
    return 2 if aufl == "3x6" else 1


def punktzelle(a, b, aufl="3x6"):
    s = a + b
    schritt = _spalten(aufl)
    mitte_x = 2 * (s // 4) if aufl == "3x6" else s // 2
    pixel = [(x, y) for y in range(s + 1) for x in range(0, s + 1, schritt)
             if _im_quadrat(x, y, a, b)]
    n = (a * a + b * b) // schritt
    assert len(pixel) == n, "Zelle (%d, %d) hat %d statt %d Pixel" % (a, b, len(pixel), n)
    rang = sorted(pixel, key=lambda p: (_punktfunktion(p[0], p[1], a, b, mitte_x), p[1], p[0]))
    return dict(zip(rang, _treppe(n)))


def _zwischenstufen(stufen, zwischenstufen):
    teile = 1
    if zwischenstufen and len(stufen) < 128:
        teile = 4 if len(stufen) <= 63 else 2

    folge = {stufen[0]: [stufen[0]]}
    for v, w in zip(stufen[1:], stufen[2:] + [256]):
        if w == 256:
            z = [v + ((10 * (w - v) * m) // teile + 5) // 10 for m in range(teile)]
        else:
            z = [v + ((w - v) * m) // teile for m in range(teile)]
        if teile == 4:
            folge[v] = [z[0], z[3], z[2], z[1]]
        elif teile == 2:
            folge[v] = [z[0], z[1], z[1], z[0]]
        else:
            folge[v] = [v]
    return folge


def superzelle(a, b, aufl="3x6", zwischenstufen=True):
    zelle = punktzelle(a, b, aufl)
    folge = _zwischenstufen(sorted(set(zelle.values())), zwischenstufen)
    rahmen = 2 * (a + b) + 1
    gesehen = {}
    out = {}
    for y in range(rahmen):
        for x in range(0, rahmen, _spalten(aufl)):
            if not _im_quadrat(x, y, 2 * a, 2 * b):
                continue
            v = zelle[_zurueckholen(x, y - a, a, b)]
            c = gesehen.get(v, 0)
            gesehen[v] = c + 1
            out[(x, y)] = folge[v][c % len(folge[v])]
    return out


def matrix(lpi, angle, zwischenstufen=True, aufl="3x6"):
    a, b = vektor(lpi, angle, aufl=aufl)
    block = superzelle(a, b, aufl, zwischenstufen)
    A, B = 2 * a, 2 * b
    S = (A * A + B * B) // math.gcd(A, B)
    paar = aufl == "3x6"
    out = bytearray(S * S)
    for y in range(S):
        zeile = y * S
        for x in range(0, S, _spalten(aufl)):
            v = block[_zurueckholen(x, y + A, A, B)]
            out[zeile + x] = v
            if paar:
                out[zeile + x + 1] = v
    return S, bytes(out)


def hft_zelle(lpi, angle, zwischenstufen=True, aufl="3x6"):
    S, m = matrix(lpi, angle, zwischenstufen, aufl)
    schritt = _spalten(aufl)
    th = bytes(min(255, m[y * S + x] + 1) for y in range(S) for x in range(0, S, schritt))
    return S // schritt, S, th


def beschreibung(lpi, angle, aufl="3x6"):
    a, b = vektor(lpi, angle, aufl=aufl)
    S = (4 * a * a + 4 * b * b) // math.gcd(2 * a, 2 * b)
    return ("Punktraster  Vektor (%d,%d)  %.1f Grad  %.1f lpi  Matrix %dx%d px"
            % (a, b, math.degrees(math.atan2(b, a)), GITTER / math.hypot(a, b),
               S // _spalten(aufl), S))


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("cmd", choices=("plan", "matrix", "hft"))
    ap.add_argument("--lpi", type=int, required=True)
    ap.add_argument("--angle", type=int, required=True)
    ap.add_argument("--ohne-zwischenstufen", action="store_true",
                    help="Superzelle ohne Zwischenstufen")
    ap.add_argument("-o", "--out")
    ap.add_argument("--aufloesung", choices=AUFLOESUNGEN, default="3x6",
                    help="3x6 = 300 x 600 dpi (Vorgabe), 6x6 = 600 x 600")
    a = ap.parse_args(argv)
    fein = not a.ohne_zwischenstufen

    if a.cmd == "plan":
        print(beschreibung(a.lpi, a.angle, a.aufloesung))
    elif a.cmd == "matrix":
        S, m = matrix(a.lpi, a.angle, fein, a.aufloesung)
        sys.stdout.buffer.write(b"%d\n" % S + m)
    else:
        if not a.out:
            ap.error("-o fehlt")
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import screen
        W, H, th = hft_zelle(a.lpi, a.angle, fein, a.aufloesung)
        screen.write_hft(a.out, W, H, th)
        print("%-34s %s" % (os.path.basename(a.out), beschreibung(a.lpi, a.angle, a.aufloesung)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
